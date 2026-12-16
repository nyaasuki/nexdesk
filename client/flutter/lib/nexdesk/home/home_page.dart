// Glue between the v4 home view and the app: devices from the nexdesk
// server, recent and LAN peers from the RustDesk core, and the actions.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../onboarding_page.dart';
import '../server_api.dart';
import '../strings.dart';
import '../theme.dart';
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

class _NxHomePageState extends State<NxHomePage> {
  final bool _zh = nxIsChinese();
  Timer? _timer;
  Worker? _userWorker;
  int _ticks = 0;

  String _host = '';
  String _myId = '';
  List<String> _myIps = [];

  List<Map<String, dynamic>> _serverDevices = [];
  int _serverTime = 0;
  bool _signedOut = false;
  String? _serverError;

  /// LAN peers' addresses by ID, for connecting without a server.
  Map<String, List<String>> _lanIps = {};

  /// Showing the add-server / sign-in flow instead of the home page.
  bool _adding = false;
  String _addAddress = '';

  String t(String key, [List<Object> args = const []]) =>
      nxHomeT(_zh, key, args);

  @override
  void initState() {
    super.initState();
    gFFI.recentPeersModel.addListener(_changed);
    gFFI.lanPeersModel.addListener(_lanChanged);
    _reloadLocal();
    bind.mainLoadRecentPeers();
    bind.mainLoadLanPeers();
    bind.mainDiscover();
    _refresh();
    _timer = Timer.periodic(_kRefresh, (_) => _tick());
    _userWorker = ever(gFFI.userModel.userName, (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _userWorker?.dispose();
    gFFI.recentPeersModel.removeListener(_changed);
    gFFI.lanPeersModel.removeListener(_lanChanged);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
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
    _refresh();
    final ids = gFFI.recentPeersModel.peers
        .take(_kRecentMax)
        .map((p) => p.id)
        .toList();
    if (ids.isNotEmpty && _host.isNotEmpty) bind.queryOnlines(ids: ids);
    if (_ticks % 4 == 0) bind.mainDiscover();
  }

  Future<void> _refresh() async {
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
      final (list, now) = await nxFetchDevices();
      if (!mounted) return;
      setState(() {
        _serverDevices = list;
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
    final ip = _lanIps[p.id]?.firstOrNull;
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
        role: t('group.local.note'),
        devices: [if (_myId.isNotEmpty) _self()],
      ));
      known.add(_myId);
    }

    final lan = gFFI.lanPeersModel.peers
        .where((p) => p.id != _myId && !known.contains(p.id))
        .map((p) => _fromPeer(p, lan: true))
        .toList();
    groups.add(NxGroup(
      id: 'lan',
      name: t('group.lan'),
      role: t('role.lan'),
      note: t('group.lan.note'),
      devices: lan,
      emptyText: lan.isEmpty ? t('group.lan.empty') : null,
      emptyAction: lan.isEmpty ? t('group.lan.scan') : null,
      onEmptyAction: () {
        bind.mainDiscover();
        showToast(t('group.lan.scan'));
      },
    ));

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

  /// Without a server, a LAN device is reached by its address.
  String _target(NxDevice d) {
    if (_host.isEmpty) {
      final ip = _lanIps[d.id]?.firstOrNull;
      if (ip != null) return ip;
    }
    return d.id;
  }

  void _connect(NxDevice d, {bool files = false}) =>
      connect(context, _target(d), isFileTransfer: files);

  void _openAdd([String address = '']) => setState(() {
        _adding = true;
        _addAddress = address;
      });

  Future<void> _more(NxDevice d, Offset at) async {
    final onServer = _serverDevices.any((x) => '${x['id']}' == d.id);
    final isRecent = gFFI.recentPeersModel.peers.any((p) => p.id == d.id);
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        if (onServer)
          PopupMenuItem(value: 'rename', child: Text(t('more.rename'))),
        PopupMenuItem(value: 'copy', child: Text(t('more.copyId'))),
        if (onServer && !d.isSelf)
          PopupMenuItem(value: 'remove', child: Text(t('more.remove'))),
        if (isRecent)
          PopupMenuItem(value: 'recent', child: Text(t('more.removeRecent'))),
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
      builder: (context) => _NxDialog(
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

  void _assist() {
    final hours = int.tryParse(bind.mainGetOptionSync(
            key: 'nx-temporary-password-rotate-hours')) ??
        2;
    showDialog(
      context: context,
      builder: (context) {
        final model = gFFI.serverModel;
        final idLabel = _host.isEmpty ? t('assist.ip') : t('assist.id');
        final idValue = _host.isEmpty ? _myIps.join('  ') : _spaced(_myId);
        return _NxDialog(
          title: t('assist.title'),
          actions: [
            NxButton(
                label: t('assist.refresh'),
                kind: NxButtonKind.outline,
                icon: Icons.refresh,
                onPressed: () => bind.mainUpdateTemporaryPassword()),
            NxButton(
                label: t('assist.copy'),
                icon: Icons.copy_rounded,
                onPressed: () {
                  Clipboard.setData(ClipboardData(
                      text: '$idLabel: $idValue\n'
                          '${t('assist.otp')}: ${model.serverPasswd.text}'));
                  showToast(t('more.copied'));
                }),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t('assist.body'),
                  style: nxText(context,
                      size: 13, color: NxColors.of(context).muted)),
              const SizedBox(height: 16),
              _BigValue(label: idLabel, value: idValue.isEmpty ? '–' : idValue),
              const SizedBox(height: 12),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: model.serverPasswd,
                builder: (context, v, _) =>
                    _BigValue(label: t('assist.otp'), value: v.text),
              ),
              if (hours > 0) ...[
                const SizedBox(height: 8),
                Text(t('assist.otp.note', [hours]),
                    style: nxText(context,
                        size: 12, color: NxColors.of(context).muted)),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _account(Offset at) async {
    final signedIn = gFFI.userModel.isLogin && !_signedOut;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        if (signedIn)
          PopupMenuItem(
              enabled: false,
              child: Text(gFFI.userModel.displayNameOrUserName)),
        PopupMenuItem(
            value: signedIn ? 'out' : 'in',
            child: Text(t(signedIn ? 'account.signout' : 'account.signin'))),
      ],
    );
    if (choice == 'out') {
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
      gFFI.userModel.isAdmin.value;
      return NxHomeView(
        data: _data(),
        text: nxHomeText(_zh),
        notices: widget.notices,
        on: NxHomeCallbacks(
          onConnect: (d) => _connect(d),
          onFileTransfer: (d) => _connect(d, files: true),
          onMore: _more,
          onSearchSubmit: (text) =>
              connect(context, text.replaceAll(' ', '')),
          onToggleTheme: _toggleTheme,
          onAssist: _assist,
          onAdmin: () => showToast(t('admin.soon')),
          onSettings: () => DesktopTabPage.onAddSetting(),
          onAdd: () => _openAdd(),
          onAccount: _account,
          onManage: (_) => showToast(t('admin.soon')),
        ),
      );
    });
  }
}

class _NxDialog extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget> actions;
  const _NxDialog(
      {required this.title, required this.child, required this.actions});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Dialog(
      backgroundColor: c.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.border)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: nxText(context, size: 18, weight: FontWeight.w600)),
              const SizedBox(height: 12),
              child,
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    actions[i],
                  ]
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BigValue extends StatelessWidget {
  final String label;
  final String value;
  const _BigValue({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: c.soft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: nxText(context, size: 12, color: c.muted)),
          const SizedBox(height: 2),
          SelectableText(value,
              style: nxText(context,
                  size: 22, weight: FontWeight.w600, mono: true)),
        ],
      ),
    );
  }
}

/// The stock help cards (install, permissions...) restyled as a quiet
/// banner for the nexdesk home page.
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
