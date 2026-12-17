// nexdesk look for the controller side of a session: the "connecting" card
// and the few prompts people actually meet (password, not accepted, offline,
// disconnected). Anything else still goes to the upstream dialogs.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';

import '../strings.dart';
import '../theme.dart';

const _kName = 'nx-name';
const _kOs = 'nx-os';

/// Saved before connecting so the session window (its own engine) can show
/// the name the user knows the device by.
Future<void> nxRememberPeer(String id, String name, String os) async {
  if (id.isEmpty) return;
  await bind.mainSetPeerOption(id: id, key: _kName, value: name);
  await bind.mainSetPeerOption(id: id, key: _kOs, value: os);
}

String nxPeerName(String id) {
  final n = bind.mainGetPeerOptionSync(id: id, key: _kName);
  if (n.isNotEmpty) return n;
  final a = bind.mainGetPeerOptionSync(id: id, key: 'alias');
  return a.isNotEmpty ? a : nxFormatId(id);
}

String nxFormatId(String id) {
  if (!RegExp(r'^\d{9}$').hasMatch(id)) return id;
  return '${id.substring(0, 3)} ${id.substring(3, 6)} ${id.substring(6)}';
}

class _State {
  bool waiting = false;
  DateTime started = DateTime.now();
}

final _states = <SessionID, _State>{};
_State _of(SessionID sid) => _states.putIfAbsent(sid, () => _State());

/// Replaces the upstream "Connecting..." spinner.
void nxShowConnecting(OverlayDialogManager dm, SessionID sid, String peerId) {
  final s = _of(sid);
  s.waiting = false;
  s.started = DateTime.now();
  _showConnecting(dm, sid, peerId, waiting: false);
}

void _showConnecting(OverlayDialogManager dm, SessionID sid, String peerId,
    {required bool waiting}) {
  dm.dismissAll();
  void cancel() {
    dm.dismissAll();
    closeConnection();
  }

  dm.show((setState, close, context) => NxAlert(
        onCancel: cancel,
        body: NxConnectingCard(
            name: nxPeerName(peerId),
            sub: _sub(peerId),
            waiting: waiting,
            onCancel: cancel),
      ));
}

/// Returns true when the message was shown here.
bool nxHandleMsgBox(Map<String, dynamic> evt, SessionID sid, String peerId,
    OverlayDialogManager dm, FFI? ffi) {
  final type = '${evt['type']}';
  final title = '${evt['title']}';
  final text = '${evt['text']}';
  final s = _of(sid);
  final name = nxPeerName(peerId);
  final connected = ffi?.ffiModel.pi.isSet.value ?? false;

  if (type == 'input-password' || type == 're-input-password') {
    s.waiting = false;
    _showPassword(dm, sid, name, wrong: type == 're-input-password');
    return true;
  }
  if (type == 'wait-remote-accept-nook') {
    s.waiting = true;
    _showConnecting(dm, sid, peerId, waiting: true);
    return true;
  }
  if (type != 'error' || title != 'Connection Error') return false;

  void reconnect() => ffi?.ffiModel.reconnect(dm, sid, false);

  if (text.toLowerCase().contains('offline')) {
    _notice(
        dm, nxT('session.offline.title', [name]), nxT('session.offline.text'), [
      (nxT('common.ok'), true, closeConnection),
    ]);
    return true;
  }
  if (s.waiting && !connected) {
    s.waiting = false;
    _notice(
        dm, nxT('session.denied.title', [name]), nxT('session.denied.text'), [
      (nxT('common.close'), false, closeConnection),
      (nxT('session.askAgain'), true, reconnect),
    ]);
    return true;
  }
  if (connected && text == 'Closed manually by the peer') {
    final mins = DateTime.now().difference(s.started).inMinutes;
    _notice(
        dm,
        nxT('session.closed.title'),
        mins < 1
            ? nxT('session.closed.text0', [name])
            : nxT('session.closed.text', [name, mins]),
        [
          (nxT('common.close'), false, closeConnection),
          (nxT('session.reconnect'), true, reconnect),
        ]);
    return true;
  }
  return false;
}

typedef _Action = (String label, bool primary, VoidCallback onTap);

void _notice(
    OverlayDialogManager dm, String title, String text, List<_Action> actions) {
  dm.dismissAll();
  dm.show((setState, close, context) => NxAlert(
        onCancel: () {
          close();
          actions.first.$3();
        },
        onSubmit: () {
          close();
          actions.last.$3();
        },
        body: NxDialog(
          title: title,
          actions: [
            for (final a in actions)
              NxButton(
                label: a.$1,
                kind: a.$2 ? NxButtonKind.primary : NxButtonKind.outline,
                onPressed: () {
                  close();
                  a.$3();
                },
              ),
          ],
          child: Text(text,
              style:
                  nxText(context, size: 14, color: NxColors.of(context).muted)),
        ),
      ));
}

void _showPassword(OverlayDialogManager dm, SessionID sid, String name,
    {required bool wrong}) async {
  var remember = await bind.sessionGetRemember(sessionId: sid) ?? true;
  final ctl = TextEditingController();
  dm.dismissAll();
  dm.show((setState, close, context) {
    final c = NxColors.of(context);
    void cancel() {
      close();
      closeConnection();
    }

    var sent = false;
    void submit() {
      final pw = ctl.text.trim();
      if (pw.isEmpty || sent) return;
      sent = true;
      bind.sessionLogin(
          sessionId: sid,
          osUsername: '',
          osPassword: '',
          password: pw,
          remember: remember);
      close();
      dm.showLoading(nxT('session.loggingIn'), onCancel: closeConnection);
    }

    return NxAlert(
        onCancel: cancel,
        onSubmit: submit,
        body: NxDialog(
          title: nxT('session.password.title', [name]),
          actions: [
            NxButton(
                label: nxT('common.cancel'),
                kind: NxButtonKind.outline,
                onPressed: cancel),
            NxButton(label: nxT('session.connect'), onPressed: submit),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(nxT('session.password.text'),
                  style: nxText(context, size: 14, color: c.muted)),
              const SizedBox(height: 16),
              NxField(
                label: nxT('session.password'),
                controller: ctl,
                obscure: true,
                autofocus: true,
                error: wrong ? nxT('session.password.wrong') : null,
                onSubmitted: (_) => submit(),
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => setState(() => remember = !remember),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: Checkbox(
                        value: remember,
                        onChanged: (v) => setState(() => remember = v ?? false),
                        activeColor: c.primary,
                        checkColor: c.primaryFg,
                        side: BorderSide(color: c.muted),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(nxT('session.remember'),
                        style: nxText(context, size: 14)),
                  ],
                ),
              ),
            ],
          ),
        ));
  });
}

String _sub(String id) {
  final os = bind.mainGetPeerOptionSync(id: id, key: _kOs);
  return [if (os.isNotEmpty) os, nxFormatId(id)].join(' · ');
}

class NxConnectingCard extends StatefulWidget {
  final String name;
  final String sub;
  final bool waiting;
  final VoidCallback onCancel;
  const NxConnectingCard(
      {super.key,
      required this.name,
      required this.sub,
      required this.waiting,
      required this.onCancel});

  @override
  State<NxConnectingCard> createState() => _NxConnectingCardState();
}

class _NxConnectingCardState extends State<NxConnectingCard> {
  Timer? _tick;
  int _secs = 0;

  @override
  void initState() {
    super.initState();
    if (widget.waiting) {
      _tick = Timer.periodic(const Duration(seconds: 1),
          (_) => mounted ? setState(() => _secs++) : null);
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    Widget step(String label, int state, [String? note]) {
      // 0 todo, 1 running, 2 done
      final Widget mark = state == 2
          ? Icon(Icons.check_circle_rounded, size: 18, color: NxColors.ok)
          : state == 1
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: c.fg))
              : Icon(Icons.radio_button_unchecked_rounded,
                  size: 18, color: c.off);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            SizedBox(width: 20, child: Center(child: mark)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style: nxText(context,
                      size: 14,
                      weight: state == 1 ? FontWeight.w500 : FontWeight.w400,
                      color: state == 0 ? c.muted : c.fg)),
            ),
            if (note != null)
              Text(note, style: nxText(context, size: 13, color: c.muted)),
          ],
        ),
      );
    }

    final w = widget.waiting;
    return NxDialog(
      title: nxT('session.connecting', [widget.name]),
      actions: [
        NxButton(
            label: nxT('common.cancel'),
            kind: NxButtonKind.outline,
            onPressed: widget.onCancel),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.sub,
              style: nxText(context, size: 13, color: c.muted, mono: true)),
          const SizedBox(height: 16),
          step(nxT('session.step.find'), w ? 2 : 1),
          step(nxT('session.step.secure'), w ? 2 : 0),
          step(nxT('session.step.accept'), w ? 1 : 0,
              w ? nxT('session.waited', [_secs]) : null),
        ],
      ),
    );
  }
}

/// Lets nexdesk dialogs go through the upstream dialog manager (which wants a
/// CustomAlertDialog) while keeping Esc and Enter working.
class NxAlert extends CustomAlertDialog {
  final Widget body;
  const NxAlert({super.key, required this.body, super.onSubmit, super.onCancel})
      : super(content: const SizedBox.shrink());

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        if (e.logicalKey == LogicalKeyboardKey.escape && onCancel != null) {
          onCancel!();
          return KeyEventResult.handled;
        }
        if ((e.logicalKey == LogicalKeyboardKey.enter ||
                e.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            onSubmit != null) {
          onSubmit!();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: body,
    );
  }
}
