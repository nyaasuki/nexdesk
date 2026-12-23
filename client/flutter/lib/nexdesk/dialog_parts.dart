// Small pieces shared by upstream's dialogs.

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'theme.dart';

/// Upstream puts an icon in front of most dialog titles; ours are plain text.
Widget? nxPlainTitle(Widget? title) {
  if (title is! Row) return title;
  final children = title.children
      .where((w) => w is! Icon && w is! SvgPicture && w is! SizedBox)
      .toList();
  if (children.length != 1 || children.length == title.children.length) {
    return title;
  }
  Widget text = children.first;
  while (true) {
    if (text is Flexible) {
      text = text.child;
    } else if (text is Padding && text.child != null) {
      text = text.child!;
    } else {
      return text;
    }
  }
}

/// The rules a new password or ID must meet, ticked off as they are met.
class NxRules extends StatelessWidget {
  final List<(String, bool)> rules;
  const NxRules(this.rules, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        for (final (name, met) in rules)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(met ? Icons.check : Icons.circle_outlined,
                size: met ? 14 : 8, color: met ? c.okText : c.off),
            const SizedBox(width: 6),
            Text(name,
                style:
                    nxText(context, size: 12.5, color: met ? c.fg : c.muted)),
          ]),
      ],
    );
  }
}
