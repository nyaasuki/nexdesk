// Stand-in for upstream's blue accent in session windows: near-black in the
// light theme, dark grey in the dark theme, so the white text and icons that
// upstream draws on it stay readable.

import 'package:flutter/material.dart';

import '../theme.dart';

Color nxAccent(BuildContext context) => NxColors.of(context).dark
    ? const Color(0xFF3F3F46)
    : const Color(0xFF18181B);

Color nxAccent80(BuildContext context) => NxColors.of(context).dark
    ? const Color(0xFF52525B)
    : const Color(0xFF3F3F46);

/// Background of a selected row.
Color nxSelectedRow(BuildContext context) => NxColors.of(context).dark
    ? const Color(0xFF27272A)
    : const Color(0xFFE4E4E7);
