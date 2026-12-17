// "My devices" home page, v4 design (https://claude.ai/artifact/TZbebz8ZuTGGKhPsTTfit8).
// Pure UI: everything comes in through [NxHomeData] and callbacks, so the
// page can be rendered and checked without the Rust core (see home_page.dart
// for the glue).

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// macOS uses ⌘ for app shortcuts; Windows and Linux use Ctrl.
bool get _mac => defaultTargetPlatform == TargetPlatform.macOS;

/// The hint shown for a shortcut, e.g. "Ctrl K" or "⌘K".
String nxShortcutLabel(String key) => _mac ? '⌘$key' : 'Ctrl $key';

SingleActivator _cmd(LogicalKeyboardKey key) =>
    SingleActivator(key, control: !_mac, meta: _mac);

enum NxStatus { online, busy, abnormal, offline }

enum NxPlatform { windows, macos, linux, android, unknown }

class NxDevice {
  final String id;
  final String name;
  final String os;
  final NxPlatform platform;
  final NxStatus status;
  final bool isSelf;

  /// "已在线 3 天", "2 天前在线", "10 分钟前连接"...
  final String meta;

  /// No desktop to show (e.g. SSH-only); the card shows an icon instead.
  final bool headless;

  /// Optional one-frame, already blurred desktop picture.
  final ImageProvider? thumbnail;

  const NxDevice({
    required this.id,
    required this.name,
    required this.os,
    required this.platform,
    required this.status,
    this.isSelf = false,
    this.meta = '',
    this.headless = false,
    this.thumbnail,
  });

  bool get canConnect => status != NxStatus.offline && !isSelf;
  bool get isUp => status != NxStatus.offline;
}

class NxGroup {
  final String id;
  final String name;

  /// "主服务器", "管理员", "成员", "局域网"...
  final String role;
  final bool primary;

  /// A nexdesk server. Only these appear in the server filter; "本机",
  /// "局域网" and "临时协助" are groups, not servers.
  final bool isServer;
  final String host;
  final String note;
  final bool canManage;
  final List<NxDevice> devices;

  /// Shown instead of devices, e.g. "登录后显示这台服务器上的设备".
  final String? emptyText;
  final String? emptyAction;
  final VoidCallback? onEmptyAction;

  const NxGroup({
    required this.id,
    required this.name,
    required this.role,
    this.primary = false,
    this.isServer = false,
    this.host = '',
    this.note = '',
    this.canManage = false,
    this.devices = const [],
    this.emptyText,
    this.emptyAction,
    this.onEmptyAction,
  });
}

/// Every text the page shows, so the view needs no translation lookups.
class NxHomeText {
  final String title;
  final String Function(int on, int off, int servers) summary;
  final String recent;
  final String searchHint;
  final String serverFilterLabel;
  final String all;
  final String online;
  final String busyOrAbnormal;
  final String offline;
  final String Function(NxStatus status, bool isSelf) badge;
  final String connect;
  final String fileTransfer;
  final String more;
  final String manage;
  final String Function(int on, int total) groupSummary;
  final String gridView;
  final String listView;
  final String colDevice;
  final String colStatus;
  final String colId;
  final String colLastOnline;
  final String headless;
  final String noDevices;
  final String themeToLight;
  final String themeToDark;
  final String dockDevices;
  final String dockAssist;
  final String dockAdmin;
  final String dockSettings;
  final String dockAdd;
  final String dockHelp;

  const NxHomeText({
    required this.title,
    required this.summary,
    required this.recent,
    required this.searchHint,
    required this.serverFilterLabel,
    required this.all,
    required this.online,
    required this.busyOrAbnormal,
    required this.offline,
    required this.badge,
    required this.connect,
    required this.fileTransfer,
    required this.more,
    required this.manage,
    required this.groupSummary,
    required this.gridView,
    required this.listView,
    required this.colDevice,
    required this.colStatus,
    required this.colId,
    required this.colLastOnline,
    required this.headless,
    required this.noDevices,
    required this.themeToLight,
    required this.themeToDark,
    required this.dockDevices,
    required this.dockAssist,
    required this.dockAdmin,
    required this.dockSettings,
    required this.dockAdd,
    required this.dockHelp,
  });
}

class NxHomeData {
  final List<NxGroup> groups;
  final List<NxDevice> recent;
  final String avatarText;
  final String accountLabel;
  final bool isAdmin;

  const NxHomeData({
    required this.groups,
    required this.recent,
    required this.avatarText,
    required this.accountLabel,
    required this.isAdmin,
  });
}

class NxHomeCallbacks {
  final void Function(NxDevice d) onConnect;
  final void Function(NxDevice d) onFileTransfer;
  final void Function(NxDevice d, Offset globalPosition) onMore;

  /// Enter in the search box with no matching device: connect to the ID.
  final void Function(String text) onSearchSubmit;
  final VoidCallback onToggleTheme;
  final VoidCallback onAssist;
  final VoidCallback onAdmin;
  final VoidCallback onSettings;

  /// "+" in the dock; [anchor] is the top centre of the button.
  final void Function(Offset anchor) onAdd;

  /// Shown in the dock only when this computer keeps help links.
  final VoidCallback? onHelp;
  final void Function(Offset globalPosition) onAccount;
  final void Function(NxGroup g) onManage;
  final VoidCallback? onShowAllRecent;

  const NxHomeCallbacks({
    required this.onConnect,
    required this.onFileTransfer,
    required this.onMore,
    required this.onSearchSubmit,
    required this.onToggleTheme,
    required this.onAssist,
    required this.onAdmin,
    required this.onSettings,
    required this.onAdd,
    required this.onAccount,
    required this.onManage,
    this.onShowAllRecent,
    this.onHelp,
  });
}

enum _Filter { all, online, warn, offline }

class NxHomeView extends StatefulWidget {
  final NxHomeData data;
  final NxHomeText text;
  final NxHomeCallbacks on;

  /// Shown above the device list, e.g. install or permission notices.
  final Widget? notices;

  /// Another page (server admin) shown in place of the devices, with the
  /// header and dock kept. [onDevices] goes back to the devices.
  final Widget? page;

  /// Which dock item the [page] belongs to: 'admin' or 'settings'.
  final String? activePage;
  final VoidCallback? onDevices;

  const NxHomeView({
    super.key,
    required this.data,
    required this.text,
    required this.on,
    this.notices,
    this.page,
    this.activePage,
    this.onDevices,
  });

  @override
  State<NxHomeView> createState() => _NxHomeViewState();
}

class _NxHomeViewState extends State<NxHomeView> {
  _Filter _filter = _Filter.all;
  bool _grid = true;
  String? _server; // null: all servers
  final Set<String> _closed = {};
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();
  final _addKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool _matches(NxDevice d) {
    switch (_filter) {
      case _Filter.all:
        break;
      case _Filter.online:
        if (d.status != NxStatus.online) return false;
        break;
      case _Filter.warn:
        if (d.status != NxStatus.busy && d.status != NxStatus.abnormal) {
          return false;
        }
        break;
      case _Filter.offline:
        if (d.status != NxStatus.offline) return false;
        break;
    }
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return d.name.toLowerCase().contains(q) ||
        d.id.replaceAll(' ', '').contains(q.replaceAll(' ', ''));
  }

  static int _order(NxStatus s) => switch (s) {
        NxStatus.online => 0,
        NxStatus.busy => 1,
        NxStatus.abnormal => 1,
        NxStatus.offline => 2,
      };

  List<NxDevice> get _allDevices => [
        for (final g in widget.data.groups)
          if (_server == null || _server == g.id) ...g.devices
      ];

  void _submitSearch(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    final hits =
        _allDevices.where(_matches).where((d) => d.canConnect).toList();
    if (hits.length == 1) {
      widget.on.onConnect(hits.first);
    } else {
      widget.on.onSearchSubmit(q);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final t = widget.text;
    final all = _allDevices;
    final on = all.where((d) => d.isUp).length;
    final groups = widget.data.groups
        .where((g) => _server == null || _server == g.id)
        .toList();
    return CallbackShortcuts(
      bindings: {
        _cmd(LogicalKeyboardKey.keyK): () => _searchFocus.requestFocus(),
        _cmd(LogicalKeyboardKey.digit1): () {
          if (widget.page != null) widget.onDevices?.call();
        },
        _cmd(LogicalKeyboardKey.digit2): widget.on.onAssist,
        if (widget.data.isAdmin)
          _cmd(LogicalKeyboardKey.digit3): widget.on.onAdmin,
        _cmd(LogicalKeyboardKey.comma): widget.on.onSettings,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          color: c.bg,
          child: Stack(
            children: [
              Column(
                children: [
                  _header(context, groups.length),
                  if (widget.page != null)
                    Expanded(child: widget.page!)
                  else
                    Expanded(
                      child: ListView(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(40, 28, 40, 120),
                        children: [
                          if (widget.notices != null) widget.notices!,
                          _titleRow(context, on, all.length - on),
                          if (widget.data.recent.isNotEmpty &&
                              _search.text.isEmpty) ...[
                            const SizedBox(height: 28),
                            _sectionTitle(context, Icons.schedule, t.recent),
                            const SizedBox(height: 12),
                            _cards(context, widget.data.recent),
                          ],
                          for (final g in groups) ...[
                            const SizedBox(height: 32),
                            _group(context, g),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 20,
                child: Center(child: _dock(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- header

  Widget _header(BuildContext context, int serverCount) {
    final c = NxColors.of(context);
    final t = widget.text;
    final dark = c.dark;
    final servers = widget.data.groups.where((g) => g.isServer).toList();
    final current = _server == null
        ? t.all
        : servers
            .firstWhere((g) => g.id == _server, orElse: () => servers.first)
            .name;
    return Container(
      height: 60,
      padding: const EdgeInsets.fromLTRB(20, 0, 24, 0),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(
        children: [
          const NxWordmark(),
          if (servers.isNotEmpty)
            Container(
                width: 1,
                height: 18,
                color: c.border,
                margin: const EdgeInsets.symmetric(horizontal: 16)),
          if (servers.isNotEmpty)
            PopupMenuButton<String?>(
              tooltip: '',
              offset: const Offset(0, 40),
              color: c.bg,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: c.border)),
              onSelected: (v) => setState(() => _server = v),
              itemBuilder: (_) => [
                PopupMenuItem<String?>(
                    value: null, child: Text(t.all, style: nxText(context))),
                for (final g in servers)
                  PopupMenuItem<String?>(
                      value: g.id, child: Text(g.name, style: nxText(context))),
              ],
              child: _OutlineBox(
                height: 34,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.dns_outlined, size: 15, color: c.muted),
                  const SizedBox(width: 8),
                  Text(t.serverFilterLabel,
                      style: nxText(context, size: 13.5, color: c.muted)),
                  const SizedBox(width: 6),
                  Text(current,
                      style:
                          nxText(context, size: 13.5, weight: FontWeight.w500)),
                  const SizedBox(width: 6),
                  Icon(Icons.keyboard_arrow_down, size: 16, color: c.muted),
                ]),
              ),
            ),
          const Spacer(),
          SizedBox(
            width: 280,
            height: 36,
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              onSubmitted: _submitSearch,
              style: nxText(context, size: 14),
              cursorColor: c.fg,
              decoration: InputDecoration(
                isDense: true,
                hintText: t.searchHint,
                hintStyle: nxText(context, size: 14, color: c.muted),
                prefixIcon: Icon(Icons.search, size: 16, color: c.muted),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 36, minHeight: 36),
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Center(
                    widthFactor: 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                          color: c.soft,
                          border: Border.all(color: c.border),
                          borderRadius: BorderRadius.circular(4)),
                      child: Text(nxShortcutLabel('K'),
                          style: nxText(context,
                              size: 11,
                              weight: FontWeight.w500,
                              mono: true,
                              color: c.muted)),
                    ),
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 9),
                filled: true,
                fillColor: c.bg,
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: c.border)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: c.muted, width: 1.5)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          _IconButton(
            icon: dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            tooltip: dark ? t.themeToLight : t.themeToDark,
            onTap: widget.on.onToggleTheme,
          ),
          const SizedBox(width: 6),
          Builder(builder: (context) {
            return Tooltip(
              message: widget.data.accountLabel,
              child: GestureDetector(
                onTapDown: (d) => widget.on.onAccount(d.globalPosition),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.soft,
                        border: Border.all(color: c.border)),
                    child: widget.data.avatarText.isEmpty
                        ? Icon(Icons.person_outline, size: 18, color: c.muted)
                        : Text(widget.data.avatarText,
                            style: nxText(context,
                                size: 13, weight: FontWeight.w600)),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _titleRow(BuildContext context, int on, int off) {
    final c = NxColors.of(context);
    final t = widget.text;
    final all = _allDevices;
    int count(bool Function(NxDevice) f) => all.where(f).length;
    final filters = [
      (_Filter.all, t.all, null, all.length),
      (
        _Filter.online,
        t.online,
        NxStatus.online,
        count((d) => d.status == NxStatus.online)
      ),
      (
        _Filter.warn,
        t.busyOrAbnormal,
        NxStatus.busy,
        count((d) => d.status == NxStatus.busy || d.status == NxStatus.abnormal)
      ),
      (
        _Filter.offline,
        t.offline,
        NxStatus.offline,
        count((d) => d.status == NxStatus.offline)
      ),
    ];
    final summary =
        t.summary(on, off, widget.data.groups.where((g) => g.isServer).length);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      runSpacing: 16,
      spacing: 24,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t.title,
                style: nxText(context,
                    size: 24,
                    weight: FontWeight.w600,
                    height: 32 / 24,
                    letterSpacing: -0.48)),
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              const NxStatusDot(NxStatus.online),
              const SizedBox(width: 6),
              Text(summary, style: nxText(context, size: 14, color: c.muted)),
            ]),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                  color: c.soft, borderRadius: BorderRadius.circular(8)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final f in filters)
                    _Segment(
                      active: _filter == f.$1,
                      onTap: () => setState(() => _filter = f.$1),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (f.$3 != null) ...[
                          NxStatusDot(f.$3!),
                          const SizedBox(width: 6),
                        ],
                        Text(f.$2,
                            style: nxText(context,
                                size: 13,
                                weight: FontWeight.w500,
                                color: _filter == f.$1 ? c.fg : c.muted)),
                        const SizedBox(width: 6),
                        Text('${f.$4}',
                            style: nxText(context, size: 13, color: c.muted)),
                      ]),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _OutlineBox(
              padding: EdgeInsets.zero,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _ViewToggle(
                    icon: Icons.grid_view_rounded,
                    tooltip: t.gridView,
                    active: _grid,
                    onTap: () => setState(() => _grid = true)),
                Container(width: 1, height: 34, color: c.border),
                _ViewToggle(
                    icon: Icons.view_list_rounded,
                    tooltip: t.listView,
                    active: !_grid,
                    onTap: () => setState(() => _grid = false)),
              ]),
            ),
          ],
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, IconData icon, String text) {
    final c = NxColors.of(context);
    return SizedBox(
      height: 32,
      child: Row(children: [
        Icon(icon, size: 16, color: c.muted),
        const SizedBox(width: 10),
        Text(text, style: nxText(context, size: 15, weight: FontWeight.w600)),
      ]),
    );
  }

  // ---------------------------------------------------------------- groups

  Widget _group(BuildContext context, NxGroup g) {
    final c = NxColors.of(context);
    final t = widget.text;
    final open = !_closed.contains(g.id);
    final devices = g.devices.where(_matches).toList()
      ..sort((a, b) => _order(a.status).compareTo(_order(b.status)));
    final on = g.devices.where((d) => d.isUp).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 32,
          child: Row(
            children: [
              _IconButton(
                icon: open ? Icons.keyboard_arrow_down : Icons.chevron_right,
                size: 24,
                iconSize: 16,
                tooltip: g.name,
                onTap: () => setState(
                    () => open ? _closed.add(g.id) : _closed.remove(g.id)),
              ),
              const SizedBox(width: 6),
              Text(g.name,
                  style: nxText(context, size: 15, weight: FontWeight.w600)),
              if (g.role.isNotEmpty) ...[
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: g.primary ? c.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: g.primary ? c.primary : c.border),
                  ),
                  child: Text(g.role,
                      style: nxText(context,
                          size: 12,
                          weight: FontWeight.w500,
                          color: g.primary ? c.primaryFg : c.muted)),
                ),
              ],
              if (g.host.isNotEmpty) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Text(g.host,
                      overflow: TextOverflow.ellipsis,
                      style: nxText(context,
                          size: 12.5, mono: true, color: c.muted)),
                ),
              ],
              if (g.note.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text('· ${g.note}',
                    style: nxText(context, size: 12.5, color: c.muted)),
              ],
              const Spacer(),
              if (g.devices.isNotEmpty)
                Text(t.groupSummary(on, g.devices.length),
                    style: nxText(context, size: 13, color: c.muted)),
              if (g.canManage) ...[
                const SizedBox(width: 10),
                NxButton(
                    label: t.manage,
                    kind: NxButtonKind.outline,
                    icon: Icons.shield_outlined,
                    height: 32,
                    onPressed: () => widget.on.onManage(g)),
              ],
            ],
          ),
        ),
        if (open) ...[
          const SizedBox(height: 12),
          if (g.emptyText != null && g.devices.isEmpty)
            _empty(context, g.emptyText!, g.emptyAction, g.onEmptyAction)
          else if (devices.isEmpty)
            _empty(context, t.noDevices, null, null)
          else if (_grid)
            _cards(context, devices)
          else
            _table(context, devices),
        ],
      ],
    );
  }

  Widget _empty(BuildContext context, String text, String? action,
      VoidCallback? onAction) {
    final c = NxColors.of(context);
    return Container(
      height: 96,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(text, style: nxText(context, size: 13.5, color: c.muted)),
        if (action != null && onAction != null) ...[
          const SizedBox(width: 12),
          NxButton(
              label: action,
              kind: NxButtonKind.outline,
              height: 32,
              onPressed: onAction),
        ],
      ]),
    );
  }

  Widget _cards(BuildContext context, List<NxDevice> devices) {
    return LayoutBuilder(builder: (context, box) {
      // About 220–260 wide: 5 columns on a full-size window (v4), 3 on
      // the smallest, so one card never takes half the page.
      const gap = 16.0;
      const minW = 220.0;
      final cols = ((box.maxWidth + gap) / (minW + gap)).floor().clamp(2, 6);
      final w = ((box.maxWidth - gap * (cols - 1)) / cols).clamp(0.0, 260.0);
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final d in devices)
            SizedBox(
                width: w,
                child:
                    NxDeviceCard(device: d, text: widget.text, on: widget.on)),
        ],
      );
    });
  }

  Widget _table(BuildContext context, List<NxDevice> devices) {
    final c = NxColors.of(context);
    final t = widget.text;
    Widget head(String s, {TextAlign align = TextAlign.left}) => Text(s,
        textAlign: align,
        style:
            nxText(context, size: 13, weight: FontWeight.w500, color: c.muted));
    return NxCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          SizedBox(
            height: 40,
            child: Row(children: [
              const SizedBox(width: 16),
              Expanded(flex: 34, child: head(t.colDevice)),
              Expanded(flex: 16, child: head(t.colStatus)),
              Expanded(flex: 16, child: head(t.colId)),
              Expanded(flex: 22, child: head(t.colLastOnline)),
              const Expanded(flex: 12, child: SizedBox()),
              const SizedBox(width: 16),
            ]),
          ),
          for (final d in devices) ...[
            Divider(height: 1, color: c.border),
            _TableRow(device: d, text: t, on: widget.on),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- dock

  Widget _dock(BuildContext context) {
    final c = NxColors.of(context);
    final t = widget.text;
    final items = [
      (
        Icons.desktop_windows_outlined,
        t.dockDevices,
        nxShortcutLabel('1'),
        widget.page == null,
        () {
          if (widget.page != null) {
            widget.onDevices?.call();
          } else if (_scroll.hasClients) {
            _scroll.animateTo(0,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut);
          }
        }
      ),
      (
        Icons.support_outlined,
        t.dockAssist,
        nxShortcutLabel('2'),
        false,
        widget.on.onAssist
      ),
      if (widget.on.onHelp != null)
        (Icons.pan_tool_outlined, t.dockHelp, null, false, widget.on.onHelp!),
      if (widget.data.isAdmin)
        (
          Icons.verified_user_outlined,
          t.dockAdmin,
          nxShortcutLabel('3'),
          widget.activePage == 'admin',
          widget.on.onAdmin
        ),
      (
        Icons.tune,
        t.dockSettings,
        nxShortcutLabel(','),
        widget.activePage == 'settings',
        widget.on.onSettings
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
        boxShadow: const [
          BoxShadow(
              color: Color(0x3809090B),
              blurRadius: 32,
              spreadRadius: -8,
              offset: Offset(0, 12)),
          BoxShadow(
              color: Color(0x0F09090B), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final it in items) ...[
            _DockItem(
                icon: it.$1,
                label: it.$2,
                shortcut: it.$3,
                active: it.$4,
                onTap: it.$5),
            const SizedBox(width: 6),
          ],
          Container(
              width: 1,
              height: 30,
              color: c.border,
              margin: const EdgeInsets.fromLTRB(4, 0, 10, 8)),
          _DockItem(
              key: _addKey,
              icon: Icons.add_rounded,
              // The plus glyph is drawn smaller than the other icons.
              iconSize: 27,
              label: t.dockAdd,
              onTap: () {
                final box =
                    _addKey.currentContext?.findRenderObject() as RenderBox?;
                widget.on.onAdd(box == null
                    ? Offset.zero
                    : box.localToGlobal(Offset(box.size.width / 2, 0)));
              }),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ pieces

/// Coloured status dot; online and busy/abnormal ones softly "breathe".
class NxStatusDot extends StatefulWidget {
  final NxStatus status;
  const NxStatusDot(this.status, {super.key});

  @override
  State<NxStatusDot> createState() => _NxStatusDotState();
}

class _NxStatusDotState extends State<NxStatusDot>
    with SingleTickerProviderStateMixin {
  AnimationController? _ac;

  bool get _animated => widget.status != NxStatus.offline;

  Duration get _period => widget.status == NxStatus.online
      ? const Duration(milliseconds: 2400)
      : const Duration(milliseconds: 1400);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(NxStatusDot old) {
    super.didUpdateWidget(old);
    if (old.status != widget.status) _sync();
  }

  void _sync() {
    if (_animated) {
      _ac ??= AnimationController(vsync: this);
      _ac!
        ..duration = _period
        ..repeat();
    } else {
      _ac?.stop();
    }
  }

  @override
  void dispose() {
    _ac?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final color = switch (widget.status) {
      NxStatus.online => NxColors.ok,
      NxStatus.busy || NxStatus.abnormal => NxColors.warn,
      NxStatus.offline => c.off,
    };
    final dot = Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle));
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (!_animated || reduce || _ac == null) return dot;
    return SizedBox(
      width: 7,
      height: 7,
      child: Stack(clipBehavior: Clip.none, children: [
        AnimatedBuilder(
          animation: _ac!,
          builder: (context, _) {
            // 0-70 %: grow to 2.8x and fade out, then rest.
            final p = (_ac!.value / 0.7).clamp(0.0, 1.0);
            final eased = Curves.easeOut.transform(p);
            return Transform.scale(
              scale: 1 + 1.8 * eased,
              child: Opacity(
                opacity: 0.7 * (1 - eased),
                child: Container(
                    width: 7,
                    height: 7,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle)),
              ),
            );
          },
        ),
        dot,
      ]),
    );
  }
}

class NxDeviceCard extends StatefulWidget {
  final NxDevice device;
  final NxHomeText text;
  final NxHomeCallbacks on;
  const NxDeviceCard(
      {super.key, required this.device, required this.text, required this.on});

  @override
  State<NxDeviceCard> createState() => _NxDeviceCardState();
}

class _NxDeviceCardState extends State<NxDeviceCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final d = widget.device;
    final t = widget.text;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onDoubleTap: d.canConnect ? () => widget.on.onConnect(d) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              _hover
                  ? BoxShadow(
                      color: Color(c.dark ? 0x24FFFFFF : 0x2209090B),
                      blurRadius: 20,
                      spreadRadius: 1)
                  : BoxShadow(
                      color: Color(c.dark ? 0x00FFFFFF : 0x0D09090B),
                      blurRadius: 2,
                      offset: const Offset(0, 1)),
            ],
          ),
          // The border sits above the picture so the clipped thumbnail
          // can't hide its top edge.
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: _hover
                    ? (c.dark
                        ? const Color(0xFF52525B)
                        : const Color(0xFFD4D4D8))
                    : c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 10,
                child: Container(
                  decoration: BoxDecoration(
                      color: c.soft,
                      border: Border(bottom: BorderSide(color: c.border))),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _picture(context),
                      if (d.status == NxStatus.offline)
                        Container(color: c.scrim),
                      Positioned(
                        left: 8,
                        top: 8,
                        child: NxStatusBadge(
                            status: d.status,
                            label: t.badge(d.status, d.isSelf)),
                      ),
                      if (d.canConnect)
                        AnimatedOpacity(
                          opacity: _hover ? 1 : 0,
                          duration: const Duration(milliseconds: 150),
                          child: IgnorePointer(
                            ignoring: !_hover,
                            child: Container(
                              color: const Color(0x6B09090B),
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _OverlayButton(
                                      label: t.connect,
                                      onTap: () => widget.on.onConnect(d)),
                                  const SizedBox(width: 8),
                                  _OverlayButton(
                                      icon: Icons.folder_outlined,
                                      tooltip: t.fileTransfer,
                                      onTap: () => widget.on.onFileTransfer(d)),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: nxText(context,
                                  size: 14, weight: FontWeight.w600)),
                          const SizedBox(height: 3),
                          Text(
                              [d.os, d.meta]
                                  .where((s) => s.isNotEmpty)
                                  .join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  nxText(context, size: 12.5, color: c.muted)),
                        ],
                      ),
                    ),
                    Builder(builder: (context) {
                      return _IconButton(
                        icon: Icons.more_horiz,
                        tooltip: t.more,
                        size: 30,
                        onTapDown: (pos) => widget.on.onMore(d, pos),
                      );
                    }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _picture(BuildContext context) {
    final c = NxColors.of(context);
    final d = widget.device;
    if (d.headless) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.terminal_rounded, size: 28, color: c.muted),
          const SizedBox(height: 8),
          Text(widget.text.headless,
              style: nxText(context, size: 12, color: c.muted)),
        ],
      );
    }
    if (d.thumbnail != null) {
      Widget img = Image(image: d.thumbnail!, fit: BoxFit.cover);
      if (d.status == NxStatus.offline) {
        img = ColorFiltered(
            colorFilter: const ColorFilter.matrix(<double>[
              0.2126, 0.7152, 0.0722, 0, 0, //
              0.2126, 0.7152, 0.0722, 0, 0, //
              0.2126, 0.7152, 0.0722, 0, 0, //
              0, 0, 0, 0.55, 0,
            ]),
            child: img);
      }
      return img;
    }
    return Center(
        child: Icon(nxPlatformIcon(d.platform),
            size: 34, color: c.muted.withOpacity(d.isUp ? 0.55 : 0.35)));
  }
}

IconData nxPlatformIcon(NxPlatform p) => switch (p) {
      NxPlatform.windows => Icons.window_sharp,
      NxPlatform.macos => Icons.laptop_mac,
      NxPlatform.linux => Icons.terminal,
      NxPlatform.android => Icons.phone_android,
      NxPlatform.unknown => Icons.computer,
    };

/// Small box in the picture's corner: dot + "在线" etc.
class NxStatusBadge extends StatelessWidget {
  final NxStatus status;
  final String label;
  const NxStatusBadge({super.key, required this.status, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.border),
        boxShadow: const [
          BoxShadow(
              color: Color(0x1F09090B), blurRadius: 2, offset: Offset(0, 1))
        ],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        NxStatusDot(status),
        const SizedBox(width: 6),
        Text(label, style: nxText(context, size: 12, weight: FontWeight.w500)),
      ]),
    );
  }
}

class _TableRow extends StatefulWidget {
  final NxDevice device;
  final NxHomeText text;
  final NxHomeCallbacks on;
  const _TableRow({required this.device, required this.text, required this.on});

  @override
  State<_TableRow> createState() => _TableRowState();
}

class _TableRowState extends State<_TableRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final d = widget.device;
    final tone = switch (d.status) {
      NxStatus.online => c.okText,
      NxStatus.busy || NxStatus.abnormal => c.warnText,
      NxStatus.offline => c.muted,
    };
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        height: 52,
        color: _hover ? c.soft : Colors.transparent,
        child: Row(children: [
          const SizedBox(width: 16),
          Expanded(
            flex: 34,
            child: Row(children: [
              Flexible(
                child: Text(d.name,
                    overflow: TextOverflow.ellipsis,
                    style: nxText(context, weight: FontWeight.w500)),
              ),
              const SizedBox(width: 10),
              Text(d.os, style: nxText(context, size: 12.5, color: c.muted)),
            ]),
          ),
          Expanded(
            flex: 16,
            child: Row(children: [
              NxStatusDot(d.status),
              const SizedBox(width: 6),
              Text(widget.text.badge(d.status, d.isSelf),
                  style: nxText(context,
                      size: 13, weight: FontWeight.w500, color: tone)),
            ]),
          ),
          Expanded(
              flex: 16,
              child: Text(d.id,
                  style:
                      nxText(context, size: 12.5, mono: true, color: c.muted))),
          Expanded(
              flex: 22,
              child: Text(d.meta,
                  style: nxText(context, size: 13, color: c.muted))),
          Expanded(
            flex: 12,
            child: Align(
              alignment: Alignment.centerRight,
              child: d.canConnect
                  ? NxButton(
                      label: widget.text.connect,
                      kind: NxButtonKind.outline,
                      height: 30,
                      onPressed: () => widget.on.onConnect(d))
                  : const SizedBox(),
            ),
          ),
          const SizedBox(width: 16),
        ]),
      ),
    );
  }
}

class _DockItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final String? shortcut;
  final bool active;
  final double iconSize;
  final VoidCallback onTap;
  const _DockItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.shortcut,
    this.active = false,
    this.iconSize = 21,
  });

  @override
  State<_DockItem> createState() => _DockItemState();
}

class _DockItemState extends State<_DockItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450));
  bool _hover = false;

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  // 0 -> -4 px -> +1 px -> 0, like the design's `dk-hop` keyframes.
  double _dy(double t) {
    if (t < 0.4) return -4 * Curves.easeOut.transform(t / 0.4);
    if (t < 0.7) return -4 + 5 * Curves.easeInOut.transform((t - 0.4) / 0.3);
    return 1 - Curves.easeOut.transform((t - 0.7) / 0.3);
  }

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hover = true);
        if (!reduce) _hop.forward(from: 0);
      },
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          label: widget.label,
          selected: widget.active,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: widget.active || _hover ? c.soft : Colors.transparent,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: AnimatedBuilder(
                  animation: _hop,
                  builder: (context, child) => Transform.translate(
                      offset: Offset(0, _hop.isAnimating ? _dy(_hop.value) : 0),
                      child: child),
                  child: Icon(widget.icon, size: widget.iconSize, color: c.fg),
                ),
              ),
              if (widget.active)
                Positioned(
                  bottom: -5,
                  child: Container(
                      width: 4,
                      height: 4,
                      decoration:
                          BoxDecoration(color: c.fg, shape: BoxShape.circle)),
                ),
              Positioned(
                bottom: 58,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _hover ? 1 : 0,
                    duration: const Duration(milliseconds: 120),
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(7)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(widget.label,
                            style: nxText(context,
                                size: 12.5,
                                weight: FontWeight.w500,
                                color: c.primaryFg)),
                        if (widget.shortcut != null) ...[
                          const SizedBox(width: 8),
                          Text(widget.shortcut!,
                              style: nxText(context,
                                  size: 11,
                                  mono: true,
                                  color: c.primaryFg.withOpacity(0.6))),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OutlineBox extends StatelessWidget {
  final Widget child;
  final double? height;
  final EdgeInsetsGeometry padding;
  const _OutlineBox(
      {required this.child,
      this.height,
      this.padding = const EdgeInsets.symmetric(horizontal: 10)});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Container(
      height: height,
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}

class _Segment extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;
  final Widget child;
  const _Segment(
      {required this.active, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: active ? c.bg : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            boxShadow: active
                ? const [
                    BoxShadow(
                        color: Color(0x1F09090B),
                        blurRadius: 3,
                        offset: Offset(0, 1))
                  ]
                : null,
          ),
          child: Center(widthFactor: 1, child: child),
        ),
      ),
    );
  }
}

class _ViewToggle extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;
  const _ViewToggle(
      {required this.icon,
      required this.tooltip,
      required this.active,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 36,
            height: 34,
            color: active ? c.soft : c.bg,
            child: Icon(icon, size: 16, color: c.fg),
          ),
        ),
      ),
    );
  }
}

class _IconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final void Function(Offset globalPosition)? onTapDown;
  final double size;
  final double iconSize;
  const _IconButton({
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.onTapDown,
    this.size = 36,
    this.iconSize = 16,
  });

  @override
  State<_IconButton> createState() => _IconButtonState();
}

class _IconButtonState extends State<_IconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onTapDown: widget.onTapDown == null
              ? null
              : (d) => widget.onTapDown!(d.globalPosition),
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
                color: _hover ? c.soft : Colors.transparent,
                borderRadius: BorderRadius.circular(8)),
            child: Icon(widget.icon,
                size: widget.iconSize, color: _hover ? c.fg : c.muted),
          ),
        ),
      ),
    );
  }
}

class _OverlayButton extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final VoidCallback onTap;
  const _OverlayButton(
      {this.label, this.icon, this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final child = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 34,
          width: label == null ? 34 : null,
          padding: label == null
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: label == null
                ? const Color(0xE0FAFAFA)
                : const Color(0xFFFAFAFA),
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: label != null
              ? Text(label!,
                  style: nxText(context,
                      size: 13,
                      weight: FontWeight.w500,
                      color: const Color(0xFF18181B)))
              : Icon(icon, size: 15, color: const Color(0xFF18181B)),
        ),
      ),
    );
    return tooltip == null ? child : Tooltip(message: tooltip!, child: child);
  }
}
