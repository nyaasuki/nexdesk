// Building blocks of the settings page: a titled group of bordered rows with
// a control on the right.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../menu.dart';
import '../theme.dart';

class NxGroup extends StatelessWidget {
  final String title;
  final List<Widget> rows;
  const NxGroup(this.title, this.rows, {super.key});

  @override
  Widget build(BuildContext context) {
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
            clipBehavior: Clip.antiAlias,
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
}

class NxRow extends StatelessWidget {
  final String title;
  final String? note;
  final Widget? trailing;
  final bool enabled;

  /// Belongs to the row above it.
  final bool sub;

  const NxRow(this.title,
      {super.key,
      this.note,
      this.trailing,
      this.enabled = true,
      this.sub = false});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: sub ? 48 : 56),
      child: Padding(
        padding: EdgeInsets.fromLTRB(sub ? 34 : 18, 10, 18, 10),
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
                    Text(note!,
                        style: nxText(context, size: 13, color: c.muted)),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 16),
              trailing!,
            ],
          ],
        ),
      ),
    );
    if (enabled) return row;
    return IgnorePointer(child: Opacity(opacity: 0.45, child: row));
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

/// A button that shows the current choice and opens a menu of the others.
class NxPick<T> extends StatelessWidget {
  final String label;
  final List<(T, String)> items;
  final ValueChanged<T> onPick;
  const NxPick(
      {super.key,
      required this.label,
      required this.items,
      required this.onPick});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null) return;
        final at =
            box.localToGlobal(Offset(box.size.width / 2, box.size.height));
        final v = await nxShowMenu<T>(context,
            anchor: at, items: [for (final i in items) NxMenuItem(i.$1, i.$2)]);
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
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: nxText(context, size: 13.5, weight: FontWeight.w500)),
          ),
          const SizedBox(width: 6),
          Icon(Icons.expand_more_rounded, size: 16, color: c.muted),
        ]),
      ),
    );
  }
}

class NxIconButton extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  const NxIconButton(this.icon, this.tip, this.onTap, {super.key});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 16, color: NxColors.of(context).muted)),
      ),
    );
  }
}

/// A slider with its value on the right. [onChanged] gets the value once the
/// drag ends, so an option isn't written on every pixel.
class NxSlider extends StatefulWidget {
  final double value, min, max;
  final int? divisions;
  final String unit;
  final ValueChanged<double> onChanged;
  const NxSlider(
      {super.key,
      required this.value,
      required this.min,
      required this.max,
      this.divisions,
      this.unit = '',
      required this.onChanged});

  @override
  State<NxSlider> createState() => _NxSliderState();
}

class _NxSliderState extends State<NxSlider> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final v = (_dragging ?? widget.value).clamp(widget.min, widget.max);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 200,
        child: Slider(
          value: v,
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          onChanged: (v) => setState(() => _dragging = v),
          onChangeEnd: (v) {
            widget.onChanged(v);
            setState(() => _dragging = null);
          },
        ),
      ),
      SizedBox(
        width: 52,
        child: Text('${v.round()}${widget.unit}',
            textAlign: TextAlign.right,
            style: nxText(context,
                size: 13, color: NxColors.of(context).muted, mono: true)),
      ),
    ]);
  }
}

/// A small number box. Saves on Enter and when focus leaves it.
class NxNumberBox extends StatefulWidget {
  final String value;
  final String hint;
  final String unit;
  final RegExp allow;
  final Future<void> Function(String) onSaved;
  const NxNumberBox(
      {super.key,
      required this.value,
      required this.hint,
      this.unit = '',
      required this.allow,
      required this.onSaved});

  @override
  State<NxNumberBox> createState() => _NxNumberBoxState();
}

class _NxNumberBoxState extends State<NxNumberBox> {
  late final _ctl = TextEditingController(text: widget.value);
  late final _focus = FocusNode()..addListener(_onFocus);
  late String _saved = widget.value;

  void _onFocus() {
    if (!_focus.hasFocus) _save();
  }

  void _save() {
    final v = _ctl.text.trim();
    if (v == _saved) return;
    _saved = v;
    widget.onSaved(v);
  }

  @override
  void dispose() {
    _save();
    _focus.dispose();
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 88,
        child: TextField(
          controller: _ctl,
          focusNode: _focus,
          textAlign: TextAlign.center,
          style: nxText(context, size: 13.5, mono: true),
          inputFormatters: [FilteringTextInputFormatter.allow(widget.allow)],
          decoration: InputDecoration(
              hintText: widget.hint,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 9)),
          onSubmitted: (_) => _save(),
        ),
      ),
      if (widget.unit.isNotEmpty) ...[
        const SizedBox(width: 8),
        Text(widget.unit,
            style:
                nxText(context, size: 13, color: NxColors.of(context).muted)),
      ],
    ]);
  }
}
