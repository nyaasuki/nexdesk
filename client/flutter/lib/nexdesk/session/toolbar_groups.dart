// How nexdesk regroups the remote toolbar (design: 远程工具栏 · 全部功能).
// The menu entries themselves stay upstream's (common/widgets/toolbar.dart);
// these only decide which toolbar button an entry goes under, so nothing is
// lost: anything not listed here stays where upstream put it.

import 'package:flutter/widgets.dart';

import '../../common.dart' show translate;
import '../../common/widgets/toolbar.dart' show TTextMenu, TToggleMenu;
import '../strings.dart';

String _label(Widget w) => w is Text ? (w.data ?? '') : '';

/// Upstream "Control Actions" entries that go under 更多.
bool nxIsMoreControl(TTextMenu e) {
  final l = _label(e.child);
  if (l.isEmpty) return false;
  return l == translate('View camera') ||
      l.startsWith(translate('Terminal')) ||
      l == translate('TCP tunneling') ||
      l == translate('Switch Sides') ||
      l == translate('Note');
}

/// The "Transfer file" entry, which gets its own toolbar button.
bool nxIsTransferFile(TTextMenu e) =>
    _label(e.child) == translate('Transfer file');

/// Upstream display toggles that go under 操作.
bool nxIsActionToggle(TToggleMenu e) {
  final l = _label(e.child);
  return l.isNotEmpty &&
      [
        'Mute',
        'Enable file copy and paste',
        'Disable clipboard',
        'Lock after session end',
      ].any((k) => translate(k) == l);
}

/// Upstream display toggles that go under 画面 › 更多画面设置.
bool nxIsMoreDisplay(TToggleMenu e) {
  final l = _label(e.child);
  return l == translate('Zoom cursor') || l == translate('True color (4:4:4)');
}

/// Drops dividers at the start and end and doubled ones in the middle,
/// left behind when entries move to another menu.
List<TTextMenu> nxTrimDividers(List<TTextMenu> v) {
  final out = <TTextMenu>[];
  for (final e in v) {
    if (e.divider && (out.isEmpty || out.last.divider)) continue;
    out.add(e);
  }
  while (out.isNotEmpty && out.last.divider) {
    out.removeLast();
  }
  return out;
}

String nxToolbarT(String key) => nxT('toolbar.$key');
