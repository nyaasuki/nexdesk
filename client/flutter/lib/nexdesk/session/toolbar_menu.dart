// Rows of the remote toolbar's menus: a check for the current choice on the
// left, switches and hints on the right, nexdesk wording. The entries come
// from upstream (common/widgets/toolbar.dart); only how they look changes.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:provider/provider.dart';

import '../settings/settings_parts.dart' show NxSwitch;
import '../strings.dart';
import '../theme.dart';
import 'session_ui.dart' show nxFormatId;

const double kNxMenuWidth = 272;

/// Upstream label -> nexdesk wording (`toolbar.item.*`).
const _labels = {
  'Insert Ctrl + Alt + Del': 'cad',
  'Insert Lock': 'lock',
  'OS Password': 'osPassword',
  'Send clipboard keystrokes': 'typeClipboard',
  'Refresh': 'refresh',
  'Take screenshot': 'screenshot',
  'Request Elevation': 'elevate',
  'Restart remote device': 'restart',
  'Reset canvas': 'resetCanvas',
  'Block user input': 'blockInput',
  'Unblock user input': 'unblockInput',
  'View Mode': 'viewOnly',
  'Mute': 'mute',
  'Enable file copy and paste': 'copyFiles',
  'Disable clipboard': 'noClipboard',
  'Lock after session end': 'lockAfter',
  'Privacy mode': 'privacy',
  'Switch Sides': 'switchSides',
  'Copy Fingerprint': 'fingerprint',
  'View camera': 'camera',
  'TCP tunneling': 'tunnel',
  'Note': 'note',
  'Text chat': 'textChat',
  'Voice call': 'voiceCall',
  'Stop voice call': 'endCall',
  'Adjust Window': 'fitWindow',
  'Scale original': 'scale.original',
  'Scale adaptive': 'scale.fit',
  'Scale custom': 'scale.custom',
  'ScrollAuto': 'scroll.auto',
  'Scrollbar': 'scroll.bar',
  'ScrollEdge': 'scroll.edge',
  'Good image quality': 'quality.clear',
  'Balanced': 'quality.auto',
  'Optimize reaction time': 'quality.smooth',
  'Custom': 'quality.custom',
  'Show remote cursor': 'cursor',
  'Follow remote cursor': 'follow',
  'Follow remote window focus': 'followWindow',
  'Zoom cursor': 'zoomCursor',
  'Show quality monitor': 'monitor',
  'Show displays as individual windows': 'windows',
  'Use all my displays for the remote session': 'allDisplays',
  'Swap control-command key': 'swapKey',
  'Relative mouse mode': 'relativeMouse',
  'Reverse mouse wheel': 'wheel',
  'swap-left-right-mouse': 'buttons',
  'Show my cursor': 'myCursor',
  'Trackpad speed': 'trackpad',
  'Legacy mode': 'keys.legacy',
  'Map mode': 'keys.map',
  'Plug out all': 'plugOut',
};

String nxMenuText(String text) {
  for (final e in _labels.entries) {
    if (translate(e.key) == text) return nxT('toolbar.item.${e.value}');
  }
  if (text == '${translate('Translate mode')} beta') {
    return nxT('toolbar.item.keys.translate');
  }
  if (text.startsWith(translate('Terminal'))) {
    // "Terminal (beta)", "Terminal (Run as administrator) (beta)"
    return text
        .replaceFirst(translate('Terminal'), nxT('toolbar.item.terminal'))
        .replaceFirst(' (beta)', '');
  }
  return text;
}

String? nxMenuNote(String text) => {
      translate('Good image quality'): nxT('toolbar.note.clear'),
      translate('Balanced'): nxT('toolbar.note.auto'),
      translate('Optimize reaction time'): nxT('toolbar.note.smooth'),
    }[text];

TextStyle _style(BuildContext context, bool enabled) => nxText(context,
    size: 13.5,
    color: enabled ? NxColors.of(context).fg : NxColors.of(context).off);

Widget _relabel(BuildContext context, Widget? child, bool enabled) {
  final w =
      child is Row && child.children.length == 1 ? child.children.first : child;
  if (w is Obx) {
    return Obx(() => _relabel(context, w.builder(), enabled));
  }
  if (w is Text && w.data != null) {
    return Text(nxMenuText(w.data!),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _style(context, enabled));
  }
  return DefaultTextStyle.merge(
      style: _style(context, enabled), child: child ?? const SizedBox());
}

ButtonStyle nxMenuItemStyle(BuildContext context) {
  final c = NxColors.of(context);
  return ButtonStyle(
    minimumSize: const MaterialStatePropertyAll(Size(0, 34)),
    padding:
        const MaterialStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
    shape: MaterialStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
    backgroundColor: MaterialStateProperty.resolveWith((s) =>
        s.contains(MaterialState.hovered) || s.contains(MaterialState.focused)
            ? (c.dark ? const Color(0xFF27272A) : c.soft)
            : Colors.transparent),
    overlayColor: const MaterialStatePropertyAll(Colors.transparent),
    foregroundColor: MaterialStatePropertyAll(c.fg),
    iconColor: MaterialStatePropertyAll(c.muted),
    splashFactory: NoSplash.splashFactory,
  );
}

/// One row. [checked] null: a plain action; otherwise a check column is kept
/// on the left.
class NxToolbarItem extends StatelessWidget {
  final Widget? child;
  final VoidCallback? onPressed;
  final bool? checked;
  final bool? switched;
  final Widget? trailing;
  final bool closeOnActivate;
  const NxToolbarItem(
      {super.key,
      required this.child,
      required this.onPressed,
      this.checked,
      this.switched,
      this.trailing,
      this.closeOnActivate = true});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final enabled = onPressed != null;
    final w = child;
    final note = checked != null && w is Text ? nxMenuNote(w.data ?? '') : null;
    return MenuItemButton(
      style: nxMenuItemStyle(context),
      closeOnActivate: closeOnActivate,
      onPressed: onPressed,
      child: SizedBox(
        width: kNxMenuWidth - 20,
        child: Row(children: [
          if (checked != null)
            SizedBox(
                width: 24,
                child: checked!
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(Icons.check_rounded,
                            size: 16, color: enabled ? c.fg : c.off))
                    : null),
          if (note != null) ...[
            _relabel(context, child, enabled),
            const SizedBox(width: 10),
            Expanded(
                child: Text(note,
                    maxLines: 1,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: nxText(context, size: 12, color: c.muted))),
          ] else
            Expanded(child: _relabel(context, child, enabled)),
          if (switched != null) ...[
            const SizedBox(width: 12),
            Opacity(
                opacity: enabled ? 1 : 0.45,
                child: IgnorePointer(child: NxSwitch(value: switched!))),
          ],
          if (trailing != null) ...[
            const SizedBox(width: 8),
            IconTheme.merge(
                data: IconThemeData(size: 16, color: c.muted),
                child: trailing!),
          ],
        ]),
      ),
    );
  }
}

/// The label of a row that opens a submenu.
Widget nxSubmenuLabel(BuildContext context, Widget? child) => SizedBox(
    width: kNxMenuWidth - 20 - 36, child: _relabel(context, child, true));

/// A small heading inside a menu.
Widget nxMenuCaption(BuildContext context, String key) => Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: SizedBox(
        width: kNxMenuWidth - 20,
        child: Text(nxT('toolbar.$key'),
            style: nxText(context,
                size: 12,
                weight: FontWeight.w500,
                color: NxColors.of(context).muted)),
      ),
    );

Widget nxShortcutHint(BuildContext context, String hint) => Text(hint,
    style: nxText(context,
        size: 12, color: NxColors.of(context).muted, mono: true));

/// What the device button at the start of the toolbar opens.
class NxPeerInfoPanel extends StatelessWidget {
  final String id;
  final FFI ffi;
  const NxPeerInfoPanel({super.key, required this.id, required this.ffi});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return ChangeNotifierProvider.value(
      value: ffi.qualityMonitorModel,
      child: Consumer<QualityMonitorModel>(builder: (context, q, _) {
        final type = ConnectionTypeState.find(id);
        final direct = type.direct.value == ConnectionType.strDirect;
        final secure = type.secure.value == ConnectionType.strSecure;
        String dash(String? s, [String unit = '']) =>
            s == null || s.isEmpty ? '–' : '$s$unit';
        final delay = q.data.delay ?? '';
        final rows = [
          ('id', nxFormatId(id)),
          ('delay', dash(delay, delay.endsWith('ms') ? '' : ' ms')),
          ('fps', dash(q.data.fps)),
          ('speed', dash(q.data.speed)),
          ('bitrate', dash(q.data.targetBitrate, ' kb')),
          ('codec', dash(q.data.codecFormat)),
          if (type.isValid()) ...[
            (
              'route',
              nxT(direct ? 'toolbar.info.direct' : 'toolbar.info.relay')
            ),
            (
              'crypto',
              nxT(secure ? 'toolbar.info.secure' : 'toolbar.info.insecure')
            ),
          ],
        ];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: SizedBox(
            width: 220,
            child: Column(children: [
              for (final r in rows)
                SizedBox(
                  height: 28,
                  child: Row(children: [
                    Text(nxT('toolbar.info.${r.$1}'),
                        style: nxText(context, size: 13, color: c.muted)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(r.$2,
                            textAlign: TextAlign.right,
                            overflow: TextOverflow.ellipsis,
                            style: nxText(context,
                                size: 13,
                                mono: r.$1 != 'route' && r.$1 != 'crypto',
                                color: r.$1 == 'crypto' && !secure
                                    ? c.warnText
                                    : c.fg))),
                  ]),
                ),
            ]),
          ),
        );
      }),
    );
  }
}
