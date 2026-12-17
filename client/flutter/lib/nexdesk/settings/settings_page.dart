// nexdesk settings: the handful of options people change, grouped the way
// they think about them. Everything else stays reachable through
// "All settings" (the upstream page).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../menu.dart';
import '../theme.dart';

/// What the page reads and changes. Passed in so the page can be rendered
/// without the Rust core.
abstract class NxSettingsApi {
  String option(String key);
  Future<void> setOption(String key, String value);
  String localOption(String key);
  Future<void> setLocalOption(String key, String value);
  String userDefault(String key);
  Future<void> setUserDefault(String key, String value);

  String get myId;
  String get oneTimePassword;
  String get version;
  ThemeMode get themeMode;

  /// Null when signed out.
  ({String nickname, String username, String server})? get account;

  Future<void> setThemeMode(ThemeMode mode);
  Future<void> languageChanged();
  Future<bool> setPermanentPassword(String password);
  Future<void> refreshOneTimePassword();
  void editNickname();
  void signOut();
  void signIn();
  void openAll();
  void toast(String text);

  /// Fires when the ID or one-time password changes.
  Listenable get changes;
}

const _kStop = 'stop-service';
const _kDirect = 'direct-server';
const _kRotate = 'nx-temporary-password-rotate-hours';
const _kLang = 'lang';
const _kQuality = 'image_quality';
const _kCursor = 'show_remote_cursor';
const _kMute = 'disable_audio';

const Map<String, (String, String)> _text = {
  'title': ('设置', 'Settings'),
  'nav.general': ('通用', 'General'),
  'nav.access': ('访问本机', 'This computer'),
  'nav.view': ('远程画面', 'Remote screen'),
  'nav.network': ('网络', 'Network'),
  'nav.account': ('账户', 'Account'),
  'nav.about': ('关于', 'About'),
  'lang': ('语言', 'Language'),
  'lang.system': ('跟随系统', 'System'),
  'theme': ('外观', 'Appearance'),
  'theme.system': ('跟随系统', 'System'),
  'theme.light': ('浅色', 'Light'),
  'theme.dark': ('深色', 'Dark'),
  'allow': ('允许别人连接这台电脑', 'Allow others to connect to this computer'),
  'id': ('本机 ID', 'This computer\'s ID'),
  'copy': ('复制', 'Copy'),
  'copied': ('已复制', 'Copied'),
  'fixed': ('固定密码', 'Fixed password'),
  'fixed.note': (
    '知道密码就能直接连，不用你点允许',
    'Anyone with it connects without asking you'
  ),
  'fixed.change': ('修改', 'Change'),
  'fixed.title': ('修改固定密码', 'Change fixed password'),
  'fixed.field': ('新密码', 'New password'),
  'fixed.hint': ('留空就是不用固定密码', 'Leave empty to turn it off'),
  'fixed.saved': ('已保存', 'Saved'),
  'fixed.bad': ('密码不符合要求', 'This password isn\'t allowed'),
  'otp': ('一次性密码', 'One-time password'),
  'otp.note': ('用过一次或到时间就换', 'Changes after each use, and on a timer'),
  'otp.every': ('每 {} 小时', 'Every {} h'),
  'otp.never': ('不按时间换', 'Not on a timer'),
  'otp.new': ('换一个', 'New one'),
  'direct': ('局域网直连', 'Direct on local network'),
  'direct.note': (
    '同一个网络里的设备不经过服务器',
    'Devices on the same network skip the server'
  ),
  'more': ('全部设置', 'All settings'),
  'more.note': (
    '代理、中继、录屏、权限等不常用的设置',
    'Proxy, relay, recording, permissions and more'
  ),
  'open': ('打开', 'Open'),
  'quality': ('默认画质', 'Default quality'),
  'quality.auto': ('自动', 'Auto'),
  'quality.clear': ('清晰', 'Clear'),
  'quality.smooth': ('流畅', 'Smooth'),
  'cursor': ('显示对方的鼠标', 'Show their cursor'),
  'sound': ('播放对方的声音', 'Play their sound'),
  'acct.none': ('还没有登录', 'Not signed in'),
  'acct.nick': ('昵称', 'Nickname'),
  'acct.user': ('用户名', 'Username'),
  'acct.server': ('服务器', 'Server'),
  'acct.edit': ('修改', 'Change'),
  'acct.out': ('退出登录', 'Sign out'),
  'acct.in': ('登录', 'Sign in'),
  'about.version': ('版本', 'Version'),
  'about.license': ('许可证', 'License'),
  'about.based': ('AGPL-3.0 · 基于 RustDesk', 'AGPL-3.0 · based on RustDesk'),
  'save': ('保存', 'Save'),
  'cancel': ('取消', 'Cancel'),
};

enum _Section { general, access, view, network, account, about }

class NxSettingsPage extends StatefulWidget {
  final bool zh;
  final NxSettingsApi api;
  const NxSettingsPage({super.key, required this.zh, required this.api});

  @override
  State<NxSettingsPage> createState() => _NxSettingsPageState();
}

class _NxSettingsPageState extends State<NxSettingsPage> {
  _Section _section = _Section.access;

  NxSettingsApi get api => widget.api;
  String t(String key, [List<Object> args = const []]) {
    final e = _text[key];
    var s = e == null ? key : (widget.zh ? e.$1 : e.$2);
    for (final a in args) {
      s = s.replaceFirst('{}', '$a');
    }
    return s;
  }

  @override
  void initState() {
    super.initState();
    api.changes.addListener(_changed);
  }

  @override
  void dispose() {
    api.changes.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final nav = [
      (_Section.general, Icons.tune_rounded, t('nav.general')),
      (_Section.access, Icons.lock_outline_rounded, t('nav.access')),
      (_Section.view, Icons.desktop_windows_outlined, t('nav.view')),
      (_Section.network, Icons.public_rounded, t('nav.network')),
      (_Section.account, Icons.person_outline_rounded, t('nav.account')),
      (_Section.about, Icons.info_outline_rounded, t('nav.about')),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 24, 40, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('title'),
              style: nxText(context, size: 24, weight: FontWeight.w600)),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 180,
                  child: Column(
                    children: [
                      for (final n in nav)
                        _NavItem(
                          icon: n.$2,
                          label: n.$3,
                          active: _section == n.$1,
                          onTap: () => setState(() => _section = n.$1),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 40),
                Expanded(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 120),
                        children: _content(context, c),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _content(BuildContext context, NxColors c) {
    switch (_section) {
      case _Section.general:
        final lang = api.localOption(_kLang);
        final langLabel = lang.startsWith('zh')
            ? '中文'
            : lang == 'en'
                ? 'English'
                : t('lang.system');
        final mode = api.themeMode;
        return [
          _group(t('nav.general'), [
            _row(
              t('lang'),
              trailing: _pick<String>(
                label: langLabel,
                items: [
                  ('default', t('lang.system')),
                  ('zh-cn', '中文'),
                  ('en', 'English'),
                ],
                onPick: (v) async {
                  await api.setLocalOption(_kLang, v);
                  await api.languageChanged();
                  if (mounted) setState(() {});
                },
              ),
            ),
            _row(
              t('theme'),
              trailing: _pick<ThemeMode>(
                label: t(mode == ThemeMode.light
                    ? 'theme.light'
                    : mode == ThemeMode.dark
                        ? 'theme.dark'
                        : 'theme.system'),
                items: [
                  (ThemeMode.system, t('theme.system')),
                  (ThemeMode.light, t('theme.light')),
                  (ThemeMode.dark, t('theme.dark')),
                ],
                onPick: (v) async {
                  await api.setThemeMode(v);
                  if (mounted) setState(() {});
                },
              ),
            ),
          ]),
        ];
      case _Section.access:
        final hours = int.tryParse(api.option(_kRotate).trim()) ?? 2;
        return [
          _group(t('nav.access'), [
            _row(t('allow'),
                trailing: _switch(api.option(_kStop) != 'Y',
                    (v) => _set(_kStop, v ? '' : 'Y'))),
            _row(
              t('id'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(api.myId,
                    style: nxText(context,
                        size: 15, weight: FontWeight.w500, mono: true)),
                const SizedBox(width: 4),
                _iconButton(Icons.copy_rounded, t('copy'), () {
                  Clipboard.setData(ClipboardData(text: api.myId));
                  api.toast(t('copied'));
                }),
              ]),
            ),
            _row(
              t('fixed'),
              note: t('fixed.note'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('••••••••',
                    style: nxText(context, color: c.muted, mono: true)),
                const SizedBox(width: 12),
                NxButton(
                    label: t('fixed.change'),
                    kind: NxButtonKind.outline,
                    height: 34,
                    onPressed: _changeFixed),
              ]),
            ),
            _row(
              t('otp'),
              note: t('otp.note'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(api.oneTimePassword,
                    style: nxText(context,
                        size: 15, weight: FontWeight.w500, mono: true)),
                const SizedBox(width: 4),
                _iconButton(Icons.refresh_rounded, t('otp.new'),
                    () => api.refreshOneTimePassword()),
                const SizedBox(width: 8),
                _pick<int>(
                  label: hours == 0 ? t('otp.never') : t('otp.every', [hours]),
                  items: [
                    for (final h in [1, 2, 6, 12, 24]) (h, t('otp.every', [h])),
                    (0, t('otp.never')),
                  ],
                  onPick: (v) => _set(_kRotate, '$v'),
                ),
              ]),
            ),
          ]),
        ];
      case _Section.view:
        final q = api.userDefault(_kQuality);
        final qLabel = q == 'best'
            ? t('quality.clear')
            : q == 'low'
                ? t('quality.smooth')
                : t('quality.auto');
        return [
          _group(t('nav.view'), [
            _row(
              t('quality'),
              trailing: _pick<String>(
                label: qLabel,
                items: [
                  ('balanced', t('quality.auto')),
                  ('best', t('quality.clear')),
                  ('low', t('quality.smooth')),
                ],
                onPick: (v) => _setDefault(_kQuality, v),
              ),
            ),
            _row(t('cursor'),
                trailing: _switch(api.userDefault(_kCursor) == 'Y',
                    (v) => _setDefault(_kCursor, v ? 'Y' : ''))),
            _row(t('sound'),
                trailing: _switch(api.userDefault(_kMute) != 'Y',
                    (v) => _setDefault(_kMute, v ? '' : 'Y'))),
          ]),
        ];
      case _Section.network:
        return [
          _group(t('nav.network'), [
            _row(t('direct'),
                note: t('direct.note'),
                trailing: _switch(api.option(_kDirect) == 'Y',
                    (v) => _set(_kDirect, v ? 'Y' : ''))),
            _row(t('more'),
                note: t('more.note'),
                trailing: NxButton(
                    label: t('open'),
                    kind: NxButtonKind.outline,
                    height: 34,
                    onPressed: api.openAll)),
          ]),
        ];
      case _Section.account:
        final a = api.account;
        if (a == null) {
          return [
            _group(t('nav.account'), [
              _row(t('acct.none'),
                  trailing: NxButton(
                      label: t('acct.in'), height: 34, onPressed: api.signIn)),
            ]),
          ];
        }
        return [
          _group(t('nav.account'), [
            _row(t('acct.nick'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(a.nickname, style: nxText(context)),
                  const SizedBox(width: 12),
                  NxButton(
                      label: t('acct.edit'),
                      kind: NxButtonKind.outline,
                      height: 34,
                      onPressed: api.editNickname),
                ])),
            _row(t('acct.user'),
                trailing: Text(a.username,
                    style: nxText(context, color: c.muted, mono: true))),
            _row(t('acct.server'),
                trailing: Text(a.server,
                    style: nxText(context, color: c.muted, mono: true))),
            _row('',
                trailing: NxButton(
                    label: t('acct.out'),
                    kind: NxButtonKind.outline,
                    height: 34,
                    onPressed: api.signOut)),
          ]),
        ];
      case _Section.about:
        return [
          _group(t('nav.about'), [
            _row(t('about.version'),
                trailing: Text(api.version,
                    style: nxText(context, color: c.muted, mono: true))),
            _row(t('about.license'),
                trailing: Text(t('about.based'),
                    style: nxText(context, color: c.muted))),
            _row(t('more'),
                note: t('more.note'),
                trailing: NxButton(
                    label: t('open'),
                    kind: NxButtonKind.outline,
                    height: 34,
                    onPressed: api.openAll)),
          ]),
        ];
    }
  }

  Future<void> _set(String key, String value) async {
    await api.setOption(key, value);
    if (mounted) setState(() {});
  }

  Future<void> _setDefault(String key, String value) async {
    await api.setUserDefault(key, value);
    if (mounted) setState(() {});
  }

  Future<void> _changeFixed() async {
    final ctl = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (ctx) => NxDialog(
        title: t('fixed.title'),
        actions: [
          NxButton(
              label: t('cancel'),
              kind: NxButtonKind.outline,
              onPressed: () => Navigator.of(ctx).pop()),
          NxButton(
              label: t('save'),
              onPressed: () => Navigator.of(ctx).pop(ctl.text)),
        ],
        child: NxField(
          label: t('fixed.field'),
          controller: ctl,
          obscure: true,
          autofocus: true,
          helper: t('fixed.hint'),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
      ),
    );
    if (pw == null) return;
    final ok = await api.setPermanentPassword(pw.trim());
    api.toast(t(ok ? 'fixed.saved' : 'fixed.bad'));
  }

  // ---------------------------------------------------------------- parts

  Widget _group(String title, List<Widget> rows) {
    final c = NxColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: nxText(context, size: 15, weight: FontWeight.w600)),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Container(height: 1, color: c.border),
                  rows[i],
                ]
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String title, {String? note, required Widget trailing}) {
    final c = NxColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (title.isNotEmpty)
                    Text(title,
                        style: nxText(context, weight: FontWeight.w500)),
                  if (note != null) ...[
                    const SizedBox(height: 3),
                    Text(note,
                        style: nxText(context, size: 13, color: c.muted)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 16),
            trailing,
          ],
        ),
      ),
    );
  }

  Widget _switch(bool on, ValueChanged<bool> onChanged) =>
      NxSwitch(value: on, onChanged: onChanged);

  Widget _iconButton(IconData icon, String tip, VoidCallback onTap) {
    final c = NxColors.of(context);
    return Tooltip(
      message: tip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
            width: 34, height: 34, child: Icon(icon, size: 16, color: c.muted)),
      ),
    );
  }

  Widget _pick<T>({
    required String label,
    required List<(T, String)> items,
    required ValueChanged<T> onPick,
  }) {
    final c = NxColors.of(context);
    return Builder(builder: (ctx) {
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () async {
          final box = ctx.findRenderObject() as RenderBox?;
          if (box == null) return;
          final at =
              box.localToGlobal(Offset(box.size.width / 2, box.size.height));
          final v = await nxShowMenu<T>(ctx,
              anchor: at,
              items: [for (final i in items) NxMenuItem(i.$1, i.$2)]);
          if (v != null) onPick(v);
        },
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: c.border),
            color: c.bg,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label,
                style: nxText(context, size: 13.5, weight: FontWeight.w500)),
            const SizedBox(width: 6),
            Icon(Icons.expand_more_rounded, size: 16, color: c.muted),
          ]),
        ),
      );
    });
  }
}

class _NavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _NavItem(
      {required this.icon,
      required this.label,
      required this.active,
      required this.onTap});

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final on = widget.active;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 36,
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: on || _hover ? c.soft : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(children: [
            Icon(widget.icon, size: 16, color: on ? c.fg : c.muted),
            const SizedBox(width: 10),
            Text(widget.label,
                style: nxText(context,
                    weight: on ? FontWeight.w600 : FontWeight.w500,
                    color: on ? c.fg : c.muted)),
          ]),
        ),
      ),
    );
  }
}

/// shadcn switch: 36×20 pill, primary when on.
class NxSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  const NxSwitch({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Semantics(
      toggled: value,
      child: MouseRegion(
        cursor: onChanged == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 36,
            height: 20,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value ? c.primary : c.border,
              borderRadius: BorderRadius.circular(999),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: value ? c.primaryFg : Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 2,
                        offset: Offset(0, 1))
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
