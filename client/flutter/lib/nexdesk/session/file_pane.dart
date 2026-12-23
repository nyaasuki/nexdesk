// The parts of one file list in the file transfer window (design: 传文件): a
// bordered card with a one-line header, sortable columns and plain rows. No
// strings or data types of the app, so it renders without the Rust core.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

const double kNxFileHeaderHeight = 32;

class NxFilePane extends StatelessWidget {
  final String title;
  final List<Widget> leading;
  final Widget path;
  final List<Widget> actions;
  final Widget child;
  const NxFilePane({
    super.key,
    required this.title,
    required this.leading,
    required this.path,
    required this.actions,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        Container(
          height: 44,
          padding: const EdgeInsets.only(left: 14, right: 8),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border))),
          child: Row(children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nxText(context, size: 13.5, weight: FontWeight.w600)),
            ),
            const SizedBox(width: 8),
            ...leading,
            const SizedBox(width: 4),
            Expanded(child: path),
            const SizedBox(width: 4),
            ...actions,
          ]),
        ),
        Expanded(child: child),
      ]),
    );
  }
}

class NxPaneButton extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback? onTap;
  final GestureTapDownCallback? onTapDown;
  const NxPaneButton(this.icon, this.tip,
      {super.key, this.onTap, this.onTapDown});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        hoverColor: c.soft,
        onTapDown: onTapDown,
        onTap: onTap ?? (onTapDown == null ? null : () {}),
        child: SizedBox(
            width: 28, height: 28, child: Icon(icon, size: 17, color: c.muted)),
      ),
    );
  }
}

/// The folder path; each part opens that folder.
class NxPathCrumbs extends StatelessWidget {
  final List<String> parts;
  final void Function(int index) onOpen;
  final ScrollController controller;
  const NxPathCrumbs(
      {super.key,
      required this.parts,
      required this.onOpen,
      required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Listener(
      onPointerSignal: (e) {
        if (e is PointerScrollEvent && controller.hasClients) {
          final p = controller.position;
          controller.jumpTo((controller.offset + e.scrollDelta.dy / 2)
              .clamp(p.minScrollExtent, p.maxScrollExtent));
        }
      },
      child: SingleChildScrollView(
        controller: controller,
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0 && !RegExp(r'[/\\]$').hasMatch(parts[i - 1]))
              Text('/', style: nxText(context, size: 12.5, color: c.off)),
            InkWell(
              borderRadius: BorderRadius.circular(4),
              hoverColor: c.soft,
              onTap: () => onOpen(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                child: Text(part,
                    style: nxText(context,
                        size: 12.5,
                        color: i == parts.length - 1 ? c.fg : c.muted)),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Widths of the size and time columns; the name takes the rest.
({double size, double time}) nxFileColumns(
        double pane, double size, double time) =>
    (
      size: size.clamp(40.0, pane * 0.25 + 40),
      time: time.clamp(40.0, pane * 0.35 + 40)
    );

class NxFileHeaderCell extends StatelessWidget {
  final String label;
  final double? width;
  final bool right;

  /// Null when the list is not sorted by this column.
  final bool? ascending;
  final VoidCallback onTap;
  const NxFileHeaderCell({
    super.key,
    required this.label,
    this.width,
    this.right = false,
    required this.ascending,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final cell = InkWell(
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: kNxFileHeaderHeight,
        child: Row(
          mainAxisAlignment:
              right ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nxText(context,
                      size: 12, weight: FontWeight.w500, color: c.muted)),
            ),
            if (ascending != null)
              Icon(ascending! ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                  size: 16, color: c.muted),
          ],
        ),
      ),
    );
    return width == null ? Expanded(child: cell) : cell;
  }
}

enum NxFileKind { folder, file, drive }

class NxFileRow extends StatefulWidget {
  final NxFileKind kind;
  final String name;
  final String size;
  final String time;
  final double sizeWidth;
  final double timeWidth;
  final double height;
  final bool selected;

  /// Outlined while its right-click menu is open.
  final bool marked;
  final VoidCallback onTap;
  final void Function(Offset at) onMenu;
  const NxFileRow({
    super.key,
    required this.kind,
    required this.name,
    required this.size,
    required this.time,
    required this.sizeWidth,
    required this.timeWidth,
    required this.height,
    required this.selected,
    this.marked = false,
    required this.onTap,
    required this.onMenu,
  });

  @override
  State<NxFileRow> createState() => _NxFileRowState();
}

class _NxFileRowState extends State<NxFileRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final small = nxText(context, size: 12.5, color: c.muted);
    Widget cell(String text, double width, {bool right = false}) => SizedBox(
          width: width,
          child: Tooltip(
            message: text,
            waitDuration: const Duration(milliseconds: 500),
            child: Text(text,
                maxLines: 1,
                textAlign: right ? TextAlign.right : null,
                overflow: TextOverflow.ellipsis,
                style: small),
          ),
        );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTapDown: (d) => widget.onMenu(d.globalPosition),
        child: Container(
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          foregroundDecoration: widget.marked
              ? BoxDecoration(border: Border.all(color: c.muted))
              : null,
          color: widget.selected
              ? (c.dark ? const Color(0xFF27272A) : const Color(0xFFF4F4F5))
              : _hover
                  ? c.soft.withOpacity(0.5)
                  : null,
          child: Row(children: [
            Icon(
                switch (widget.kind) {
                  NxFileKind.folder => Icons.folder_outlined,
                  NxFileKind.file => Icons.insert_drive_file_outlined,
                  NxFileKind.drive => Icons.storage_outlined,
                },
                size: 17,
                color: widget.kind == NxFileKind.file ? c.muted : c.fg),
            const SizedBox(width: 9),
            Expanded(
              child: Tooltip(
                message: widget.name,
                waitDuration: const Duration(milliseconds: 500),
                child: Text(widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: nxText(context,
                        size: 13.5,
                        weight: widget.selected
                            ? FontWeight.w500
                            : FontWeight.w400)),
              ),
            ),
            const SizedBox(width: kNxFileColumnGap),
            cell(widget.size, widget.sizeWidth, right: true),
            const SizedBox(width: kNxFileColumnGap),
            cell(widget.time, widget.timeWidth),
          ]),
        ),
      ),
    );
  }
}

const double kNxFileColumnGap = 17;

class NxMenuItem {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool checked;
  final bool danger;

  /// Draws a line above the item.
  final bool divided;
  const NxMenuItem(this.label,
      {this.onTap,
      this.icon,
      this.checked = false,
      this.danger = false,
      this.divided = false});
}

/// Opens a small menu with its corner at [at] (global position).
Future<void> nxShowMenu(
    BuildContext context, Offset at, List<NxMenuItem> items) {
  final c = NxColors.of(context);
  final overlay =
      Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
  final size = overlay?.size ?? MediaQuery.of(context).size;
  final p = overlay?.globalToLocal(at) ?? at;
  return showMenu<void>(
    context: context,
    position: RelativeRect.fromLTRB(
        p.dx, p.dy, size.width - p.dx, size.height - p.dy),
    constraints: const BoxConstraints(minWidth: 168, maxWidth: 320),
    items: [
      for (final item in items) ...[
        if (item.divided) const PopupMenuDivider(height: 9),
        PopupMenuItem<void>(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          enabled: item.onTap != null,
          onTap: item.onTap,
          child: Row(children: [
            if (item.icon != null) ...[
              Icon(item.icon,
                  size: 16, color: item.danger ? c.danger : c.muted),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nxText(context,
                      size: 13.5,
                      color: item.onTap == null
                          ? c.off
                          : item.danger
                              ? c.danger
                              : c.fg)),
            ),
            if (item.checked) Icon(Icons.check, size: 16, color: c.fg),
          ]),
        ),
      ],
    ],
  );
}
