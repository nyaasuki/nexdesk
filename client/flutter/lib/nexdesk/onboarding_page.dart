// First-run guide: how will you use nexdesk? Server, being helped, LAN only,
// or skip. Nothing here is required; servers can be added later.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';

import 'server_api.dart';
import 'strings.dart';
import 'theme.dart';

const String kNxOnboarded = 'nx-onboarded';

bool nxNeedsOnboarding() =>
    bind.mainGetLocalOption(key: kNxOnboarded) != 'Y' && !bind.isIncomingOnly();

enum _Step { choose, server, auth, assist, lan }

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

class _NxOnboardingPageState extends State<NxOnboardingPage> {
  _Step _step = _Step.choose;
  final List<_Step> _history = [];

  // server
  final _address = TextEditingController();
  String? _serverError;
  bool _busy = false;
  NxServerInfo? _info;
  bool _insecureAccepted = false;

  // auth
  _AuthMode _mode = _AuthMode.login;
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _password2 = TextEditingController();
  final _displayName = TextEditingController();
  final _code = TextEditingController();
  String? _authError;

  // lan
  final _lanPassword = TextEditingController();
  final _lanPassword2 = TextEditingController();
  String? _lanError;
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
      _lanPassword,
      _lanPassword2
    ]) {
      c.dispose();
    }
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
        _lanError = null;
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
    try {
      final info = await nxProbeServer(_address.text);
      setState(() => _info = info);
      if (!info.needsInsecureWarning) await _useServer();
    } on NxApiException catch (e) {
      setState(() => _serverError = e.message);
    } catch (e) {
      setState(() => _serverError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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

  Future<void> _submitLan() async {
    final p = _lanPassword.text;
    if (p.length < 6) {
      setState(() => _lanError = nxT('lan_password_short'));
      return;
    }
    if (p != _lanPassword2.text) {
      setState(() => _lanError = nxT('auth_password_mismatch'));
      return;
    }
    setState(() {
      _busy = true;
      _lanError = null;
    });
    final ok = await bind.mainSetPermanentPasswordWithResult(password: p);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      setState(() => _lanError = nxT('lan_password_failed'));
      return;
    }
    await _finish();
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
      case _Step.lan:
        return _lan(context);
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
      (Icons.support_agent_outlined, 'ob_assist', () => _go(_Step.assist)),
      (Icons.lan_outlined, 'ob_lan', () => _go(_Step.lan)),
      (Icons.arrow_forward, 'ob_skip', _finish),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context, nxT('ob_title'), nxT('ob_subtitle')),
        LayoutBuilder(builder: (context, box) {
          final twoCols = box.maxWidth > 480;
          final w = twoCols ? (box.maxWidth - 12) / 2 : box.maxWidth;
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

  Widget _assist(BuildContext context) {
    final c = NxColors.of(context);
    final hasServer =
        bind.mainGetOptionSync(key: 'custom-rendezvous-server').isNotEmpty;
    final model = gFFI.serverModel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context, nxT('assist_title'), nxT('assist_subtitle')),
        NxCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              if (hasServer)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: model.serverId,
                  builder: (context, v, _) =>
                      _InfoRow(label: nxT('assist_id'), value: v.text),
                )
              else
                _InfoRow(
                    label: nxT('assist_lan_ip'),
                    value: _lanIps.isEmpty ? '–' : _lanIps.join('  ')),
              Divider(height: 1, color: c.border),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: model.serverPasswd,
                builder: (context, v, _) =>
                    _InfoRow(label: nxT('assist_password'), value: v.text),
              ),
            ],
          ),
        ),
        if (!hasServer) ...[
          _gap(),
          NxNotice(nxT('assist_no_server')),
          _gap(12),
          NxButton(
              label: nxT('assist_add_server'),
              kind: NxButtonKind.outline,
              icon: Icons.dns_outlined,
              onPressed: () => _go(_Step.server)),
        ],
        _gap(24),
        _buttons([NxButton(label: nxT('ob_done'), onPressed: _finish)]),
      ],
    );
  }

  Widget _lan(BuildContext context) {
    final c = NxColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context, nxT('lan_title'), nxT('lan_subtitle')),
        NxField(
            label: nxT('lan_password'),
            controller: _lanPassword,
            obscure: true,
            autofocus: true,
            onSubmitted: (_) => _submitLan()),
        _gap(),
        NxField(
            label: nxT('auth_password_again'),
            controller: _lanPassword2,
            obscure: true,
            error: _lanError,
            onSubmitted: (_) => _submitLan()),
        _gap(),
        Text(
            _lanIps.isEmpty
                ? nxT('lan_no_ip')
                : nxT('lan_your_ips', [_lanIps.join('、')]),
            style: nxText(context, size: 13, color: c.muted)),
        _gap(24),
        _buttons([
          NxButton(
              label: nxT('ob_done'), loading: _busy, onPressed: _submitLan),
        ]),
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

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          SizedBox(
              width: 120,
              child: Text(label,
                  style: nxText(context, size: 13, color: c.muted))),
          Expanded(
            child: SelectableText(value,
                style: nxText(context,
                    size: 16, weight: FontWeight.w600, mono: true)),
          ),
          NxButton(
            label: nxT('assist_copy'),
            kind: NxButtonKind.ghost,
            icon: Icons.copy_rounded,
            height: 30,
            onPressed: value.isEmpty || value == '–'
                ? null
                : () {
                    Clipboard.setData(ClipboardData(text: value));
                    showToast(nxT('assist_copied'));
                  },
          ),
        ],
      ),
    );
  }
}
