// Server admin, inside the app (no web console): accounts, one-time
// registration invites, who can see which device, and sign-in history.
// Shown in place of the device list, with the home header and dock kept.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api_errors.dart';
import '../theme.dart';
import 'home_strings.dart';
import 'home_view.dart' show nxPlatformIcon, NxPlatform;

enum _Tab { users, invites, devices, guests, log, server }

class NxAdminPage extends StatefulWidget {
  final bool zh;
  final String host;

  /// The signed-in admin, who cannot remove or demote themselves here.
  final String myName;

  /// Called when the server no longer accepts the sign-in.
  final VoidCallback onSignedOut;

  /// Talks to the server (nxAdminCall in the app) and shows short notices;
  /// passed in so the page can be rendered without the Rust core.
  final NxAdminCall call;
  final void Function(String text) toast;

  const NxAdminPage({
    super.key,
    required this.zh,
    required this.host,
    required this.myName,
    required this.onSignedOut,
    required this.call,
    required this.toast,
  });

  @override
  State<NxAdminPage> createState() => _NxAdminPageState();
}

class _NxAdminPageState extends State<NxAdminPage> {
  _Tab _tab = _Tab.users;
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _invites = [];
  List<Map<String, dynamic>> _devices = [];
  List<Map<String, dynamic>> _log = [];
  List<Map<String, dynamic>> _guests = [];
  Map<String, dynamic>? _server;

  String t(String key, [List<Object> args = const []]) =>
      nxHomeT(widget.zh, key, args);

  @override
  void initState() {
    super.initState();
    _load();
  }

  static List<Map<String, dynamic>> _list(
          Map<String, dynamic> body, String k) =>
      (body[k] as List? ?? []).whereType<Map<String, dynamic>>().toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Users are needed by every tab (names for invites, devices, log).
      final users = _list(await widget.call('GET', '/users'), 'users');
      List<Map<String, dynamic>> invites = _invites,
          devices = _devices,
          log = _log,
          guests = _guests;
      var server = _server;
      switch (_tab) {
        case _Tab.users:
          break;
        case _Tab.invites:
          invites = _list(await widget.call('GET', '/invites'), 'invites');
        case _Tab.devices:
          final body = await widget.call('GET', '/devices');
          devices = _list(body, 'devices');
        case _Tab.log:
          log = _list(await widget.call('GET', '/login-log'), 'entries');
        case _Tab.guests:
          guests = _list(await widget.call('GET', '/guests'), 'guests');
        case _Tab.server:
          server = await widget.call('GET', '/server');
      }
      if (!mounted) return;
      setState(() {
        _users = users;
        _invites = invites;
        _devices = devices;
        _log = log;
        _guests = guests;
        _server = server;
        _loading = false;
      });
    } on NxSignedOut {
      widget.onSignedOut();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is NxApiException ? e.message : e.toString();
        _loading = false;
      });
    }
  }

  /// Runs an admin action, shows the server's message on failure, reloads.
  Future<bool> _act(Future<void> Function() f) async {
    try {
      await f();
      await _load();
      return true;
    } on NxSignedOut {
      widget.onSignedOut();
    } on NxApiException catch (e) {
      widget.toast(e.message);
    } catch (e) {
      widget.toast(e.toString());
    }
    return false;
  }

  String _userName(dynamic id) {
    for (final u in _users) {
      if (u['id'] == id) {
        final d = '${u['display_name'] ?? ''}';
        return d.isNotEmpty ? d : '${u['name']}';
      }
    }
    return '–';
  }

  String _date(dynamic ts) {
    if (ts is! int || ts <= 0) return '–';
    final d = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  String _left(int seconds) {
    final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60;
    if (widget.zh) return h > 0 ? '$h 小时' : '$m 分钟';
    return h > 0 ? '${h}h' : '${m}m';
  }

  // ------------------------------------------------------------- layout

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(40, 28, 40, 120),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('admin.title'),
                      style: nxText(context,
                          size: 24,
                          weight: FontWeight.w600,
                          letterSpacing: -0.4)),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: widget.host,
                          style: nxText(context, size: 13, mono: true)),
                      TextSpan(text: '  ·  ${t('admin.closedReg')}'),
                    ]),
                    style: nxText(context, size: 13, color: c.muted),
                  ),
                ],
              ),
            ),
            NxButton(
                label: t('admin.invites.add'),
                icon: Icons.mail_outline_rounded,
                kind: NxButtonKind.outline,
                height: 34,
                onPressed: _addInvite),
            const SizedBox(width: 8),
            NxButton(
                label: t('admin.users.add'),
                icon: Icons.add,
                height: 34,
                onPressed: _addUser),
          ],
        ),
        const SizedBox(height: 22),
        _tabs(context),
        const SizedBox(height: 16),
        _toolbar(context),
        const SizedBox(height: 12),
        if (_error != null)
          NxNotice(t('admin.loadFailed', [_error!]))
        else if (_loading && _isEmpty)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))),
          )
        else
          NxCard(padding: EdgeInsets.zero, child: _content(context)),
      ],
    );
  }

  bool get _isEmpty => switch (_tab) {
        _Tab.users => _users.isEmpty,
        _Tab.invites => _invites.isEmpty,
        _Tab.devices => _devices.isEmpty,
        _Tab.log => _log.isEmpty,
        _Tab.guests => _guests.isEmpty,
        _Tab.server => _server == null,
      };

  Widget _tabs(BuildContext context) {
    final c = NxColors.of(context);
    final tabs = [
      (_Tab.users, t('admin.tab.users'), _users.length),
      (_Tab.invites, t('admin.tab.invites'), _invites.length),
      (_Tab.devices, t('admin.tab.devices'), _devices.length),
      (_Tab.guests, t('admin.tab.guests'), _guests.length),
      (_Tab.log, t('admin.tab.log'), 0),
      (_Tab.server, t('admin.tab.server'), 0),
    ];
    return Container(
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(
        children: [
          for (final (tab, label, count) in tabs)
            GestureDetector(
              onTap: () {
                if (_tab == tab) return;
                setState(() => _tab = tab);
                _load();
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  height: 38,
                  margin: const EdgeInsets.only(right: 22),
                  decoration: BoxDecoration(
                    border: Border(
                        bottom: BorderSide(
                            width: 2,
                            color: _tab == tab ? c.fg : Colors.transparent)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label,
                          style: nxText(context,
                              size: 14,
                              weight: _tab == tab
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: _tab == tab ? c.fg : c.muted)),
                      if (count > 0) ...[
                        const SizedBox(width: 6),
                        Text('$count',
                            style: nxText(context,
                                size: 12,
                                weight: FontWeight.w500,
                                color: c.muted)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final c = NxColors.of(context);
    final note = switch (_tab) {
      _Tab.users => t('admin.users.note'),
      _Tab.invites => t('admin.invites.note'),
      _Tab.devices => t('admin.devices.note'),
      _Tab.guests => t('admin.guests.note'),
      _Tab.log => '',
      _Tab.server => t('admin.server.note'),
    };
    return Row(
      children: [
        Expanded(
            child: Text(note,
                style: nxText(context, size: 13, color: c.muted, height: 1.4))),
        IconButton(
            tooltip: '',
            icon: Icon(Icons.refresh, size: 18, color: c.muted),
            onPressed: _loading ? null : _load),
      ],
    );
  }

  Widget _content(BuildContext context) {
    final rows = switch (_tab) {
      _Tab.users => _users.map((u) => _userRow(context, u)).toList(),
      _Tab.invites => _invites.map((i) => _inviteRow(context, i)).toList(),
      _Tab.devices => _devices.map((d) => _deviceRow(context, d)).toList(),
      _Tab.log => [
          _logHeader(context),
          ..._log.map((e) => _logRow(context, e)),
        ],
      _Tab.guests => _guests.map((g) => _guestRow(context, g)).toList(),
      _Tab.server => _serverRows(context),
    };
    if (_isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
            child: Text(t('admin.empty'),
                style: nxText(context,
                    size: 13, color: NxColors.of(context).muted))),
      );
    }
    return Column(children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) Divider(height: 1, color: NxColors.of(context).border),
        rows[i],
      ]
    ]);
  }

  Widget _row(BuildContext context,
      {required Widget lead,
      required String title,
      String? badge,
      bool badgeStrong = false,
      String sub = '',
      Widget? trailing}) {
    final c = NxColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          lead,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(title,
                        overflow: TextOverflow.ellipsis,
                        style:
                            nxText(context, size: 14, weight: FontWeight.w500)),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 8),
                    _Badge(badge, strong: badgeStrong),
                  ],
                ]),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(sub,
                      overflow: TextOverflow.ellipsis,
                      style: nxText(context, size: 12, color: c.muted)),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _avatar(BuildContext context, String name, {bool dim = false}) {
    final c = NxColors.of(context);
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.soft, shape: BoxShape.circle),
      child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: nxText(context,
              size: 13, weight: FontWeight.w600, color: dim ? c.muted : c.fg)),
    );
  }

  Widget _icon(BuildContext context, IconData icon) => Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
            color: NxColors.of(context).soft,
            borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, size: 16, color: NxColors.of(context).muted),
      );

  // -------------------------------------------------------------- users

  Widget _userRow(BuildContext context, Map<String, dynamic> u) {
    final name = '${u['name']}';
    final display = '${u['display_name'] ?? ''}';
    final disabled = u['status'] == 0;
    final admin = u['is_admin'] == true;
    final me = name == widget.myName;
    return _row(
      context,
      lead:
          _avatar(context, display.isNotEmpty ? display : name, dim: disabled),
      title: display.isNotEmpty ? '$display  ·  $name' : name,
      badge: disabled
          ? t('admin.users.disabled')
          : admin
              ? t('role.admin')
              : null,
      badgeStrong: admin && !disabled,
      sub: [
        if (me) t('admin.users.you'),
        t('admin.users.created', [_date(u['created_at'])]),
      ].join(' · '),
      trailing: me
          ? null
          : _MoreButton(items: [
              (
                admin
                    ? t('admin.users.removeAdmin')
                    : t('admin.users.makeAdmin'),
                false,
                () => _act(() => widget
                    .call('PUT', '/users/${u['id']}', {'is_admin': !admin}))
              ),
              (
                disabled ? t('admin.users.enable') : t('admin.users.disable'),
                false,
                () => _act(() => widget
                    .call('PUT', '/users/${u['id']}', {'disabled': !disabled}))
              ),
              (t('admin.users.resetPassword'), false, () => _resetPassword(u)),
              (t('admin.users.delete'), true, () => _deleteUser(u)),
            ]),
    );
  }

  Future<void> _addUser() async {
    final user = TextEditingController();
    final display = TextEditingController();
    final pass = TextEditingController();
    var isAdmin = false;
    String? error;
    var busy = false;
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, setDialog) {
        Future<void> submit() async {
          if (busy) return;
          setDialog(() {
            busy = true;
            error = null;
          });
          try {
            await widget.call('POST', '/users', {
              'username': user.text.trim(),
              'password': pass.text,
              'display_name': display.text.trim(),
              'is_admin': isAdmin,
            });
            if (context.mounted) Navigator.pop(context);
            _load();
          } on NxApiException catch (e) {
            setDialog(() => error = e.message);
          } on NxSignedOut {
            if (context.mounted) Navigator.pop(context);
            widget.onSignedOut();
          } finally {
            busy = false;
            if (context.mounted) setDialog(() {});
          }
        }

        return NxDialog(
          title: t('admin.users.add'),
          actions: [
            NxButton(
                label: t('common.cancel'),
                kind: NxButtonKind.outline,
                onPressed: () => Navigator.pop(context)),
            NxButton(
                label: t('admin.users.add'), loading: busy, onPressed: submit),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NxField(
                  label: t('admin.users.username'),
                  helper: t('admin.users.username.hint'),
                  controller: user,
                  autofocus: true),
              const SizedBox(height: 12),
              NxField(label: t('admin.users.display'), controller: display),
              const SizedBox(height: 12),
              NxField(
                  label: t('admin.users.password'),
                  helper: t('admin.users.password.hint'),
                  controller: pass,
                  obscure: true,
                  error: error,
                  onSubmitted: (_) => submit()),
              const SizedBox(height: 8),
              _Check(
                  label: t('admin.users.isAdmin'),
                  value: isAdmin,
                  onChanged: (v) => setDialog(() => isAdmin = v)),
            ],
          ),
        );
      }),
    );
    for (final c in [user, display, pass]) {
      c.dispose();
    }
  }

  Future<void> _resetPassword(Map<String, dynamic> u) async {
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => NxDialog(
        title: t('admin.users.reset.title', ['${u['name']}']),
        actions: [
          NxButton(
              label: t('common.cancel'),
              kind: NxButtonKind.outline,
              onPressed: () => Navigator.pop(context, false)),
          NxButton(
              label: t('common.save'),
              onPressed: () => Navigator.pop(context, true)),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('admin.users.reset.note'),
                style: nxText(context,
                    size: 13, color: NxColors.of(context).muted)),
            const SizedBox(height: 12),
            NxField(
                label: t('admin.users.password'),
                helper: t('admin.users.password.hint'),
                controller: pass,
                obscure: true,
                autofocus: true,
                onSubmitted: (_) => Navigator.pop(context, true)),
          ],
        ),
      ),
    );
    final value = pass.text;
    pass.dispose();
    if (ok == true) {
      await _act(
          () => widget.call('PUT', '/users/${u['id']}', {'password': value}));
    }
  }

  Future<void> _deleteUser(Map<String, dynamic> u) async {
    final ok = await _confirm(t('admin.users.delete'),
        t('admin.users.delete.confirm', ['${u['name']}']), t('common.delete'));
    if (ok) await _act(() => widget.call('DELETE', '/users/${u['id']}'));
  }

  // ------------------------------------------------------------ invites

  Widget _inviteRow(BuildContext context, Map<String, dynamic> i) {
    final state = '${i['state']}';
    final note = '${i['note'] ?? ''}';
    final expires = i['expires_at'] is int ? i['expires_at'] as int : 0;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final status = switch (state) {
      'active' => t('admin.invites.active', [_left(expires - now)]),
      'used' => t('admin.invites.used', [_userName(i['used_by'])]),
      _ => t('admin.invites.expired'),
    };
    return _row(
      context,
      lead: _icon(context, Icons.mail_outline),
      title: note.isNotEmpty ? note : '#${i['id']}',
      badge: status,
      badgeStrong: state == 'active',
      sub: '${_userName(i['created_by'])} · ${_date(i['created_at'])}',
      trailing: state == 'active'
          ? NxButton(
              label: t('admin.invites.revoke'),
              kind: NxButtonKind.outline,
              height: 30,
              onPressed: () =>
                  _act(() => widget.call('DELETE', '/invites/${i['id']}')))
          : null,
    );
  }

  // ------------------------------------------------------------- guests

  Widget _guestRow(BuildContext context, Map<String, dynamic> g) {
    final c = NxColors.of(context);
    final id = '${g['id']}';
    final host = '${g['hostname'] ?? ''}';
    final owner = '${g['owner_name'] ?? ''}'.isNotEmpty
        ? '${g['owner_name']}'
        : '${g['owner']}';
    final note = '${g['note'] ?? ''}';
    final online = g['status'] == 'online';
    final expires = g['expires_at'] is int ? g['expires_at'] as int : 0;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final how = switch ('${g['kind']}') {
      'help' => t('admin.guests.help', [owner]),
      'control' => t('admin.guests.control', [owner]),
      _ => t('admin.guests.once', [owner]),
    };
    final platform = switch ('${g['platform']}') {
      'windows' => NxPlatform.windows,
      'macos' => NxPlatform.macos,
      'linux' => NxPlatform.linux,
      _ => NxPlatform.unknown,
    };
    return _row(
      context,
      lead: Stack(clipBehavior: Clip.none, children: [
        _icon(context, nxPlatformIcon(platform)),
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: online ? const Color(0xFF22C55E) : c.muted,
              border: Border.all(color: c.bg, width: 2),
            ),
          ),
        ),
      ]),
      title: host.isNotEmpty ? '$host  ·  $id' : id,
      badge: online ? t('admin.guests.online') : t('admin.guests.offline'),
      badgeStrong: online,
      sub: [
        how,
        if (note.isNotEmpty) note,
        t('admin.guests.left', [_left(expires - now)]),
      ].join(' · '),
      trailing: NxButton(
          label: t('admin.guests.end'),
          kind: NxButtonKind.outline,
          height: 30,
          onPressed: () async {
            final ok = await _confirm(
                t('admin.guests.end.title'),
                t('admin.guests.end.body', [host.isNotEmpty ? host : id]),
                t('admin.guests.end'));
            if (ok) {
              await _act(() =>
                  widget.call('DELETE', '/guests/${Uri.encodeComponent(id)}'));
            }
          }),
    );
  }

  // ------------------------------------------------------------- server

  List<Widget> _serverRows(BuildContext context) {
    final s = _server ?? const {};
    final key = '${s['key'] ?? ''}';
    String yes(dynamic v) =>
        v == true ? t('admin.server.on') : t('admin.server.off');
    final rows = <(String, String, bool, Widget?)>[
      (t('admin.server.address'), '${s['url'] ?? widget.host}', true, null),
      (t('admin.server.version'), '${s['version'] ?? ''}', true, null),
      (
        t('admin.server.registration'),
        t('admin.server.inviteOnly'),
        false,
        null
      ),
      (
        t('admin.server.counts'),
        t('admin.server.countsValue',
            ['${s['users'] ?? 0}', '${s['devices'] ?? 0}']),
        false,
        null
      ),
      (
        t('admin.server.relay'),
        s['always_relay'] == true
            ? t('admin.server.relay.always')
            : t('admin.server.relay.auto'),
        false,
        null
      ),
      (t('admin.server.anonymous'), yes(s['allow_anonymous']), false, null),
      (
        t('admin.server.downloads'),
        'github.com/${s['release_repo'] ?? ''}',
        true,
        null
      ),
      (
        t('admin.server.key'),
        key,
        true,
        NxButton(
            label: t('admin.server.copy'),
            kind: NxButtonKind.outline,
            height: 30,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: key));
              widget.toast(t('admin.server.copied'));
            }),
      ),
    ];
    final c = NxColors.of(context);
    return [
      for (final (label, value, mono, trailing) in rows)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            SizedBox(
              width: 140,
              child:
                  Text(label, style: nxText(context, size: 13, color: c.muted)),
            ),
            Expanded(
              child: SelectableText(value,
                  maxLines: 1, style: nxText(context, size: 13, mono: mono)),
            ),
            if (trailing != null) trailing,
          ]),
        ),
    ];
  }

  Future<void> _addInvite() async {
    final note = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => NxDialog(
        title: t('admin.invites.add'),
        actions: [
          NxButton(
              label: t('common.cancel'),
              kind: NxButtonKind.outline,
              onPressed: () => Navigator.pop(context, false)),
          NxButton(
              label: t('admin.invites.add'),
              onPressed: () => Navigator.pop(context, true)),
        ],
        child: NxField(
            label: t('admin.invites.noteField'),
            controller: note,
            autofocus: true,
            onSubmitted: (_) => Navigator.pop(context, true)),
      ),
    );
    final text = note.text.trim();
    note.dispose();
    if (go != true) return;
    Map<String, dynamic>? created;
    final ok = await _act(() async {
      created = await widget.call('POST', '/invites', {'note': text});
    });
    if (!ok || created == null || !mounted) return;
    final share =
        t('admin.invites.share', [widget.host, '${created!['code']}']);
    await showDialog(
      context: context,
      builder: (context) => NxDialog(
        title: t('admin.invites.created'),
        actions: [
          NxButton(
              label: t('common.copy'),
              icon: Icons.copy_rounded,
              kind: NxButtonKind.outline,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: share));
                widget.toast(t('common.copied'));
              }),
          NxButton(
              label: t('common.done'), onPressed: () => Navigator.pop(context)),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('admin.invites.created.body'),
                style: nxText(context,
                    size: 13, color: NxColors.of(context).muted)),
            const SizedBox(height: 16),
            Center(
              child: SelectableText('${created!['code']}',
                  style: nxText(context,
                      size: 28,
                      weight: FontWeight.w600,
                      mono: true,
                      letterSpacing: 2)),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: NxColors.of(context).soft,
                  borderRadius: BorderRadius.circular(8)),
              child: SelectableText(share,
                  style: nxText(context, size: 13, height: 1.5)),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ devices

  Widget _deviceRow(BuildContext context, Map<String, dynamic> d) {
    final c = NxColors.of(context);
    final status = '${d['status']}';
    final dot = switch (status) {
      'online' => const Color(0xFF10B981),
      'busy' || 'abnormal' => const Color(0xFFF59E0B),
      _ => c.off,
    };
    final access = (d['access'] as List? ?? []);
    final owner = '${d['owner'] ?? ''}';
    final ownerUser = _users.where((u) => u['name'] == owner).firstOrNull;
    final ownerName = ownerUser == null ? owner : _userName(ownerUser['id']);
    return _row(
      context,
      lead: _icon(
          context,
          switch ('${d['platform']}') {
            'macos' => Icons.laptop_mac,
            'linux' => Icons.terminal,
            'android' => Icons.phone_android,
            _ => Icons.desktop_windows_outlined,
          }),
      title: '${d['name']}',
      badge: access.isEmpty
          ? null
          : t('admin.devices.sharedWith', [access.length]),
      sub: [
        owner.isEmpty
            ? t('admin.devices.noOwner')
            : t('admin.devices.owner', [ownerName]),
        'ID ${d['id']}',
        if ('${d['os']}'.isNotEmpty) '${d['os']}',
      ].join(' · '),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 16),
          NxButton(
              label: t('admin.devices.share'),
              kind: NxButtonKind.outline,
              height: 30,
              onPressed: () => _share(d)),
        ],
      ),
    );
  }

  Future<void> _share(Map<String, dynamic> d) async {
    final owner = '${d['owner'] ?? ''}';
    final chosen = <int>{
      for (final id in (d['access'] as List? ?? []))
        if (id is int) id
    };
    final candidates = _users.where((u) => '${u['name']}' != owner).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => NxDialog(
          title: t('admin.devices.share.title', ['${d['name']}']),
          actions: [
            NxButton(
                label: t('common.cancel'),
                kind: NxButtonKind.outline,
                onPressed: () => Navigator.pop(context, false)),
            NxButton(
                label: t('common.save'),
                onPressed: () => Navigator.pop(context, true)),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: candidates.isEmpty
                ? Text(t('admin.empty'),
                    style: nxText(context,
                        size: 13, color: NxColors.of(context).muted))
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final u in candidates)
                        _Check(
                          label: _userName(u['id']),
                          value: chosen.contains(u['id']),
                          onChanged: (v) => setDialog(() => v
                              ? chosen.add(u['id'] as int)
                              : chosen.remove(u['id'])),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
    if (ok == true) {
      await _act(() => widget.call(
          'PUT',
          '/devices/${Uri.encodeComponent('${d['id']}')}/access',
          {'user_ids': chosen.toList()}));
    }
  }

  // ---------------------------------------------------------------- log

  static const _logCols = [3, 3, 3, 3, 2];

  Widget _logCells(BuildContext context, List<Widget> cells) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(flex: _logCols[i], child: cells[i]),
        ]),
      );

  Widget _logHeader(BuildContext context) {
    final style = nxText(context,
        size: 12, weight: FontWeight.w500, color: NxColors.of(context).muted);
    return _logCells(context, [
      for (final k in ['time', 'user', 'ip', 'device', 'result'])
        Text(t('admin.log.col.$k'), style: style),
    ]);
  }

  Widget _logRow(BuildContext context, Map<String, dynamic> e) {
    final c = NxColors.of(context);
    final ok = e['ok'] == true;
    final reason = '${e['reason'] ?? ''}';
    final reasonText = reason.isEmpty ? '' : t('admin.log.reason.$reason');
    final style = nxText(context, size: 13);
    final mono = nxText(context, size: 12, mono: true, color: c.muted);
    return _logCells(context, [
      Text(_date(e['at']), style: mono),
      Text('${e['username']}', style: style, overflow: TextOverflow.ellipsis),
      Text('${e['ip']}', style: mono, overflow: TextOverflow.ellipsis),
      Text('${e['device_id'] ?? ''}',
          style: mono, overflow: TextOverflow.ellipsis),
      Text(
          [ok ? t('admin.log.ok') : t('admin.log.fail'), reasonText]
              .where((s) => s.isNotEmpty && !s.startsWith('admin.'))
              .join(' · '),
          overflow: TextOverflow.ellipsis,
          style: nxText(context,
              size: 13,
              weight: ok ? FontWeight.w400 : FontWeight.w500,
              color: ok ? c.fg : c.danger)),
    ]);
  }

  // ------------------------------------------------------------- shared

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => NxDialog(
        title: title,
        actions: [
          NxButton(
              label: t('common.cancel'),
              kind: NxButtonKind.outline,
              onPressed: () => Navigator.pop(context, false)),
          NxButton(
              label: action, onPressed: () => Navigator.pop(context, true)),
        ],
        child: Text(body,
            style: nxText(context,
                size: 14, color: NxColors.of(context).muted, height: 1.5)),
      ),
    );
    return ok == true;
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final bool strong;
  const _Badge(this.text, {this.strong = false});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: strong ? c.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: strong ? c.primary : c.border),
      ),
      child: Text(text,
          style: nxText(context,
              size: 11,
              weight: FontWeight.w500,
              color: strong ? c.primaryFg : c.muted)),
    );
  }
}

class _Check extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _Check(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: value ? c.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(4),
                border:
                    Border.all(color: value ? c.primary : c.border, width: 1.5),
              ),
              child: value
                  ? Icon(Icons.check, size: 12, color: c.primaryFg)
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: nxText(context, size: 14))),
          ],
        ),
      ),
    );
  }
}

/// "..." button with a menu; items are (label, destructive, action).
class _MoreButton extends StatelessWidget {
  final List<(String, bool, VoidCallback)> items;
  const _MoreButton({required this.items});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return PopupMenuButton<int>(
      tooltip: '',
      icon: Icon(Icons.more_horiz, size: 18, color: c.muted),
      color: c.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: c.border)),
      onSelected: (i) => items[i].$3(),
      itemBuilder: (context) => [
        for (var i = 0; i < items.length; i++)
          PopupMenuItem(
            value: i,
            height: 36,
            child: Text(items[i].$1,
                style: nxText(context,
                    size: 13, color: items[i].$2 ? c.danger : c.fg)),
          ),
      ],
    );
  }
}
