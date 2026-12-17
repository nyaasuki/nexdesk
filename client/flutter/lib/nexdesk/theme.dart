// nexdesk look: shadcn-style zinc greys, 1 px borders, no gradients, Geist.
// Values come from the approved v4 home page design. Built on plain Flutter
// widgets (no UI kit dependency) so it works with every Flutter version the
// CI builds with.

import 'package:flutter/material.dart';

const String kNxFont = 'Geist';
const String kNxMonoFont = 'GeistMono';

/// Chinese and Japanese glyphs come from the system font.
const List<String> kNxFontFallback = [
  'PingFang SC',
  'Microsoft YaHei UI',
  'Microsoft YaHei',
  'Noto Sans CJK SC',
  'Noto Sans SC',
];

class NxColors {
  final Color bg;
  final Color side;
  final Color fg;
  final Color muted;
  final Color soft;
  final Color border;
  final Color card;
  final Color primary;
  final Color primaryFg;
  final Color okText;
  final Color warnText;
  final Color off;
  final Color danger;
  final Color scrim;
  final bool dark;

  static const ok = Color(0xFF10B981);
  static const warn = Color(0xFFF59E0B);

  const NxColors._({
    required this.bg,
    required this.side,
    required this.fg,
    required this.muted,
    required this.soft,
    required this.border,
    required this.card,
    required this.primary,
    required this.primaryFg,
    required this.okText,
    required this.warnText,
    required this.off,
    required this.danger,
    required this.scrim,
    required this.dark,
  });

  static const light = NxColors._(
    bg: Color(0xFFFFFFFF),
    side: Color(0xFFFAFAFA),
    fg: Color(0xFF09090B),
    muted: Color(0xFF71717A),
    soft: Color(0xFFF4F4F5),
    border: Color(0xFFE4E4E7),
    card: Color(0xFFFFFFFF),
    primary: Color(0xFF18181B),
    primaryFg: Color(0xFFFAFAFA),
    okText: Color(0xFF047857),
    warnText: Color(0xFFB45309),
    off: Color(0xFFA1A1AA),
    danger: Color(0xFFDC2626),
    scrim: Color(0x59FFFFFF),
    dark: false,
  );

  static const darkTheme = NxColors._(
    bg: Color(0xFF09090B),
    side: Color(0xFF0D0D10),
    fg: Color(0xFFFAFAFA),
    muted: Color(0xFFA1A1AA),
    soft: Color(0xFF1C1C20),
    border: Color(0xFF27272A),
    card: Color(0xFF0D0D10),
    primary: Color(0xFFFAFAFA),
    primaryFg: Color(0xFF18181B),
    okText: Color(0xFF34D399),
    warnText: Color(0xFFFBBF24),
    off: Color(0xFF52525B),
    danger: Color(0xFFF87171),
    scrim: Color(0x6609090B),
    dark: true,
  );

  static NxColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkTheme : light;
}

TextStyle nxText(
  BuildContext context, {
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
  bool mono = false,
}) {
  return TextStyle(
    fontFamily: mono ? kNxMonoFont : kNxFont,
    fontFamilyFallback: kNxFontFallback,
    fontSize: size,
    fontWeight: weight,
    color: color ?? NxColors.of(context).fg,
    height: height,
    letterSpacing: letterSpacing,
  );
}

/// The bold lowercase "nexdesk" wordmark (no logo, per the design).
class NxWordmark extends StatelessWidget {
  final double size;
  const NxWordmark({super.key, this.size = 22});

  @override
  Widget build(BuildContext context) {
    return Text('nexdesk',
        style: nxText(context,
            size: size,
            weight: FontWeight.w800,
            height: 1,
            letterSpacing: -0.045 * size));
  }
}

enum NxButtonKind { primary, outline, ghost }

/// shadcn-style button: primary (filled), outline, ghost.
class NxButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final NxButtonKind kind;
  final IconData? icon;
  final bool loading;
  final bool expand;
  final double height;

  const NxButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = NxButtonKind.primary,
    this.icon,
    this.loading = false,
    this.expand = false,
    this.height = 36,
  });

  @override
  State<NxButton> createState() => _NxButtonState();
}

class _NxButtonState extends State<NxButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final enabled = widget.onPressed != null && !widget.loading;
    late Color bg, fg;
    Color? border;
    switch (widget.kind) {
      case NxButtonKind.primary:
        bg = c.primary.withOpacity(_hover && enabled ? 0.88 : 1);
        fg = c.primaryFg;
        break;
      case NxButtonKind.outline:
        bg = _hover && enabled ? c.soft : c.bg;
        fg = c.fg;
        border = c.border;
        break;
      case NxButtonKind.ghost:
        bg = _hover && enabled ? c.soft : Colors.transparent;
        fg = _hover && enabled ? c.fg : c.muted;
        break;
    }
    final child = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
          )
        else if (widget.icon != null)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Icon(widget.icon, size: 16, color: fg),
          ),
        Text(widget.label,
            style: nxText(context,
                size: 13.5, weight: FontWeight.w500, color: fg)),
      ],
    );
    return Opacity(
      opacity: enabled || widget.loading ? 1 : 0.5,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: enabled ? widget.onPressed : null,
          child: Semantics(
            button: true,
            enabled: enabled,
            label: widget.label,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: widget.height,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(8),
                border: border != null ? Border.all(color: border) : null,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Labelled text field with a thin border.
class NxField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final bool autofocus;
  final String? error;
  final String? helper;
  final ValueChanged<String>? onSubmitted;
  final bool mono;

  const NxField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.obscure = false,
    this.autofocus = false,
    this.error,
    this.helper,
    this.onSubmitted,
    this.mono = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    OutlineInputBorder b(Color color, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: color, width: w));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: nxText(context, size: 13, weight: FontWeight.w500)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: obscure,
          autofocus: autofocus,
          onSubmitted: onSubmitted,
          style: nxText(context, size: 14, mono: mono),
          cursorColor: c.fg,
          decoration: InputDecoration(
            isDense: true,
            hintText: hint,
            hintStyle: nxText(context, size: 14, color: c.muted),
            filled: true,
            fillColor: c.bg,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            enabledBorder: b(error != null ? c.danger : c.border),
            focusedBorder: b(error != null ? c.danger : c.muted, 1.5),
            border: b(c.border),
          ),
        ),
        if (error != null || helper != null) ...[
          const SizedBox(height: 6),
          Text(error ?? helper!,
              style: nxText(context,
                  size: 12.5, color: error != null ? c.danger : c.muted)),
        ],
      ],
    );
  }
}

/// A bordered, rounded surface.
class NxCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const NxCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
        boxShadow: c.dark
            ? null
            : const [
                BoxShadow(
                    color: Color(0x0D09090B),
                    blurRadius: 2,
                    offset: Offset(0, 1))
              ],
      ),
      child: child,
    );
  }
}

/// An inline notice (warning or error) with an icon.
class NxNotice extends StatelessWidget {
  final String text;
  final bool error;
  const NxNotice(this.text, {super.key, this.error = false});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final color = error ? c.danger : c.warnText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.35)),
        color: color.withOpacity(0.06),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(error ? Icons.error_outline : Icons.warning_amber_rounded,
              size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: nxText(context, size: 13, color: c.fg, height: 1.45))),
        ],
      ),
    );
  }
}

/// A shadcn-style dialog: title, content and right-aligned actions.
class NxDialog extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget> actions;
  const NxDialog(
      {super.key,
      required this.title,
      required this.child,
      required this.actions});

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
              if (actions.isNotEmpty) ...[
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
            ],
          ),
        ),
      ),
    );
  }
}
