// nexdesk look for the remote-control toolbar: plain icons on the page
// colour, a grey hover, a device chip on the left and a red "断开" on the
// right. The menus themselves stay upstream so every feature is still there.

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

/// [custom]: the button draws its own white icon (monitor switcher), so it
/// keeps a dark fill to stay readable.
Color nxToolbarButtonBg(BuildContext context, bool hover, Color upstream,
    {bool custom = false}) {
  final c = NxColors.of(context);
  if (custom) {
    return hover ? const Color(0xFF3F3F46) : const Color(0xFF27272A);
  }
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
