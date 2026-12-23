// Glue between the v4 home view and the app: devices from the nexdesk
// server, recent and LAN peers from the RustDesk core, and the actions.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../assist/assist_link.dart';
import '../assist/assist_service.dart';
import '../assist/assist_strings.dart';
import '../assist/assist_views.dart';
import '../menu.dart';
import '../onboarding_page.dart';
import '../server_api.dart';
import '../session/session_ui.dart';
import '../settings/more_settings.dart';
import '../settings/settings_page.dart';
import '../strings.dart';
import '../theme.dart';
import 'admin_page.dart';
import 'home_strings.dart';
import 'home_view.dart';

const _kRefresh = Duration(seconds: 15);
const _kRecentMax = 5;

class NxHomePage extends StatefulWidget {
  /// Install, permission and similar notices from the stock home page.
  final Widget? notices;
  const NxHomePage({super.key, this.notices});

  @override
  State<NxHomePage> createState() => _NxHomePageState();
}

class _NxHomePageState extends State<NxHomePage> with WidgetsBindingObserver {
  // Read each build: the language can change in settings.
  bool get _zh => nxIsChinese();
  Timer? _timer;
  Worker? _userWorker, _connWorker;
  int _ticks = 0;

  String _host = '';
  String _myId = '';
  List<String> _myIps = [];

  List<Map<String, dynamic>> _serverDevices = [];

  /// Device keys of my own devices, from the server (never shown).
  Map<String, String> _deviceKeys = {};

  /// Computers waiting for me through my assist and help links.
  List<Map<String, dynamic>> _guests = [];
  int _serverTime = 0;
  bool _signedOut = false;
  String? _serverError;

  /// LAN peers' addresses by ID, for connecting without a server.
  Map<String, List<String>> _lanIps = {};

  /// Showing the add-server / sign-in flow instead of the home page.
  bool _adding = false;

  /// Showing the server admin page instead of the devices.
  bool _admin = false;
  bool _settings = false;
  NxSettingsSection _settingsSection = NxSettingsSection.access;

  /// As upstream: while someone is connected without the right to change
  /// settings, the settings page takes no input.
  bool _settingsBlocked = false;
  String _version = '';
  late final _settingsApi = _NxSettingsApiImpl(this);
  String _addAddress = '';

  String t(String key, [List<Object> args = const []]) =>
      nxHomeT(_zh, key, args);

  String ta(String key, [List<Object> args = const []]) =>
      nxAssistT(_zh, key, args);

  @override
  void initState() {
    super.initState();
    gFFI.recentPeersModel.addListener(_changed);
    bind.mainGetVersion().then((v) => _version = v);
    gFFI.lanPeersModel.addListener(_lanChanged);
    _reloadLocal();
    bind.mainLoadRecentPeers();
    bind.mainLoadLanPeers();
    bind.mainDiscover();
    _refresh();
    _timer = Timer.periodic(_kRefresh, (_) => _tick());
    _userWorker = ever(gFFI.userModel.userName, (_) => _refresh());
    NxAssist.session.addListener(_assistChanged);
    NxAssist.helpEntries.addListener(_changed);
    NxAssist.pending.addListener(_openPending);
    nxOpenSettings.addListener(_openSettings);
    _connWorker =
        ever(stateGlobal.videoConnCount, (_) => _checkSettingsBlock());
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _openPending();
      await _checkClipboard();
    });
  }

  /// Coming back to the app with a 协助码 copied (e.g. from WeChat): offer it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkClipboard();
  }

  Future<void> _checkClipboard() async {
    if (_offering || !mounted) return;
    final code = await nxClipboardCode(fresh: true);
    if (code != null) await _offerCode(code);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _userWorker?.dispose();
    _connWorker?.dispose();
    gFFI.recentPeersModel.removeListener(_changed);
    gFFI.lanPeersModel.removeListener(_lanChanged);
    NxAssist.session.removeListener(_assistChanged);
    NxAssist.helpEntries.removeListener(_changed);
    NxAssist.pending.removeListener(_openPending);
    nxOpenSettings.removeListener(_openSettings);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _openSettings() {
    final section = nxOpenSettings.value;
    if (section == null || !mounted) return;
    nxOpenSettings.value = null;
    setState(() {
      _settingsSection = section;
      _settings = true;
      _admin = false;
    });
    _checkSettingsBlock();
  }

  Future<void> _checkSettingsBlock() async {
    final blocked = stateGlobal.videoConnCount > 0 && await canBeBlocked();
    if (mounted && blocked != _settingsBlocked) {
      setState(() => _settingsBlocked = blocked);
    }
  }

  void _assistChanged() {
    _reloadLocal().then((_) => _refresh());
  }

  /// A help link the app was opened with (the web page's big button).
  Future<void> _openPending() async {
    final link = NxAssist.pending.value;
    if (link == null || !mounted) return;
    NxAssist.pending.value = null;
    final ok = NxAssist.approved;
    NxAssist.approved = null;
    if (ok != null && ok.sameAs(link)) {
      await _startAssist(link);
    } else {
      await _offerCode(NxAssistCode.server(link));
    }
  }

  bool _offering = false;

  /// Every 协助码 and link ends here: one question, then "允许".
  Future<void> _offerCode(NxAssistCode code) async {
    if (_offering) return;
    _offering = true;
    try {
      nxSeenCode(code);
      final String question, detail;
      try {
        (question, detail) = await nxCodeQuestion(code, _zh, _myIps);
      } on NxApiException catch (e) {
        showToast(ta('guest.failed', [e.message]));
        return;
      }
      if (!mounted) return;
      final ok = await showDialog<bool>(
          context: context,
          builder: (_) =>
              NxConfirmCode(zh: _zh, question: question, detail: detail));
      if (ok == true && mounted) _openCode(code);
    } finally {
      _offering = false;
    }
  }

  Future<void> _startAssist(NxAssistLink link) async {
    try {
      showToast(ta('guest.starting', [link.server]));
      final s = await NxAssist.start(link);
      // Came to help: go straight to their computer.
      if (s.controls) _connectHelped();
    } on NxApiException catch (e) {
      showToast(ta('guest.failed', [e.message]));
    } catch (e) {
      showToast(ta('guest.failed', ['$e']));
    }
  }

  void _connectHelped() {
    final s = NxAssist.session.value;
    if (s == null || !s.controls || s.target.isEmpty || !mounted) return;
    connect(context, s.target);
  }

  void _lanChanged() {
    _readLanIps();
    _changed();
  }

  void _readLanIps() {
    try {
      final list = jsonDecode(bind.mainNxLanPeers()) as List;
      _lanIps = {
        for (final p in list.whereType<Map>())
          '${p['id']}': [for (final ip in (p['ips'] as List? ?? [])) '$ip'],
      };
    } catch (e) {
      debugPrint('nexdesk lan peers: $e');
    }
  }

  Future<void> _reloadLocal() async {
    final host = bind.mainGetOptionSync(key: 'custom-rendezvous-server');
    final id = await bind.mainGetMyId();
    final ips = await nxLanAddresses();
    _readLanIps();
    if (!mounted) return;
    setState(() {
      _host = host;
      _myId = id;
      _myIps = ips;
    });
  }

  void _tick() {
    _ticks++;
    if (NxAssist.session.value != null) {
      // Keep the minutes left on the assist panel current.
      if (mounted) setState(() {});
      return;
    }
    _refresh();
    final ids =
        gFFI.recentPeersModel.peers.take(_kRecentMax).map((p) => p.id).toList();
    if (ids.isNotEmpty && _host.isNotEmpty) bind.queryOnlines(ids: ids);
    if (_ticks % 4 == 0) bind.mainDiscover();
  }

  Future<void> _refresh() async {
    // While being helped this computer uses the helper's server, and has
    // put its own sign-in aside.
    if (NxAssist.session.value != null) return;
    if (_host.isEmpty &&
        bind.mainGetOptionSync(key: 'custom-rendezvous-server').isEmpty) {
      return;
    }
    if (!gFFI.userModel.isLogin) {
      if (mounted) {
        setState(() {
          _signedOut = true;
          _serverDevices = [];
        });
      }
      return;
    }
    try {
      final (list, guests, now) = await nxFetchDevices();
      if (!mounted) return;
      nxSyncDeviceKey(_host, gFFI.userModel.userName.value);
      setState(() {
        _deviceKeys = {
          for (final d in list)
            if ('${d['key'] ?? ''}'.isNotEmpty) '${d['id']}': '${d['key']}'
        };
        _serverDevices = list;
        _guests = guests;
        _serverTime = now;
        _signedOut = false;
        _serverError = null;
      });
    } on NxSignedOut {
      if (mounted) {
        setState(() => _signedOut = true);
      }
    } on NxApiException catch (e) {
      if (mounted) setState(() => _serverError = e.message);
    } catch (e) {
      if (mounted) setState(() => _serverError = e.toString());
    }
  }

  // ------------------------------------------------------------ mapping

  static NxPlatform _platform(String p) {
    final s = p.toLowerCase();
    if (s.startsWith('win')) return NxPlatform.windows;
    if (s.startsWith('mac')) return NxPlatform.macos;
    if (s.contains('linux')) return NxPlatform.linux;
    if (s.startsWith('android')) return NxPlatform.android;
    return NxPlatform.unknown;
  }

  static String _platformName(NxPlatform p) => switch (p) {
        NxPlatform.windows => 'Windows',
        NxPlatform.macos => 'macOS',
        NxPlatform.linux => 'Linux',
        NxPlatform.android => 'Android',
        NxPlatform.unknown => '',
      };

  NxDevice _fromServer(Map<String, dynamic> d) {
    final id = '${d['id']}';
    final status = switch (d['status']) {
      'online' => NxStatus.online,
      'busy' => NxStatus.busy,
      'abnormal' => NxStatus.abnormal,
      _ => NxStatus.offline,
    };
    final platform = _platform('${d['platform'] ?? ''}');
    final os = '${d['os'] ?? ''}';
    final last = d['last_online'];
    String meta;
    if (status != NxStatus.offline) {
      meta = t('meta.id', [_spaced(id)]);
    } else if (last is int && last > 0) {
      meta = t('meta.seen', [nxAgo(_zh, _serverTime - last)]);
    } else {
      meta = t('meta.never');
    }
    return NxDevice(
      id: id,
      name: '${d['name'] ?? id}',
      os: os.isNotEmpty ? os : _platformName(platform),
      platform: platform,
      status: status,
      isSelf: id == _myId,
      meta: meta,
    );
  }

  NxDevice _self() {
    final platform = isWindows
        ? NxPlatform.windows
        : isMacOS
            ? NxPlatform.macos
            : isLinux
                ? NxPlatform.linux
                : NxPlatform.unknown;
    return NxDevice(
      id: _myId,
      name: t('group.local'),
      os: _platformName(platform),
      platform: platform,
      status: NxStatus.online,
      isSelf: true,
      meta: _host.isEmpty && _myIps.isNotEmpty
          ? t('meta.lanip', [_myIps.first])
          : t('meta.id', [_spaced(_myId)]),
    );
  }

  NxDevice _fromPeer(Peer p, {required bool lan}) {
    final platform = _platform(p.platform);
    final name = p.alias.isNotEmpty
        ? p.alias
        : p.hostname.isNotEmpty
            ? p.hostname
            : p.id;
    final ip = _lanIp(p.id);
    return NxDevice(
      id: p.id,
      name: name,
      os: _platformName(platform),
      platform: platform,
      status: (lan || p.online) ? NxStatus.online : NxStatus.offline,
      meta: lan && ip != null
          ? t('meta.lanip', [ip])
          : t('meta.id', [_spaced(p.id)]),
    );
  }

  static String _spaced(String id) =>
      RegExp(r'^\d{7,}$').hasMatch(id) ? formatID(id) : id;

  NxHomeData _data() {
    final groups = <NxGroup>[];
    final known = <String>{};
    final isAdmin = gFFI.userModel.isAdmin.value;
    if (_guests.isNotEmpty && !_signedOut) {
      groups.add(NxGroup(
        id: 'temp',
        name: ta('group.temp'),
        role: '',
        devices: [
          for (final g in _guests)
            NxDevice(
              id: '${g['id']}',
              name: '${g['note'] ?? ''}'.isNotEmpty
                  ? '${g['note']}'
                  : '${g['hostname'] ?? g['id']}',
              os: '${g['hostname'] ?? ''}',
              platform: _platform('${g['platform'] ?? ''}'),
              status:
                  g['status'] == 'online' ? NxStatus.online : NxStatus.offline,
              meta: ta(g['kind'] == 'help' ? 'temp.asking' : 'temp.waiting'),
            ),
        ],
      ));
      known.addAll(_guests.map((g) => '${g['id']}'));
    }
    if (_host.isNotEmpty) {
      final devices = _serverDevices.map(_fromServer).toList();
      known.addAll(devices.map((d) => d.id));
      if (_myId.isNotEmpty && !known.contains(_myId) && !_signedOut) {
        devices.insert(0, _self());
        known.add(_myId);
      }
      String? empty;
      String? action;
      VoidCallback? onAction;
      if (_signedOut) {
        empty = t('group.signin.empty');
        action = t('group.signin');
        onAction = () => _openAdd(_host);
      } else if (_serverError != null && _serverDevices.isEmpty) {
        empty = t('group.error', [_serverError!]);
        action = t('group.retry');
        onAction = _refresh;
      }
      groups.add(NxGroup(
        id: 'server',
        name: _host,
        isServer: true,
        role: _signedOut
            ? nxHomeT(_zh, 'role.primary')
            : isAdmin
                ? t('role.admin')
                : t('role.member'),
        primary: true,
        canManage: isAdmin && !_signedOut,
        devices: empty == null ? devices : const [],
        emptyText: empty,
        emptyAction: action,
        onEmptyAction: onAction,
      ));
    } else {
      groups.add(NxGroup(
        id: 'local',
        name: t('group.local'),
        role: '',
        devices: [if (_myId.isNotEmpty) _self()],
      ));
      known.add(_myId);
    }

    // "附近的设备": LAN devices no server group already shows. Always last;
    // with a server it only appears when something is left over.
    final lan = gFFI.lanPeersModel.peers
        .where((p) => p.id != _myId && !known.contains(p.id))
        .map((p) => _fromPeer(p, lan: true))
        .toList();
    if (_host.isEmpty || lan.isNotEmpty) {
      groups.add(NxGroup(
        id: 'lan',
        name: t('group.lan'),
        role: '',
        devices: lan,
        emptyText: lan.isEmpty ? t('group.lan.empty') : null,
        emptyAction: lan.isEmpty ? t('group.lan.scan') : null,
        onEmptyAction: () {
          bind.mainDiscover();
          showToast(t('group.lan.scan'));
        },
      ));
    }

    // Recent: prefer the live status the server or LAN already knows.
    final byId = {
      for (final g in groups)
        for (final d in g.devices) d.id: d
    };
    final recent = gFFI.recentPeersModel.peers
        .take(_kRecentMax)
        .map((p) => byId[p.id] ?? _fromPeer(p, lan: false))
        .toList();

    final name = gFFI.userModel.displayNameOrUserName;
    return NxHomeData(
      groups: groups,
      recent: recent,
      avatarText: name.isEmpty ? '' : name.characters.first.toUpperCase(),
      accountLabel: name.isEmpty ? t('account.guest') : name,
      isAdmin: isAdmin && !_signedOut,
    );
  }

  // ------------------------------------------------------------ actions

  /// Where a nearby device answered from. A device can answer on more than
  /// one address (a virtual machine finds its host through the NAT gateway
  /// and through the host's own adapter): prefer one on my own network.
  String? _lanIp(String id) {
    final ips = _lanIps[id];
    if (ips == null || ips.isEmpty) return null;
    String net(String ip) =>
        ip.contains('.') ? ip.substring(0, ip.lastIndexOf('.')) : ip;
    final mine = _myIps.map(net).toSet();
    return ips.firstWhere((ip) => mine.contains(net(ip)),
        orElse: () => ips.first);
  }

  /// Without a server, a LAN device is reached by its address.
  String _target(NxDevice d) {
    if (_host.isEmpty) {
      final ip = _lanIp(d.id);
      if (ip != null) return ip;
    }
    return d.id;
  }

  /// Typed into the search box and Enter. An ID is looked up on the server;
  /// with no server, a nearby device's ID is reached at its address and any
  /// other ID cannot be found, so say to type an IP instead.
  void _connectTyped(String text) {
    final id = text.replaceAll(' ', '');
    if (id.isEmpty) return;
    // Addresses (1.2.3.4, host:port, [v6]) and id@server need no server.
    final address = id.contains('.') || id.contains(':') || id.contains('@');
    if (_host.isNotEmpty || address) {
      connect(context, id, password: _keyFor(id));
      return;
    }
    final peer = gFFI.lanPeersModel.peers.where((p) => p.id == id).firstOrNull;
    if (peer != null && _lanIp(id) != null) {
      _connect(_fromPeer(peer, lan: true));
    } else {
      _noServerForId();
    }
  }

  void _noServerForId() {
    showDialog(
      context: context,
      builder: (context) => NxDialog(
        title: t('id.noserver.title'),
        actions: [
          NxButton(
              label: t('common.ok'),
              kind: NxButtonKind.outline,
              onPressed: () => Navigator.pop(context)),
          NxButton(
              label: t('group.local.add'),
              onPressed: () {
                Navigator.pop(context);
                _openAdd();
              }),
        ],
        child: Text(t('id.noserver.text'),
            style:
                nxText(context, size: 14, color: NxColors.of(context).muted)),
      ),
    );
  }

  /// My own devices sign in with their device key: no password, no click.
  String? _keyFor(String id) {
    final k = _deviceKeys[id];
    return k == null || k.isEmpty ? null : k;
  }

  Future<void> _connect(NxDevice d, {bool files = false}) async {
    await nxRememberPeer(_target(d), d.name, d.os);
    if (!mounted) return;
    connect(context, _target(d),
        isFileTransfer: files, password: _keyFor(d.id));
  }

  void _openAdd([String address = '']) => setState(() {
        _adding = true;
        _addAddress = address;
      });

  Future<void> _more(NxDevice d, Offset at) async {
    final onServer = _serverDevices.any((x) => '${x['id']}' == d.id);
    final isRecent = gFFI.recentPeersModel.peers.any((p) => p.id == d.id);
    final choice = await nxShowMenu<String>(
      context,
      anchor: at,
      items: [
        if (onServer)
          NxMenuItem('rename', t('more.rename'), icon: Icons.edit_outlined),
        NxMenuItem('copy', t('more.copyId'), icon: Icons.copy_rounded),
        if (isRecent)
          NxMenuItem('recent', t('more.removeRecent'),
              icon: Icons.history_rounded),
        if (onServer && !d.isSelf)
          NxMenuItem('remove', t('more.remove'),
              icon: Icons.delete_outline_rounded, danger: true),
      ],
    );
    if (!mounted || choice == null) return;
    try {
      switch (choice) {
        case 'rename':
          final name = await _ask(t('rename.title'), t('rename.hint'), d.name);
          if (name != null && name.trim().isNotEmpty) {
            await nxRenameDevice(d.id, name.trim());
            await _refresh();
          }
        case 'copy':
          await Clipboard.setData(ClipboardData(text: d.id));
          showToast(t('more.copied'));
        case 'remove':
          await nxReleaseDevice(d.id);
          showToast(t('more.removed'));
          await _refresh();
        case 'recent':
          await bind.mainRemovePeer(id: d.id);
          bind.mainLoadRecentPeers();
      }
    } on NxApiException catch (e) {
      showToast(e.message);
    } on NxSignedOut {
      await _refresh();
    }
  }

  Future<String?> _ask(String title, String hint, String initial) {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => NxDialog(
        title: title,
        actions: [
          NxButton(
              label: t('common.cancel'),
              kind: NxButtonKind.outline,
              onPressed: () => Navigator.pop(context)),
          NxButton(
              label: t('common.ok'),
              onPressed: () => Navigator.pop(context, ctrl.text)),
        ],
        child: NxField(
          label: hint,
          controller: ctrl,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
      ),
    ).whenComplete(ctrl.dispose);
  }

  bool get _serverSignedIn =>
      _host.isNotEmpty && gFFI.userModel.isLogin && !_signedOut;

  /// A 协助码 or link: join the helper's server, or connect on the LAN.
  void _openCode(NxAssistCode code) {
    if (code.isLan) {
      connect(context, code.bestIp(_myIps),
          password: code.password.isEmpty ? null : code.password);
    } else {
      _startAssist(code.link!);
    }
  }

  /// The 协助码 or link on the clipboard, or a toast saying there is none.
  Future<NxAssistCode?> _pasted() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final code = NxAssistCode.parse(data?.text ?? '');
    if (code == null) showToast(ta('get.none'));
    return code;
  }

  Future<void> _copyCode() async {
    try {
      final text = await nxMyAssistText(signedIn: _serverSignedIn, zh: _zh);
      if (text == null) {
        showToast(ta('get.noip'));
        return;
      }
      await Clipboard.setData(ClipboardData(text: text));
      showToast(ta('get.copied'));
    } on NxApiException catch (e) {
      showToast(e.message);
    } catch (e) {
      showToast('$e');
    }
  }

  Future<void> _assist() async {
    // A code is already copied: skip straight to the question.
    final copied = await nxClipboardCode();
    if (copied != null) {
      await _offerCode(copied);
      return;
    }
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) {
        return NxDialog(
          title: t('assist.title'),
          actions: const [],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              NxGetHelp(
                zh: _zh,
                lanOnly: !_serverSignedIn,
                onPaste: () async {
                  final nav = Navigator.of(context);
                  final code = await _pasted();
                  if (code == null) return;
                  nav.pop();
                  _offerCode(code);
                },
                onCopy: _copyCode,
              ),
              if (_host.isNotEmpty) ...[
                const SizedBox(height: 20),
                Divider(height: 1, color: NxColors.of(context).border),
                const SizedBox(height: 16),
                Text(ta('others.title'),
                    style: nxText(context, size: 15, weight: FontWeight.w600)),
                const SizedBox(height: 8),
                NxHelpOthers(
                  zh: _zh,
                  signedIn: _serverSignedIn,
                  load: nxMyLinks,
                  create: nxCreateLink,
                  revoke: nxRevokeLink,
                  copy: (text) {
                    Clipboard.setData(ClipboardData(text: text));
                    showToast(ta('common.copied'));
                  },
                  codeFor: nxCodeForMyLink,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _addMenu(Offset at) async {
    final choice = await nxShowMenu<String>(
      context,
      anchor: at.translate(0, -8),
      above: true,
      width: 280,
      items: [
        NxMenuItem('server', ta('add.server'),
            icon: Icons.dns_outlined, note: ta('add.server.note')),
        NxMenuItem('help', ta('help.add.menu'),
            icon: Icons.pan_tool_outlined, note: ta('help.add.menu.note')),
      ],
    );
    if (!mounted) return;
    if (choice == 'server') {
      _openAdd();
    } else if (choice == 'help') {
      await _addHelp();
    }
  }

  Future<void> _addHelp() async {
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    final entry = await showDialog<NxHelpEntry>(
      context: context,
      builder: (_) => NxAddHelpDialog(
        zh: _zh,
        peek: NxAssist.peek,
        initial: NxAssistLink.parse(clip) != null ? clip.trim() : '',
      ),
    );
    if (entry == null) return;
    NxAssist.addHelp(entry);
    showToast(ta('help.added', [entry.helper]));
  }

  void _helpList() {
    showDialog(
      context: context,
      builder: (context) => ValueListenableBuilder<List<NxHelpEntry>>(
        valueListenable: NxAssist.helpEntries,
        builder: (context, entries, _) => NxDialog(
          title: ta('help.title'),
          actions: [
            NxButton(
                label: ta('help.add.menu'),
                kind: NxButtonKind.ghost,
                icon: Icons.add,
                onPressed: () {
                  Navigator.pop(context);
                  _addHelp();
                }),
            NxButton(
                label: ta('common.close'),
                kind: NxButtonKind.outline,
                onPressed: () => Navigator.pop(context)),
          ],
          child: NxHelpList(
            zh: _zh,
            entries: entries,
            onAsk: (e) {
              Navigator.pop(context);
              _startAssist(e.link);
            },
            onRemove: NxAssist.removeHelp,
          ),
        ),
      ),
    );
  }

  Future<void> _account(Offset at) async {
    final signedIn = gFFI.userModel.isLogin && !_signedOut;
    final choice = await nxShowMenu<String>(
      context,
      anchor: at,
      items: [
        if (signedIn) NxMenuItem.label(gFFI.userModel.displayNameOrUserName),
        if (signedIn)
          NxMenuItem('nick', t('account.nickname'), icon: Icons.badge_outlined),
        NxMenuItem(signedIn ? 'out' : 'in',
            t(signedIn ? 'account.signout' : 'account.signin'),
            icon: signedIn ? Icons.logout_rounded : Icons.login_rounded),
      ],
    );
    await _accountAction(choice);
  }

  Future<void> _accountAction(String? choice) async {
    if (choice == 'nick') {
      final name = await _ask(t('account.nickname'), t('nickname.hint'),
          gFFI.userModel.displayName.value);
      if (name == null) return;
      try {
        await nxApiCall('PUT', '/api/nx/me', {'display_name': name.trim()});
        gFFI.userModel.displayName.value = name.trim();
        gFFI.userModel.refreshCurrentUser();
        await _refresh();
      } on NxApiException catch (e) {
        showToast(e.message);
      }
    } else if (choice == 'out') {
      await gFFI.userModel.logOut();
      await _refresh();
    } else if (choice == 'in') {
      _openAdd(_host);
    }
  }

  void _toggleTheme() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    MyTheme.changeDarkMode(dark ? ThemeMode.light : ThemeMode.dark);
  }

  @override
  Widget build(BuildContext context) {
    if (_adding) {
      return NxOnboardingPage(
        serverOnly: true,
        initialAddress: _addAddress,
        onDone: () {
          setState(() => _adding = false);
          _reloadLocal().then((_) => _refresh());
        },
      );
    }
    return Obx(() {
      // Rebuild when the account changes.
      gFFI.userModel.userName.value;
      gFFI.userModel.displayName.value;
      gFFI.userModel.isAdmin.value;
      final data = _data();
      if (_admin && !data.isAdmin) _admin = false;
      final guest = NxAssist.session.value;
      final settings = _settings && guest == null;
      return NxHomeView(
        data: data,
        page: guest != null
            ? NxGuestPanel(
                zh: _zh,
                helper: guest.helper,
                kind: guest.kind,
                onConnect: _connectHelped,
                onEnd: () async {
                  await NxAssist.end();
                  showToast(ta('guest.ended'));
                },
              )
            : settings
                ? preventMouseKeyBuilder(
                    block: _settingsBlocked,
                    child: Opacity(
                      opacity: _settingsBlocked ? 0.5 : 1,
                      child: NxSettingsPage(
                          key: ValueKey(_settingsSection),
                          zh: _zh,
                          api: _settingsApi,
                          initial: _settingsSection),
                    ),
                  )
                : _admin
                    ? NxAdminPage(
                        key: ValueKey(_host),
                        zh: _zh,
                        host: _host,
                        myName: gFFI.userModel.userName.value,
                        onSignedOut: () {
                          setState(() => _admin = false);
                          _refresh();
                        },
                        call: nxAdminCall,
                        toast: showToast,
                      )
                    : null,
        activePage: settings ? 'settings' : (_admin ? 'admin' : null),
        onDevices: () {
          setState(() {
            _admin = false;
            _settings = false;
          });
          _refresh();
        },
        text: nxHomeText(_zh, hasServer: _host.isNotEmpty),
        notices: widget.notices,
        on: NxHomeCallbacks(
          onConnect: (d) => _connect(d),
          onFileTransfer: (d) => _connect(d, files: true),
          onMore: _more,
          onSearchSubmit: (text) {
            final code = NxAssistCode.parse(text);
            if (code != null) {
              _offerCode(code);
            } else {
              _connectTyped(text);
            }
          },
          onToggleTheme: _toggleTheme,
          onAssist: _assist,
          onAdmin: () => setState(() {
            _admin = true;
            _settings = false;
          }),
          onSettings: () => nxOpenSettings.value = NxSettingsSection.access,
          onAdd: _addMenu,
          onHelp: NxAssist.helpEntries.value.isEmpty ? null : _helpList,
          onAccount: _account,
          onManage: (_) => setState(() {
            _admin = true;
            _settings = false;
          }),
        ),
      );
    });
  }
}

class NxHelpBanner extends StatelessWidget {
  final String title;
  final String content;
  final String button;
  final VoidCallback onPressed;
  final String? help;
  final String? link;
  final VoidCallback? onClose;

  const NxHelpBanner({
    super.key,
    required this.title,
    required this.content,
    required this.button,
    required this.onPressed,
    this.help,
    this.link,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final text = [title, content]
        .where((s) => s.isNotEmpty)
        .map((s) => translate(s))
        .join(' · ');
    if (text.isEmpty && button.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 18, color: c.warnText),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text,
                style: nxText(context, size: 13, color: c.fg, height: 1.4)),
          ),
          if (help != null && link != null)
            NxButton(
                label: translate(help!),
                kind: NxButtonKind.ghost,
                height: 32,
                onPressed: () => launchUrl(Uri.parse(link!))),
          if (button.isNotEmpty) ...[
            const SizedBox(width: 6),
            NxButton(
                label: translate(button), height: 32, onPressed: onPressed),
          ],
          if (onClose != null)
            IconButton(
                icon: Icon(Icons.close, size: 16, color: c.muted),
                onPressed: onClose),
        ],
      ),
    );
  }
}

class _NxSettingsApiImpl extends NxSettingsApi {
  final _NxHomePageState home;
  _NxSettingsApiImpl(this.home);

  @override
  String option(String key) => bind.mainGetOptionSync(key: key);
  @override
  Future<void> setOption(String key, String value) =>
      bind.mainSetOption(key: key, value: value);
  @override
  String localOption(String key) => bind.mainGetLocalOption(key: key);
  @override
  Future<void> setLocalOption(String key, String value) =>
      bind.mainSetLocalOption(key: key, value: value);
  @override
  String userDefault(String key) => bind.mainGetUserDefaultOption(key: key);
  @override
  Future<void> setUserDefault(String key, String value) =>
      bind.mainSetUserDefaultOption(key: key, value: value);

  @override
  String get myId => gFFI.serverModel.serverId.text;
  @override
  String get oneTimePassword => gFFI.serverModel.serverPasswd.text;
  @override
  String get version => home._version;
  @override
  ThemeMode get themeMode => MyTheme.getThemeModePreference();
  @override
  ({String nickname, String username, String server})? get account {
    final u = gFFI.userModel;
    if (!u.isLogin || home._signedOut) return null;
    return (
      nickname: u.displayNameOrUserName,
      username: u.userName.value,
      server: home._host,
    );
  }

  @override
  Future<void> setThemeMode(ThemeMode mode) => MyTheme.changeDarkMode(mode);
  @override
  Future<void> languageChanged() async {
    nxResetLanguageCache();
    reloadAllWindows();
    bind.mainChangeLanguage(lang: bind.mainGetLocalOption(key: 'lang'));
  }

  @override
  Future<bool> setPermanentPassword(String password) =>
      bind.mainSetPermanentPasswordWithResult(password: password);
  @override
  Future<void> refreshOneTimePassword() => bind.mainUpdateTemporaryPassword();
  @override
  void editNickname() => home._accountAction('nick');
  @override
  void signOut() => home._accountAction('out');
  @override
  void signIn() => home._accountAction('in');
  @override
  Widget more(NxSettingsSection section) =>
      NxMoreSettings(key: ValueKey(section), section: section);
  @override
  bool get hasPrinting => NxMoreSettings.hasPrinting;
  @override
  void toast(String text) => showToast(text);
  @override
  Listenable get changes => gFFI.serverModel;
}
