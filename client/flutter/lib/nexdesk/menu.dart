// nexdesk popup menu: shadcn-style dropdown (1 px border, soft shadow, rounded
// rows with a quiet hover) that pops out of the spot it was opened from.

import 'package:flutter/material.dart';

import 'theme.dart';

class NxMenuItem<T> {
  final T? value;
  final IconData? icon;
  final String title;
  final String? note;
  final bool danger;

  /// A label row (e.g. the signed-in name): not clickable, with a line under it.
  final bool label;

  const NxMenuItem(this.value, this.title,
      {this.icon, this.note, this.danger = false})
      : label = false;

  const NxMenuItem.label(this.title)
      : value = null,
        icon = null,
        note = null,
        danger = false,
        label = true;
}

/// Shows the menu next to [anchor] (global position). With [above] it opens
/// upwards, as from the dock. Returns the chosen value, or null.
Future<T?> nxShowMenu<T>(
  BuildContext context, {
  required Offset anchor,
  required List<NxMenuItem<T>> items,
  bool above = false,
  double? width,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'menu',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (ctx, _, __) => CustomSingleChildLayout(
      delegate: _NxMenuLayout(anchor, above),
      child: _NxMenu<T>(items: items, width: width),
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final pop = CurvedAnimation(
          parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween(begin: 0.92, end: 1.0).animate(pop),
          alignment: above ? Alignment.bottomCenter : Alignment.topCenter,
          child: child,
        ),
      );
    },
  );
}

class _NxMenuLayout extends SingleChildLayoutDelegate {
  final Offset anchor;
  final bool above;
  static const gap = 8.0;
  static const margin = 8.0;

  _NxMenuLayout(this.anchor, this.above);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(Size(constraints.maxWidth - margin * 2,
          constraints.maxHeight - margin * 2));

  @override
  Offset getPositionForChild(Size size, Size child) {
    var x = anchor.dx - child.width / 2;
    final below = anchor.dy + gap;
    final over = anchor.dy - gap - child.height;
    var y = above ? over : below;
    if (above && y < margin) y = below;
    if (!above && y + child.height > size.height - margin) y = over;
    x = x.clamp(margin, size.width - child.width - margin);
    y = y.clamp(margin, size.height - child.height - margin);
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_NxMenuLayout old) =>
      old.anchor != anchor || old.above != above;
}

class _NxMenu<T> extends StatelessWidget {
  final List<NxMenuItem<T>> items;
  final double? width;
  const _NxMenu({super.key, required this.items, this.width});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final rows = <Widget>[];
    for (final it in items) {
      if (it.label) {
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          child: Text(it.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: nxText(context,
                  size: 12.5, weight: FontWeight.w600, color: c.muted)),
        ));
        rows.add(Container(
            height: 1,
            margin: const EdgeInsets.symmetric(vertical: 4),
            color: c.border));
      } else {
        rows.add(_NxMenuRow<T>(item: it));
      }
    }
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: width,
        constraints: const BoxConstraints(minWidth: 180, maxWidth: 320),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: c.dark ? const Color(0xFF18181B) : c.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
                color:
                    c.dark ? const Color(0x66000000) : const Color(0x1A09090B),
                blurRadius: 24,
                offset: const Offset(0, 8)),
            BoxShadow(
                color:
                    c.dark ? const Color(0x33000000) : const Color(0x0D09090B),
                blurRadius: 4,
                offset: const Offset(0, 1)),
          ],
        ),
        child: width == null ? IntrinsicWidth(child: body) : body,
      ),
    );
  }
}

class _NxMenuRow<T> extends StatefulWidget {
  final NxMenuItem<T> item;
  const _NxMenuRow({super.key, required this.item});

  @override
  State<_NxMenuRow<T>> createState() => _NxMenuRowState<T>();
}

class _NxMenuRowState<T> extends State<_NxMenuRow<T>> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final it = widget.item;
    final fg = it.danger ? c.danger : c.fg;
    final rich = it.note != null;
    Widget? icon;
    if (it.icon != null) {
      icon = rich
          ? Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: c.dark ? c.bg : c.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.border),
              ),
              child: Icon(it.icon, size: 16, color: fg),
            )
          : Icon(it.icon, size: 16, color: it.danger ? fg : c.muted);
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop(it.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: rich ? 8 : 7),
          decoration: BoxDecoration(
            color: _hover
                ? (c.dark ? const Color(0xFF27272A) : c.soft)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              if (icon != null) ...[icon, SizedBox(width: rich ? 12 : 10)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(it.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: nxText(context,
                            size: 14,
                            weight: rich ? FontWeight.w500 : FontWeight.w400,
                            color: fg)),
                    if (rich) ...[
                      const SizedBox(height: 2),
                      Text(it.note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: nxText(context, size: 12, color: c.muted)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
