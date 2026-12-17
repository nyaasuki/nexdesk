// nexdesk look for the small window on the controlled computer: no blue
// gradient, the same black-and-white buttons as the app, red for disconnect.

import 'package:flutter/material.dart';

import '../theme.dart';

BoxDecoration nxCmHeaderDecoration(BuildContext context) {
  final c = NxColors.of(context);
  return BoxDecoration(
    color: c.card,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: c.border),
  );
}

Color nxCmFg(BuildContext context) => NxColors.of(context).fg;
Color nxCmMuted(BuildContext context) => NxColors.of(context).muted;

bool _isRed(Color? c) =>
    c != null && c.alpha > 0 && c.red > 0xC0 && c.green < 0x70 && c.blue < 0x70;

/// Maps an upstream button colour to (background, text, border).
(Color, Color, BoxBorder?) nxCmButton(
    BuildContext context, Color? upstream, BoxBorder? border) {
  final c = NxColors.of(context);
  if (upstream == null || upstream.alpha == 0) {
    return (Colors.transparent, c.fg, Border.all(color: c.border));
  }
  if (_isRed(upstream)) {
    return (c.danger, Colors.white, null);
  }
  return (c.primary, c.primaryFg, null);
}

Color nxCmPermissionBg(BuildContext context, bool enabled, bool canModify) {
  final c = NxColors.of(context);
  if (!enabled) return c.soft;
  return canModify ? c.primary : c.primary.withOpacity(0.6);
}

Color nxCmPermissionFg(BuildContext context, bool enabled) {
  final c = NxColors.of(context);
  return enabled ? c.primaryFg : c.off;
}
