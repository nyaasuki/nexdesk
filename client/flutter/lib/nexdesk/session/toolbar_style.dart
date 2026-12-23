// nexdesk look for the remote-control toolbar: plain icons on the page
// colour, a grey hover, a device chip on the left and a red "断开" on the
// right. toolbar_menu.dart draws the menus.

import 'package:flutter/material.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:provider/provider.dart';

import '../strings.dart';
import '../theme.dart';
import 'session_ui.dart';

const Color kNxDangerMarker = Color(0xFFFF5252); // Colors.redAccent

Color nxToolbarIcon(BuildContext context, Color upstream) =>
    upstream.value == kNxDangerMarker.value
        ? NxColors.of(context).danger
        : NxColors.of(context).fg;

/// The outline icon that stands in for one of upstream's toolbar SVGs.
IconData nxToolbarGlyph(String asset) => switch (asset.split('/').last) {
      'fullscreen.svg' => Icons.fullscreen,
      'fullscreen_exit.svg' => Icons.fullscreen_exit,
      'pinned.svg' => Icons.push_pin,
      'unpinned.svg' => Icons.push_pin_outlined,
      'actions.svg' || 'actions_mobile.svg' => Icons.bolt_outlined,
      'display.svg' => Icons.tune,
      'keyboard_mouse.svg' => Icons.keyboard_outlined,
      'chat.svg' ||
      'message_24dp_5F6368.svg' =>
        Icons.chat_bubble_outline_rounded,
      'voice_call.svg' => Icons.call_outlined,
      'call_wait.svg' => Icons.phone_in_talk_outlined,
      'rec.svg' => Icons.radio_button_checked,
      'file_transfer.svg' => Icons.folder_outlined,
      _ => Icons.more_horiz,
    };

Color nxToolbarButtonBg(BuildContext context, bool hover, Color upstream) {
  final c = NxColors.of(context);
  if (!hover) return Colors.transparent;
  if (upstream.value == kNxDangerMarker.value) {
    return c.danger.withOpacity(c.dark ? 0.16 : 0.08);
  }
  return c.dark ? const Color(0xFF27272A) : c.soft;
}

Color nxToolbarBackground(BuildContext context) => NxColors.of(context).bg;
Color nxToolbarBorder(BuildContext context) => NxColors.of(context).border;
const double kNxToolbarRadius = 12;

MenuStyle nxToolbarMenuStyle(BuildContext context) {
  final c = NxColors.of(context);
  return MenuStyle(
    backgroundColor:
        MaterialStatePropertyAll(c.dark ? const Color(0xFF18181B) : c.card),
    surfaceTintColor: const MaterialStatePropertyAll(Colors.transparent),
    side: MaterialStatePropertyAll(BorderSide(color: c.border)),
    shape: MaterialStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    padding: const MaterialStatePropertyAll(EdgeInsets.all(4)),
    elevation: const MaterialStatePropertyAll(8),
    shadowColor: MaterialStatePropertyAll(
        c.dark ? const Color(0x99000000) : const Color(0x3309090B)),
  );
}

/// A monitor with its number. [next]: the button that jumps to the next one.
class NxMonitorIcon extends StatelessWidget {
  final String label;
  final bool selected;
  final bool next;
  const NxMonitorIcon(this.label,
      {super.key, this.selected = false, this.next = false});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final fg = selected ? c.primaryFg : c.fg;
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
          color: selected ? c.primary : null,
          borderRadius: BorderRadius.circular(8)),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
              next
                  ? Icons.screen_rotation_alt_outlined
                  : Icons.desktop_windows_outlined,
              size: 20,
              color: fg),
          if (!next)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(label,
                  style: nxText(context,
                      size: 9, weight: FontWeight.w700, color: fg, height: 1)),
            )
          else
            Positioned(
              right: 1,
              bottom: 1,
              child: Text(label,
                  style: nxText(context,
                      size: 9, weight: FontWeight.w700, color: fg, height: 1)),
            ),
        ],
      ),
    );
  }
}

/// "断开" in red text, used as the toolbar's close button.
Widget nxDisconnectLabel(BuildContext context) => Center(
      child: Text(nxT('session.disconnect'),
          style: nxText(context,
              size: 13.5,
              weight: FontWeight.w600,
              color: NxColors.of(context).danger)),
    );

/// Device name and latency at the start of the toolbar.
class NxToolbarPeer extends StatelessWidget {
  final String id;
  final FFI ffi;
  const NxToolbarPeer({super.key, required this.id, required this.ffi});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return ChangeNotifierProvider.value(
      value: ffi.qualityMonitorModel,
      child: Consumer<QualityMonitorModel>(builder: (context, q, _) {
        final delay = q.data.delay;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                    color: NxColors.ok, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(nxPeerName(id),
                    overflow: TextOverflow.ellipsis,
                    style: nxText(context,
                        size: 13.5, weight: FontWeight.w600, color: c.fg)),
              ),
              if (delay != null && delay.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(delay.endsWith('ms') ? delay : '$delay ms',
                    style:
                        nxText(context, size: 12, color: c.muted, mono: true)),
              ],
              const SizedBox(width: 6),
              Container(width: 1, height: 18, color: c.border),
            ],
          ),
        );
      }),
    );
  }
}
