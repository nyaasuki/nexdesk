// nexdesk look for the small window on the controlled computer: no blue
// gradient, the same black-and-white buttons as the app, red for disconnect.

import 'package:flutter/material.dart';

import '../theme.dart';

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
    return (c.danger, c.dark ? c.bg : Colors.white, null);
  }
  return (c.primary, c.primaryFg, null);
}
