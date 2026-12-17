// Screens for assist and help links. Pure UI: every network call comes in
// as a callback, so tests can render them without the Rust core.

import 'package:flutter/material.dart';

import '../api_errors.dart';
import '../theme.dart';
import 'assist_link.dart';
import 'assist_strings.dart';

/// Shown in place of the device list while this computer is being helped.
class NxGuestPanel extends StatelessWidget {
  final bool zh;
  final String helper;

  /// "help": they asked for help; "once": they opened a help link;
  /// "control": they came to help `helper`, and connect with [onConnect].
  final String kind;
  final VoidCallback onEnd;
  final VoidCallback? onConnect;

  const NxGuestPanel({
    super.key,
    required this.zh,
    required this.helper,
    required this.kind,
    required this.onEnd,
    this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    String t(String k) => nxAssistT(zh, k, [helper]);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  _Avatar(helper, size: 72),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF22C55E),
                        border: Border.all(color: c.bg, width: 3),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                  t(switch (kind) {
                    'help' => 'guest.asked.title',
                    'control' => 'guest.control.title',
                    _ => 'guest.wait.title',
                  }),
                  textAlign: TextAlign.center,
                  style: nxText(context,
                      size: 26, weight: FontWeight.w700, letterSpacing: -0.4)),
              const SizedBox(height: 28),
              if (kind == 'control') ...[
                NxButton(
                  label: t('guest.connect'),
                  icon: Icons.arrow_forward_rounded,
                  height: 44,
                  onPressed: onConnect,
                ),
                const SizedBox(height: 10),
              ],
              NxButton(
                label: t('guest.end'),
                icon: Icons.close_rounded,
                kind: NxButtonKind.outline,
                height: 44,
                onPressed: onEnd,
              ),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.soft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 16, color: c.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(nxAssistT(zh, 'guest.note'),
                          style: nxText(context,
                              size: 13, color: c.muted, height: 1.5)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final double size;
  const _Avatar(this.name, {this.size = 36});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final first = name.trim().isEmpty ? '?' : name.trim().characters.first;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
      child: Text(first.toUpperCase(),
          style: nxText(context,
              size: size * 0.42, weight: FontWeight.w600, color: c.primaryFg)),
    );
  }
}

// ------------------------------------------------------------ helper side

typedef NxCreateLink = Future<(NxMyLink, String url)> Function(
    String kind, String note);

/// "Help someone": make a help link or an ask-for-help link, list and
/// revoke mine. Lives in the remote help dialog.
class NxHelpOthers extends StatefulWidget {
  final bool zh;
  final bool signedIn;
  final Future<List<NxMyLink>> Function() load;
  final NxCreateLink create;
  final Future<void> Function(int id) revoke;
  final void Function(String text) copy;

  /// The 协助码 for a link's web address (adds this server's key).
  final String Function(String url)? codeFor;

  const NxHelpOthers({
    super.key,
    required this.zh,
    required this.signedIn,
    required this.load,
    required this.create,
    required this.revoke,
    required this.copy,
    this.codeFor,
  });

  @override
  State<NxHelpOthers> createState() => _NxHelpOthersState();
}

class _NxHelpOthersState extends State<NxHelpOthers> {
  final _note = TextEditingController();
  List<NxMyLink>? _links;
  String? _error;
  String _busy = '';

  String t(String k, [List<Object> a = const []]) => nxAssistT(widget.zh, k, a);

  @override
  void initState() {
    super.initState();
    if (widget.signedIn) _reload();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final l = await widget.load();
      if (mounted) setState(() => _links = l);
    } on NxApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _create(String kind) async {
    setState(() {
      _busy = kind;
      _error = null;
    });
    try {
      final (link, url) = await widget.create(kind, _note.text.trim());
      _note.clear();
      if (!mounted) return;
      setState(() => _busy = '');
      await showDialog(
          context: context,
          builder: (_) => NxShareDialog(
              zh: widget.zh,
              kind: link.kind,
              url: url,
              code: widget.codeFor?.call(url) ?? '',
              copy: widget.copy));
      await _reload();
    } on NxApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _revoke(NxMyLink l) async {
    try {
      await widget.revoke(l.id);
      await _reload();
    } on NxApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    if (!widget.signedIn) {
      return Text(t('others.signin'),
          style: nxText(context, size: 13, color: c.muted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        NxField(
            label: t('others.note.title'),
            hint: t('others.note.hint'),
            controller: _note),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _MakeButton(
                icon: Icons.link_rounded,
                title: t('others.once'),
                note: t('others.once.note'),
                busy: _busy == 'once',
                onTap: _busy.isEmpty ? () => _create('once') : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MakeButton(
                icon: Icons.screen_share_outlined,
                title: t('others.control'),
                note: t('others.control.note'),
                busy: _busy == 'control',
                onTap: _busy.isEmpty ? () => _create('control') : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _MakeButton(
          icon: Icons.pan_tool_outlined,
          title: t('others.help'),
          note: t('others.help.note'),
          busy: _busy == 'help',
          onTap: _busy.isEmpty ? () => _create('help') : null,
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          NxNotice(_error!, error: true),
        ],
        const SizedBox(height: 18),
        Text(t('others.list'),
            style: nxText(context,
                size: 12, weight: FontWeight.w600, color: c.muted)),
        const SizedBox(height: 6),
        if (_links == null)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Center(
                child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))),
          )
        else if (_links!.isEmpty)
          Text(t('others.empty'),
              style: nxText(context, size: 13, color: c.muted))
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: ListView(
              shrinkWrap: true,
              children: [for (final l in _links!) _linkRow(context, l)],
            ),
          ),
      ],
    );
  }

  Widget _linkRow(BuildContext context, NxMyLink l) {
    final c = NxColors.of(context);
    final state = l.isHelp
        ? ''
        : l.usedAt != null
            ? t('others.state.used')
            : t('others.state.waiting');
    final title = l.note.isEmpty ? t('others.kind.${l.kind}') : l.note;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(
        children: [
          Icon(
              switch (l.kind) {
                'help' => Icons.pan_tool_outlined,
                'control' => Icons.screen_share_outlined,
                _ => Icons.link_rounded,
              },
              size: 16,
              color: c.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    overflow: TextOverflow.ellipsis,
                    style: nxText(context, size: 13, weight: FontWeight.w600)),
                Text(
                    [
                      // The title already says the kind when there is no note.
                      if (l.note.isNotEmpty) t('others.kind.${l.kind}'),
                      if (state.isNotEmpty) state,
                    ].join(' · '),
                    style: nxText(context, size: 12, color: c.muted)),
              ],
            ),
          ),
          if (l.url != null)
            NxButton(
                label: t('others.copy'),
                kind: NxButtonKind.ghost,
                height: 30,
                onPressed: () => widget.copy(nxShareText(widget.zh, 'help',
                    l.url!, widget.codeFor?.call(l.url!) ?? ''))),
          if (l.usedAt == null)
            NxButton(
                label: t('others.revoke'),
                kind: NxButtonKind.ghost,
                height: 30,
                onPressed: () => _revoke(l)),
        ],
      ),
    );
  }
}

class _MakeButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String note;
  final bool busy;
  final VoidCallback? onTap;
  const _MakeButton(
      {required this.icon,
      required this.title,
      required this.note,
      required this.busy,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(icon, size: 18, color: c.fg),
              const SizedBox(height: 8),
              Text(title,
                  style: nxText(context, size: 13, weight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(note,
                  style:
                      nxText(context, size: 12, color: c.muted, height: 1.4)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a new link with a ready-to-send message.
class NxShareDialog extends StatelessWidget {
  final bool zh;
  final String kind;
  final String url;
  final String code;
  final void Function(String text) copy;

  const NxShareDialog(
      {super.key,
      required this.zh,
      required this.kind,
      this.code = '',
      required this.url,
      required this.copy});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final help = kind == 'help';
    final text = nxShareText(zh, kind, url, code);
    return NxDialog(
      title: nxAssistT(zh, help ? 'share.title.help' : 'share.title.once'),
      actions: [
        NxButton(
            label: nxAssistT(zh, 'common.close'),
            kind: NxButtonKind.outline,
            onPressed: () => Navigator.pop(context)),
        NxButton(
            label: nxAssistT(zh, 'share.copy'),
            icon: Icons.copy_rounded,
            onPressed: () => copy(text)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(nxAssistT(zh, 'share.body'),
              style: nxText(context, size: 13, color: c.muted)),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.soft,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: c.border),
            ),
            child: SelectableText(text,
                style: nxText(context, size: 14, height: 1.5)),
          ),
          if (!help) ...[
            const SizedBox(height: 8),
            Text(nxAssistT(zh, 'share.once.note'),
                style: nxText(context, size: 12, color: c.muted)),
          ],
        ],
      ),
    );
  }
}

// ----------------------------------------------------- the helped person

/// "Ask who?": the help links saved on this computer.
class NxHelpList extends StatelessWidget {
  final bool zh;
  final List<NxHelpEntry> entries;
  final void Function(NxHelpEntry e) onAsk;
  final void Function(NxHelpEntry e) onRemove;

  const NxHelpList({
    super.key,
    required this.zh,
    required this.entries,
    required this.onAsk,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(nxAssistT(zh, 'help.body'),
            style: nxText(context, size: 13, color: c.muted)),
        const SizedBox(height: 10),
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) Divider(height: 1, color: c.border),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                _Avatar(entries[i].helper),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entries[i].title,
                          overflow: TextOverflow.ellipsis,
                          style: nxText(context,
                              size: 14, weight: FontWeight.w600)),
                      Text('${entries[i].helper} · ${entries[i].link.server}',
                          overflow: TextOverflow.ellipsis,
                          style: nxText(context, size: 12, color: c.muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: nxAssistT(zh, 'help.remove'),
                  icon: Icon(Icons.delete_outline, size: 18, color: c.muted),
                  onPressed: () => onRemove(entries[i]),
                ),
                const SizedBox(width: 4),
                NxButton(
                  label: nxAssistT(zh, 'help.ask'),
                  icon: Icons.pan_tool_outlined,
                  onPressed: () => onAsk(entries[i]),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Paste a help link, see whose it is, add it with a note.
class NxAddHelpDialog extends StatefulWidget {
  final bool zh;

  /// `(kind, helper)` for a link, without using it.
  final Future<(String, String)> Function(NxAssistLink link) peek;
  final String initial;

  const NxAddHelpDialog(
      {super.key, required this.zh, required this.peek, this.initial = ''});

  @override
  State<NxAddHelpDialog> createState() => _NxAddHelpDialogState();
}

class _NxAddHelpDialogState extends State<NxAddHelpDialog> {
  late final _link = TextEditingController(text: widget.initial);
  final _note = TextEditingController();
  NxAssistLink? _parsed;
  String? _helper;
  String? _error;
  bool _busy = false;

  String t(String k, [List<Object> a = const []]) => nxAssistT(widget.zh, k, a);

  @override
  void initState() {
    super.initState();
    if (widget.initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
  }

  @override
  void dispose() {
    _link.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final link = NxAssistLink.parse(_link.text);
    setState(() {
      _parsed = null;
      _helper = null;
      _error = link == null ? t('help.add.bad') : null;
    });
    if (link == null) return;
    setState(() => _busy = true);
    try {
      final (kind, helper) = await widget.peek(link);
      if (!mounted) return;
      setState(() {
        if (kind != 'help') {
          _error = t('help.add.once');
        } else {
          _parsed = link;
          _helper = helper;
          if (_note.text.isEmpty) _note.text = helper;
        }
      });
    } on NxApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    final ready = _parsed != null && _helper != null;
    return NxDialog(
      title: t('help.add.title'),
      actions: [
        NxButton(
            label: t('common.cancel'),
            kind: NxButtonKind.outline,
            onPressed: () => Navigator.pop(context)),
        ready
            ? NxButton(
                label: t('help.add.ok'),
                onPressed: () => Navigator.pop(
                    context,
                    NxHelpEntry(
                        link: _parsed!,
                        helper: _helper!,
                        note: _note.text.trim())))
            : NxButton(
                label: t('help.add.check'),
                loading: _busy,
                onPressed: _busy ? null : _check),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NxField(
            label: t('help.add.link'),
            hint: t('help.add.link.hint'),
            controller: _link,
            autofocus: widget.initial.isEmpty,
            error: _error,
            onSubmitted: (_) => _check(),
          ),
          if (ready) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: c.soft, borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  _Avatar(_helper!),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('help.add.who', [_helper!]),
                            style: nxText(context,
                                size: 14, weight: FontWeight.w600)),
                        Text(_parsed!.server,
                            style: nxText(context, size: 12, color: c.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NxField(label: t('help.add.note'), controller: _note),
          ],
        ],
      ),
    );
  }
}

/// A menu row with an icon, a title and a hint.
class NxMenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String note;
  const NxMenuRow(
      {super.key, required this.icon, required this.title, required this.note});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: c.fg),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title,
                style: nxText(context, size: 14, weight: FontWeight.w600)),
            Text(note, style: nxText(context, size: 12, color: c.muted)),
          ],
        ),
      ],
    );
  }
}

/// What "复制" puts on the clipboard: one line with the link, one with the
/// 协助码 (left out when there is none).
String nxShareText(bool zh, String kind, String url, String code) {
  final key = kind == 'control'
      ? 'control'
      : kind == 'help'
          ? 'help'
          : 'once';
  final text = nxAssistT(zh, 'share.text.$key', [url, code]);
  return code.isEmpty ? text.split('\n').first : text;
}

/// "请别人协助我": one big button to paste the helper's code. Copying my
/// own code is a small link underneath, for the rare case.
class NxGetHelp extends StatefulWidget {
  final bool zh;

  /// No signed-in server: my code only works on the local network.
  final bool lanOnly;
  final Future<void> Function() onPaste;
  final Future<void> Function() onCopy;

  const NxGetHelp(
      {super.key,
      required this.zh,
      required this.lanOnly,
      required this.onPaste,
      required this.onCopy});

  @override
  State<NxGetHelp> createState() => _NxGetHelpState();
}

class _NxGetHelpState extends State<NxGetHelp> {
  bool _pasting = false;
  bool _copying = false;
  bool _hover = false;

  String t(String k) => nxAssistT(widget.zh, k);

  Future<void> _run(Future<void> Function() f, void Function(bool) set) async {
    setState(() => set(true));
    try {
      await f();
    } finally {
      if (mounted) setState(() => set(false));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        NxButton(
          label: t('get.paste'),
          icon: Icons.content_paste_rounded,
          expand: true,
          height: 52,
          loading: _pasting,
          onPressed: () => _run(widget.onPaste, (v) => _pasting = v),
        ),
        const SizedBox(height: 14),
        Center(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: GestureDetector(
              onTap: _copying
                  ? null
                  : () => _run(widget.onCopy, (v) => _copying = v),
              child: Text(t(widget.lanOnly ? 'get.copy.lan' : 'get.copy'),
                  style: nxText(context,
                          size: 12.5, color: _hover ? c.fg : c.muted)
                      .copyWith(
                          decoration: TextDecoration.underline,
                          decorationColor: _hover ? c.fg : c.muted)),
            ),
          ),
        ),
      ],
    );
  }
}

/// The one confirm every 协助码 goes through, wherever it came from: the
/// first of a temporary code's two steps (连接 here, 允许 when they connect).
class NxConfirmCode extends StatelessWidget {
  final bool zh;
  final String question;

  /// Shown small under the question, e.g. the server's address.
  final String detail;

  const NxConfirmCode(
      {super.key, required this.zh, required this.question, this.detail = ''});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return NxDialog(
      title: question,
      actions: [
        NxButton(
            label: nxAssistT(zh, 'common.cancel'),
            kind: NxButtonKind.outline,
            onPressed: () => Navigator.pop(context, false)),
        NxButton(
            label: nxAssistT(zh, 'ask.connect'),
            onPressed: () => Navigator.pop(context, true)),
      ],
      child: Text(detail,
          style: nxText(context, size: 13, color: c.muted, mono: true)),
    );
  }
}
