// First-run guide: how will you use nexdesk? Server, being helped, LAN only,
// or skip. Nothing here is required; servers can be added later.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';

import 'assist/assist_link.dart';
import 'assist/assist_service.dart';
import 'assist/assist_strings.dart';
import 'assist/assist_views.dart';
import 'server_api.dart';
import 'strings.dart';
import 'theme.dart';

const String kNxOnboarded = 'nx-onboarded';

bool nxNeedsOnboarding() =>
    bind.mainGetLocalOption(key: kNxOnboarded) != 'Y' && !bind.isIncomingOnly();

enum _Step { choose, server, auth, assist }

enum _AuthMode { login, setup, register }

class NxOnboardingPage extends StatefulWidget {
  final VoidCallback onDone;

  /// Open straight at the server step (adding a server, or signing in again
  /// from the home page). Going back from there closes the page.
  final bool serverOnly;
  final String initialAddress;

  const NxOnboardingPage(
      {super.key,
      required this.onDone,
      this.serverOnly = false,
      this.initialAddress = ''});

  @override
  State<NxOnboardingPage> createState() => _NxOnboardingPageState();
}

class _NxOnboardingPageState extends State<NxOnboardingPage>
    with WidgetsBindingObserver {
  _Step _step = _Step.choose;
  final List<_Step> _history = [];

  // server
  final _address = TextEditingController();
  String? _serverError;
  bool _busy = false;
  NxServerInfo? _info;
  bool _insecureAccepted = false;

  /// Goes up with every check and cancel; an answer to an older one is dropped.
  int _check = 0;

  // auth
  _AuthMode _mode = _AuthMode.login;
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _password2 = TextEditingController();
  final _displayName = TextEditingController();
  final _code = TextEditingController();
  String? _authError;

  List<String> _lanIps = [];

  @override
  void initState() {
    super.initState();
    if (widget.serverOnly) {
      _step = _Step.server;
      _address.text = widget.initialAddress;
    }
    nxLanAddresses().then((ips) {
      if (mounted) setState(() => _lanIps = ips);
    });
    WidgetsBinding.instance.addObserver(this);
    if (!widget.serverOnly) {
      NxAssist.pending.addListener(_fromPending);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (NxAssist.pending.value != null) {
          _fromPending();
        } else {
          _checkClipboard();
        }
      });
    }
  }

  /// Opened from a help link or the downloaded exe: ask here, before the
  /// home page exists.
  void _fromPending() {
    final link = NxAssist.pending.value;
    final ok = NxAssist.approved;
    if (link == null || (ok != null && ok.sameAs(link))) return;
    NxAssist.pending.value = null;
    _offerCode(NxAssistCode.server(link));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !widget.serverOnly) {
      _checkClipboard();
    }
  }

  /// Opened right after copying a help message: offer it at once.
  Future<void> _checkClipboard() async {
    final code = await nxClipboardCode(fresh: true);
    if (code != null) await _offerCode(code);
  }

  @override
  void dispose() {
    for (final c in [
      _address,
      _username,
      _password,
      _password2,
      _displayName,
      _code,
    ]) {
      c.dispose();
    }
    WidgetsBinding.instance.removeObserver(this);
    NxAssist.pending.removeListener(_fromPending);
    super.dispose();
  }

  void _go(_Step s) => setState(() {
        _history.add(_step);
        _step = s;
      });

  void _back() {
    if (widget.serverOnly && _history.isEmpty) {
      widget.onDone();
      return;
    }
    _back0();
  }

  void _back0() => setState(() {
        _step = _history.isEmpty ? _Step.choose : _history.removeLast();
        _serverError = null;
        _authError = null;
      });

  Future<void> _finish() async {
    // IP access is on by default (LAN addresses only, see src/nexdesk.rs).
    if (!widget.serverOnly) {
      await bind.mainSetOption(key: kOptionDirectServer, value: 'Y');
      await bind.mainSetLocalOption(key: kNxOnboarded, value: 'Y');
    }
    widget.onDone();
  }

  // ---------------------------------------------------------------- actions

  Future<void> _checkServer() async {
    if (_busy) return;
    if (_address.text.trim().isEmpty) {
      setState(() => _serverError = nxT('srv_empty'));
      return;
    }
    setState(() {
      _busy = true;
      _serverError = null;
      _info = null;
      _insecureAccepted = false;
    });
    final check = ++_check;
    bool current() => mounted && check == _check;
    try {
      final info = await nxProbeServer(_address.text);
      if (!current()) return;
      setState(() => _info = info);
      if (!info.needsInsecureWarning) await _useServer();
    } on NxApiException catch (e) {
      if (current()) setState(() => _serverError = e.message);
    } catch (e) {
      if (current()) setState(() => _serverError = e.toString());
    } finally {
      if (current()) setState(() => _busy = false);
    }
  }

  void _cancelCheck() => setState(() {
        _check++;
        _busy = false;
      });

  Future<void> _useServer() async {
    final info = _info;
    if (info == null) return;
    await nxUseServer(info);
    _mode = info.needsSetup ? _AuthMode.setup : _AuthMode.login;
    _authError = null;
    _go(_Step.auth);
  }

  Future<void> _submitAuth() async {
    final info = _info;
    if (info == null || _busy) return;
    final username = _username.text.trim();
    final password = _password.text;
    final code = _code.text.trim();
    String? err;
    if (username.isEmpty || password.isEmpty) err = nxT('auth_fill_all');
    if (_mode != _AuthMode.login) {
      if (code.isEmpty) {
        err = nxT('auth_fill_all');
      } else if (password.length < 8) {
        err = nxT('auth_password_short');
      } else if (password != _password2.text) {
        err = nxT('auth_password_mismatch');
      }
    }
    if (err != null) {
      setState(() => _authError = err);
      return;
    }
    setState(() {
      _busy = true;
      _authError = null;
    });
    try {
      switch (_mode) {
        case _AuthMode.login:
          await nxLogin(info, username, password);
          break;
        case _AuthMode.setup:
          await nxSetup(
              info, code, username, password, _displayName.text.trim());
          break;
        case _AuthMode.register:
          await nxRegister(
              info, code, username, password, _displayName.text.trim());
          break;
      }
      await _finish();
    } on NxApiException catch (e) {
      setState(() => _authError = e.message);
    } catch (e) {
      setState(() => _authError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------- views

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Container(
      color: c.bg,
      child: Stack(
        children: [
          const Positioned(left: 24, top: 20, child: NxWordmark()),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 72, 24, 40),
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: _step == _Step.choose ? 640 : 440),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: KeyedSubtree(
                      key: ValueKey('$_step$_mode'), child: _body(context)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    switch (_step) {
      case _Step.choose:
        return _choose(context);
      case _Step.server:
        return _server(context);
      case _Step.auth:
        return _auth(context);
      case _Step.assist:
        return _assist(context);
    }
  }

  Widget _header(BuildContext context, String title, String subtitle) {
    final c = NxColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: nxText(context,
                size: 24, weight: FontWeight.w600, letterSpacing: -0.48)),
        const SizedBox(height: 6),
        Text(subtitle,
            style: nxText(context, size: 14, color: c.muted, height: 1.5)),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _gap([double h = 16]) => SizedBox(height: h);

  Widget _choose(BuildContext context) {
    final List<(IconData, String, VoidCallback)> options = [
      (Icons.dns_outlined, 'ob_server', () => _go(_Step.server)),
      (Icons.support_agent_outlined, 'ob_assist', _getHelp),
      (Icons.arrow_forward, 'ob_skip', _finish),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context, nxT('ob_title'), nxT('ob_subtitle')),
        LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth > 560 ? options.length : 1;
          final w = (box.maxWidth - 12 * (cols - 1)) / cols;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final o in options)
                SizedBox(
                    width: w,
                    child: _OptionTile(
                        icon: o.$1,
                        title: nxT(o.$2),
                        description: nxT('${o.$2}_desc'),
                        onTap: o.$3)),
            ],
          );
        }),
      ],
    );
  }

  Widget _buttons(List<Widget> right, {bool back = true}) {
    return Row(
      children: [
        if (back)
          NxButton(
              label: nxT('ob_back'),
              kind: NxButtonKind.ghost,
              icon: Icons.arrow_back,
              onPressed: _busy ? null : _back),
        const Spacer(),
        ...right,
      ],
    );
  }

  Widget _server(BuildContext context) {
    final info = _info;
    final showInsecure = info != null && info.needsInsecureWarning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context, nxT('srv_title'), nxT('srv_subtitle')),
        NxField(
          label: nxT('srv_address'),
          controller: _address,
          hint: nxT('srv_address_hint'),
          autofocus: true,
          error: _serverError,
          helper: _busy ? nxT('srv_checking') : null,
          onSubmitted: (_) => _checkServer(),
        ),
        if (showInsecure) ...[
          _gap(),
          NxNotice(nxT('srv_insecure')),
          _gap(12),
          NxButton(
              label: nxT('srv_insecure_ok'),
              kind: NxButtonKind.outline,
              onPressed: () {
                setState(() => _insecureAccepted = true);
                _useServer();
              }),
        ],
        _gap(24),
        _buttons([
          if (_busy) ...[
            NxButton(
                label: nxT('ob_cancel'),
                kind: NxButtonKind.outline,
                onPressed: _cancelCheck),
            const SizedBox(width: 10),
          ],
          NxButton(
              label: nxT('ob_continue'),
              loading: _busy,
              onPressed:
                  showInsecure && !_insecureAccepted ? null : _checkServer),
        ]),
      ],
    );
  }

  Widget _auth(BuildContext context) {
    final host = _info?.host ?? '';
    final (title, subtitle, action) = switch (_mode) {
      _AuthMode.login => (
          nxT('auth_login_title', [host]),
          nxT('auth_login_subtitle'),
          nxT('auth_login')
        ),
      _AuthMode.setup => (
          nxT('auth_setup_title', [host]),
          nxT('auth_setup_subtitle'),
          nxT('auth_setup')
        ),
      _AuthMode.register => (
          nxT('auth_register_title'),
          nxT('auth_register_subtitle'),
          nxT('auth_register')
        ),
    };
    final creating = _mode != _AuthMode.login;
    void submit(String _) => _submitAuth();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context, title, subtitle),
        if (creating) ...[
          NxField(
              label: nxT(_mode == _AuthMode.setup
                  ? 'auth_setup_code'
                  : 'auth_invite_code'),
              controller: _code,
              hint: 'XXXX-XXXX',
              mono: true,
              autofocus: true,
              onSubmitted: submit),
          _gap(),
        ],
        NxField(
            label: nxT('auth_username'),
            controller: _username,
            autofocus: !creating,
            onSubmitted: submit),
        _gap(),
        NxField(
            label: nxT('auth_password'),
            controller: _password,
            obscure: true,
            helper: creating ? nxT('auth_password_short') : null,
            onSubmitted: submit),
        if (creating) ...[
          _gap(),
          NxField(
              label: nxT('auth_password_again'),
              controller: _password2,
              obscure: true,
              onSubmitted: submit),
          _gap(),
          NxField(
              label: nxT('auth_display_name'),
              controller: _displayName,
              onSubmitted: submit),
        ],
        if (_authError != null) ...[
          _gap(),
          NxNotice(_authError!, error: true),
        ],
        _gap(24),
        _buttons([
          NxButton(label: action, loading: _busy, onPressed: _submitAuth),
        ]),
        _gap(20),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            if (_mode == _AuthMode.login)
              NxButton(
                  label: nxT('auth_have_invite'),
                  kind: NxButtonKind.ghost,
                  height: 32,
                  onPressed: () => setState(() {
                        _mode = _AuthMode.register;
                        _authError = null;
                      })),
            if (_mode == _AuthMode.register)
              NxButton(
                  label: nxT('auth_have_account'),
                  kind: NxButtonKind.ghost,
                  height: 32,
                  onPressed: () => setState(() {
                        _mode = _AuthMode.login;
                        _authError = null;
                      })),
            if (_mode != _AuthMode.setup)
              NxButton(
                  label: nxT('auth_skip_login'),
                  kind: NxButtonKind.ghost,
                  height: 32,
                  onPressed: _busy ? null : _finish),
          ],
        ),
      ],
    );
  }

  bool get _signedIn =>
      bind.mainGetOptionSync(key: 'custom-rendezvous-server').isNotEmpty &&
      gFFI.userModel.isLogin;

  /// "请别人协助": a code already copied goes straight to the question.
  Future<void> _getHelp() async {
    final code = await nxClipboardCode();
    if (code != null) {
      await _offerCode(code);
    } else {
      _go(_Step.assist);
    }
  }

  bool _offering = false;

  /// The same question as on the home page, then hand over and go home.
  Future<void> _offerCode(NxAssistCode code) async {
    if (_offering) return;
    _offering = true;
    final zh = nxIsChinese();
    try {
      nxSeenCode(code);
      final String question, detail;
      try {
        (question, detail) = await nxCodeQuestion(code, zh, _lanIps);
      } on NxApiException catch (e) {
        showToast(nxAssistT(zh, 'guest.failed', [e.message]));
        return;
      }
      if (!mounted) return;
      final ok = await showDialog<bool>(
          context: context,
          builder: (_) =>
              NxConfirmCode(zh: zh, question: question, detail: detail));
      if (ok != true || !mounted) return;
      if (code.isLan) {
        connect(context, code.bestIp(_lanIps),
            password: code.password.isEmpty ? null : code.password);
      } else {
        // The home page joins the helper's server without asking again.
        NxAssist.approved = code.link;
        NxAssist.pending.value = code.link;
      }
      await _finish();
    } finally {
      _offering = false;
    }
  }

  Future<void> _pasteCode() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final code = NxAssistCode.parse(data?.text ?? '');
    if (code == null) {
      showToast(nxAssistT(nxIsChinese(), 'get.none'));
      return;
    }
    await _offerCode(code);
  }

  Future<void> _copyCode() async {
    final zh = nxIsChinese();
    try {
      final text = await nxMyAssistText(signedIn: _signedIn, zh: zh);
      if (text == null) {
        showToast(nxAssistT(zh, 'get.noip'));
        return;
      }
      await Clipboard.setData(ClipboardData(text: text));
      showToast(nxAssistT(zh, 'get.copied'));
    } catch (e) {
      showToast('$e');
    }
  }

  Widget _assist(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context, nxT('assist_title'), nxT('assist_subtitle')),
        NxGetHelp(
          zh: nxIsChinese(),
          lanOnly: !_signedIn,
          onPaste: _pasteCode,
          onCopy: _copyCode,
        ),
        _gap(24),
        _buttons([NxButton(label: nxT('ob_done'), onPressed: _finish)]),
      ],
    );
  }
}

class _OptionTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  const _OptionTile(
      {required this.icon,
      required this.title,
      required this.description,
      required this.onTap});

  @override
  State<_OptionTile> createState() => _OptionTileState();
}

class _OptionTileState extends State<_OptionTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          label: widget.title,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 132,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _hover ? c.muted : c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                      color: c.soft, borderRadius: BorderRadius.circular(9)),
                  child: Icon(widget.icon, size: 19, color: c.fg),
                ),
                const SizedBox(height: 12),
                Text(widget.title,
                    style: nxText(context, size: 15, weight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(widget.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        nxText(context, size: 13, color: c.muted, height: 1.4)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
