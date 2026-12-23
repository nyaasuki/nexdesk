// The less common options, grouped under the section they belong to. Upstream
// keeps these on its own settings page (desktop_setting_page.dart), which
// nexdesk no longer opens; the option keys, conditions and dialogs are
// upstream's. When merging a new RustDesk version, check that page for new
// options and add them here.

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/audio_input.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/common/widgets/setting_widgets.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart'
    show setPasswordDialog;
import 'package:flutter_hbb/desktop/pages/desktop_keyboard_shortcuts_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart'
    show changeSocks5Proxy, shouldShowKeyboardModeSetting;
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart'
    show EdgeThicknessControl;
import 'package:flutter_hbb/mobile/widgets/dialog.dart' show showServerSettings;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/printer_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/shortcut_model.dart';
import 'package:url_launcher/url_launcher.dart';

import '../strings.dart';
import '../theme.dart';
import 'more_strings.dart';
import 'settings_page.dart';
import 'settings_parts.dart';

class NxMoreSettings extends StatefulWidget {
  final NxSettingsSection section;
  const NxMoreSettings({super.key, required this.section});

  static bool get hasPrinting =>
      isWindows &&
      !bind.isDisableSettings() &&
      bind.mainGetBuildinOption(key: kOptionHideRemotePrinterSetting) != 'Y';

  @override
  State<NxMoreSettings> createState() => _NxMoreSettingsState();
}

class _NxMoreSettingsState extends State<NxMoreSettings> {
  /// As upstream: once installed, security and network options need admin
  /// rights or the PIN.
  bool _locked = bind.mainIsInstalled();

  String t(String key) => nxMoreT(nxIsChinese(), key);

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    gFFI.serverModel.addListener(_refresh);
  }

  @override
  void dispose() {
    gFFI.serverModel.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final groups = switch (widget.section) {
      NxSettingsSection.general => _general(),
      NxSettingsSection.access => _access(),
      NxSettingsSection.view => _view(),
      NxSettingsSection.network => _network(),
      NxSettingsSection.print => _print(),
      NxSettingsSection.account => const <Widget>[],
      NxSettingsSection.about => _about(),
    };
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: groups);
  }

  // ------------------------------------------------------------- general

  List<Widget> _general() {
    final monitorButton =
        mainGetLocalBoolOptionSync(kOptionAllowMonitorSwitchMainToolbar);
    final shortcuts = ShortcutModel.isEnabled();
    return [
      NxGroup(t('window'), [
        _local('confirmClose', kOptionEnableConfirmClosingTabs),
        _local('tabs', kOptionOpenNewConnInTabs),
        _local('dock', kOptionAllowMultiEdgeToolbarDock,
            after: (_) => reloadAllWindows()),
        _local('monitorButton', kOptionAllowMonitorSwitchMainToolbar,
            after: (on) async {
          if (!on) {
            await mainSetLocalBoolOption(
                kOptionAllowMonitorSwitchMinToolbar, false);
          }
          reloadAllWindows();
        }),
        if (monitorButton)
          _local('monitorButton.min', kOptionAllowMonitorSwitchMinToolbar,
              sub: true, after: (_) => reloadAllWindows()),
      ]),
      NxGroup(t('keys'), [
        NxRow(t('keys.on'),
            trailing: NxSwitch(
                value: shortcuts,
                onChanged: (v) async {
                  await ShortcutModel.setEnabled(v);
                  _refresh();
                })),
        if (shortcuts) ...[
          NxRow(t('keys.pass'),
              note: t('keys.pass.note'),
              sub: true,
              trailing: NxSwitch(
                  value: ShortcutModel.isPassThrough(),
                  onChanged: (v) async {
                    await ShortcutModel.setPassThrough(v);
                    _refresh();
                  })),
          NxRow(t('keys.edit'),
              sub: true,
              trailing: _button(
                  'change',
                  () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const DesktopKeyboardShortcutsPage())))),
        ],
      ]),
      _recording(),
      NxGroup(t('perf'), [
        if (bind.mainHasHwcodec() || bind.mainHasVram())
          _server('hwcodec', kOptionEnableHwcodec, after: (on) {
            if (on) bind.mainCheckHwcodec();
          }),
        _server('abr', kOptionEnableAbr),
        NxRow(t('texture'),
            note: t('render.note'),
            enabled: !isOptionFixed(kOptionTextureRender),
            trailing: NxSwitch(
                value: bind.mainGetUseTextureRender(),
                onChanged: (v) async {
                  await bind.mainSetLocalOption(
                      key: kOptionTextureRender, value: v ? 'Y' : 'N');
                  _refresh();
                })),
        if (isWindows) _local('d3d', kOptionD3DRender, note: t('render.note')),
        if (isWindows) _server('directx', kOptionDirectxCapture),
        if (isLinux) _server('software', kOptionAllowAlwaysSoftwareRender),
      ]),
      NxGroup(t('other'), [
        if (isWindows)
          _local('unicode', kOptionAllowUnicodeInput, note: t('unicode.note')),
        _local('syncClip', kOptionAllowSyncClipboardBetweenSessions),
        _local('awakeOut', kOptionKeepAwakeDuringOutgoingSessions),
      ]),
    ];
  }

  Widget _recording() {
    final userDir = bind.mainVideoSaveDirectory(root: false);
    final incomingDir = isWindows && bind.mainIsInstalled()
        ? bind.mainVideoSaveDirectory(root: true)
        : '';
    void open(String dir) {
      if (Directory(dir).existsSync()) launchUrl(Uri.file(dir));
    }

    return NxGroup(t('record'), [
      _server('record.in', kOptionAllowAutoRecordIncoming),
      _local('record.out', kOptionAllowAutoRecordOutgoing),
      if (incomingDir.isNotEmpty)
        NxRow(t('record.dirIn'),
            note: incomingDir,
            trailing: _button('open', () => open(incomingDir))),
      NxRow(t(incomingDir.isEmpty ? 'record.dir' : 'record.dirOut'),
          note: userDir,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            _button('open', () => open(userDir)),
            const SizedBox(width: 8),
            if (!isOptionFixed(kOptionVideoSaveDirectory))
              _button('change', () async {
                final dir = await FilePicker.platform.getDirectoryPath(
                    initialDirectory:
                        Directory(userDir).existsSync() ? userDir : null);
                if (dir == null) return;
                await bind.mainSetLocalOption(
                    key: kOptionVideoSaveDirectory, value: dir);
                _refresh();
              }),
          ])),
    ]);
  }

  // -------------------------------------------------------------- access

  List<Widget> _access() {
    final model = gFFI.serverModel;
    final byPassword = model.approveMode != 'click';
    final oneTime = model.verificationMethod != kUsePermanentPassword;
    return [
      if (_locked) _unlock(),
      NxGroup(t('approve'), [
        _choice(
          'approve.how',
          value: const ['password', 'click'].contains(model.approveMode)
              ? model.approveMode
              : defaultOptionApproveMode,
          items: [
            (defaultOptionApproveMode, t('approve.both')),
            ('password', t('approve.password')),
            ('click', t('approve.click')),
          ],
          enabled: !_locked && !isOptionFixed(kOptionApproveMode),
          onPick: (v) => model.setApproveMode(v),
        ),
        if (byPassword) ...[
          _choice(
            'method',
            value: model.verificationMethod,
            items: [
              (kUseBothPasswords, t('method.both')),
              (kUseTemporaryPassword, t('method.temporary')),
              (kUsePermanentPassword, t('method.permanent')),
            ],
            enabled: !_locked,
            onPick: _setMethod,
          ),
          if (oneTime) ...[
            _choice(
              'otp.length',
              value: model.temporaryPasswordLength,
              items: [
                for (final n in const ['6', '8', '10']) (n, n)
              ],
              enabled: !_locked,
              onPick: (v) async {
                await model.setTemporaryPasswordLength(v);
                await model.updatePasswordModel();
              },
            ),
            NxRow(t('otp.numeric'),
                enabled: !_locked &&
                    !isOptionFixed(kOptionAllowNumericOneTimePassword),
                trailing: NxSwitch(
                    value: model.allowNumericOneTimePassword,
                    onChanged: (_) =>
                        model.switchAllowNumericOneTimePassword())),
          ],
        ],
        if (option2bool(kOptionDirectServer,
            bind.mainGetOptionSync(key: kOptionDirectServer)))
          _number('direct.port', kOptionDirectAccessPort, hint: '21118'),
        _server('lan', 'enable-lan-discovery', guarded: true),
      ]),
      _permissions(),
      NxGroup(t('safety'), [
        ..._twoFactor(),
        NxRow(t('ipList'),
            note: t('ipList.note'),
            enabled: !_locked && !isOptionFixed(kOptionWhitelist),
            trailing: _button(whitelistNotEmpty() ? 'change' : 'set',
                () => changeWhiteList(callback: _refresh))),
        NxRow(t('idList'),
            note: t('idList.note'),
            enabled: !_locked && !isOptionFixed(kOptionIdWhitelist),
            trailing: _button(idWhitelistNotEmpty() ? 'change' : 'set',
                () => changeIdWhiteList(callback: _refresh))),
        _server('idle', kOptionAllowAutoDisconnect, guarded: true),
        if (mainGetBoolOptionSync(kOptionAllowAutoDisconnect))
          _number('idle.after', kOptionAutoDisconnectTimeout,
              hint: '10', unit: t('minutes'), sub: true),
        if (bind.mainIsInstalled())
          _server('onlyOpen', 'allow-only-conn-window-open', guarded: true),
        if (bind.mainIsInstalled() && !isUnlockPinDisabled())
          NxRow(t('pin'),
              note: t('pin.note'),
              enabled: !_locked,
              trailing: _button(
                  bind.mainGetUnlockPin().isEmpty ? 'set' : 'change',
                  () => changeUnlockPinDialog(
                      bind.mainGetUnlockPin(), _refresh))),
        if (!isChangeIdDisabled())
          NxRow(t('changeId'),
              enabled: !_locked && model.connectStatus > 0,
              trailing: _button('change', changeIdDialog)),
      ]),
      NxGroup(t('whileConnected'), [
        _server('awakeIn', kOptionKeepAwakeDuringIncomingSessions,
            guarded: true),
        _Later<bool>(
          load: bind.mainSupportRemoveWallpaper,
          builder: (ok) => ok
              ? _server('wallpaper', kOptionAllowRemoveWallpaper)
              : const SizedBox.shrink(),
        ),
        if (isWindows && bind.mainIsInstalled())
          NxRow(t('rdp'),
              enabled: !_locked,
              trailing: NxSwitch(
                  value: bind.mainIsShareRdp(),
                  onChanged: (v) async {
                    await bind.mainSetShareRdp(enable: v);
                    _refresh();
                  })),
        AudioInput(
          isCm: false,
          isVoiceCall: false,
          builder: (devices, current, setDevice) => _choice(
            'audioIn',
            value: current,
            items: [for (final d in devices) (d, d)],
            onPick: (v) async => setDevice(v),
          ),
        ),
      ]),
    ];
  }

  Future<void> _setMethod(String v) async {
    final model = gFFI.serverModel;
    Future<void> apply() async {
      await model.setVerificationMethod(v);
      await model.updatePasswordModel();
    }

    if (v == kUsePermanentPassword &&
        !isChangePermanentPasswordDisabled() &&
        await bind.mainGetCommon(key: 'permanent-password-set') != 'true') {
      setPasswordDialog(notEmptyCallback: apply);
      return;
    }
    await apply();
  }

  Widget _permissions() {
    final mode = bind.mainGetOptionSync(key: kOptionAccessMode);
    final all = mode == 'full'
        ? true
        : mode == 'view'
            ? false
            : null;
    Widget perm(String key, String option) =>
        _server(key, option, guarded: true, forced: all);
    return NxGroup(t('perm'), [
      _choice(
        'perm.mode',
        value: all == null ? defaultOptionAccessMode : mode,
        items: [
          (defaultOptionAccessMode, t('perm.custom')),
          ('full', t('perm.full')),
          ('view', t('perm.view')),
        ],
        enabled: !_locked && !isOptionFixed(kOptionAccessMode),
        onPick: (v) => bind.mainSetOption(key: kOptionAccessMode, value: v),
      ),
      perm('perm.keyboard', kOptionEnableKeyboard),
      perm('perm.clipboard', kOptionEnableClipboard),
      perm('perm.files', kOptionEnableFileTransfer),
      perm('perm.audio', kOptionEnableAudio),
      perm('perm.camera', kOptionEnableCamera),
      perm('perm.terminal', kOptionEnableTerminal),
      perm('perm.tunnel', kOptionEnableTunnel),
      perm('perm.restart', kOptionEnableRemoteRestart),
      perm('perm.record', kOptionEnableRecordSession),
      if (isWindows) perm('perm.block', kOptionEnableBlockInput),
      if (isWindows) perm('perm.printer', kOptionEnableRemotePrinter),
      if (bind.mainSupportedPrivacyModeImpls() != '[]')
        perm('perm.privacy', kOptionEnablePrivacyMode),
      perm('perm.config', kOptionAllowRemoteConfigModification),
    ]);
  }

  List<Widget> _twoFactor() {
    final has = bind.mainHasValid2FaSync();
    final bot = bind.mainHasValidBotSync();
    final trusted = mainGetBoolOptionSync(kOptionEnableTrustedDevices);
    return [
      NxRow(t('2fa'),
          note: t('2fa.note'),
          enabled: !_locked,
          trailing: NxSwitch(
              value: has,
              onChanged: (v) => v
                  ? change2fa(callback: _refresh)
                  : CommonConfirmDialog(
                      gFFI.dialogManager,
                      translate('cancel-2fa-confirm-tip'),
                      () => change2fa(callback: _refresh)))),
      if (has) ...[
        NxRow(t('2fa.bot'),
            sub: true,
            enabled: !_locked,
            trailing: NxSwitch(
                value: bot,
                onChanged: (v) => v
                    ? changeBot(callback: _refresh)
                    : CommonConfirmDialog(
                        gFFI.dialogManager,
                        translate('cancel-bot-confirm-tip'),
                        () => changeBot(callback: _refresh)))),
        _server('2fa.trust', kOptionEnableTrustedDevices,
            guarded: true, sub: true),
        if (trusted) ...[
          _choice(
            '2fa.days',
            sub: true,
            value: const ['1', '7', '30', '90', '0'].contains(
                    bind.mainGetOptionSync(key: kOptionTrustedDeviceExpiration))
                ? bind.mainGetOptionSync(key: kOptionTrustedDeviceExpiration)
                : '90',
            items: [
              for (final d in const ['1', '7', '30', '90'])
                (d, '$d ${t('days')}'),
              ('0', t('forever')),
            ],
            enabled: !_locked && !isOptionFixed(kOptionTrustedDeviceExpiration),
            onPick: (v) => bind.mainSetOption(
                key: kOptionTrustedDeviceExpiration, value: v),
          ),
          NxRow(t('2fa.devices'),
              sub: true,
              enabled: !_locked,
              trailing: _button('manage', manageTrustedDeviceDialog)),
        ],
      ],
    ];
  }

  // ---------------------------------------------------------------- view

  List<Widget> _view() {
    final custom = _default(kOptionImageQuality) == kRemoteImageQualityCustom;
    final scroll = _default(kOptionScrollStyle);
    final quality =
        double.tryParse(_default('custom_image_quality')) ?? kDefaultQuality;
    final fps = double.tryParse(_default('custom-fps')) ?? kDefaultFps;
    return [
      NxGroup(t('screen'), [
        if (custom) ...[
          NxRow(t('quality.percent'),
              trailing: NxSlider(
                  value: quality,
                  min: kMinQuality,
                  max: kMaxMoreQuality,
                  unit: '%',
                  onChanged: (v) =>
                      _setDefault('custom_image_quality', '${v.round()}'))),
          NxRow(t('quality.fps'),
              trailing: NxSlider(
                  value: fps,
                  min: kMinFps,
                  max: kMaxFps,
                  onChanged: (v) => _setDefault('custom-fps', '${v.round()}'))),
        ],
        _defaultChoice('scale', kOptionViewStyle, [
          (kRemoteViewStyleAdaptive, t('scale.fit')),
          (kRemoteViewStyleOriginal, t('scale.original')),
        ]),
        _defaultChoice('scroll', kOptionScrollStyle, [
          (kRemoteScrollStyleAuto, t('scroll.auto')),
          (kRemoteScrollStyleBar, t('scroll.bar')),
          (kRemoteScrollStyleEdge, t('scroll.edge')),
        ]),
        if (scroll == kRemoteScrollStyleEdge)
          NxRow(t('scroll.width'),
              sub: true,
              trailing: NxSlider(
                  value: double.tryParse(
                          _default(kOptionEdgeScrollEdgeThickness)) ??
                      100,
                  min: EdgeThicknessControl.kMin,
                  max: EdgeThicknessControl.kMax,
                  unit: 'px',
                  onChanged: (v) => _setDefault(
                      kOptionEdgeScrollEdgeThickness, '${v.round()}'))),
        _defaultChoice('codec', kOptionCodecPreference, _codecs()),
        for (final k in _screenToggles)
          if (_upstreamToggles.contains(k.$2)) _defaultToggle(k.$1, k.$2),
      ]),
      NxGroup(t('input'), [
        if (shouldShowKeyboardModeSetting())
          _defaultChoice('keyboard', kOptionKeyboardMode, [
            (kKeyMapMode, t('keyboard.map')),
            (kKeyTranslateMode, t('keyboard.translate')),
            (kKeyLegacyMode, t('keyboard.legacy')),
          ]),
        NxRow(t('trackpad'),
            trailing: NxSlider(
                value: (int.tryParse(_default(kKeyTrackpadSpeed)) ??
                        kDefaultTrackpadSpeed)
                    .toDouble(),
                min: kMinTrackpadSpeed.toDouble(),
                max: kMaxTrackpadSpeed.toDouble(),
                unit: '%',
                onChanged: (v) =>
                    _setDefault(kKeyTrackpadSpeed, '${v.round()}'))),
        for (final k in _inputToggles)
          if (_upstreamToggles.contains(k.$2)) _defaultToggle(k.$1, k.$2),
      ]),
      NxGroup(t('session'), [
        for (final k in _sessionToggles)
          if (_upstreamToggles.contains(k.$2)) _defaultToggle(k.$1, k.$2),
        ..._privacyImpl(),
      ]),
    ];
  }

  late final _upstreamToggles = {
    for (final e in otherDefaultSettings()) e.$2,
  };

  static const _screenToggles = [
    ('follow', kOptionFollowRemoteCursor),
    ('followWindow', kOptionFollowRemoteWindow),
    ('zoomCursor', kOptionZoomCursor),
    ('i444', kOptionI444),
    ('monitor', kOptionShowQualityMonitor),
    ('windows', kKeyShowDisplaysAsIndividualWindows),
    ('allDisplays', kKeyUseAllMyDisplaysForTheRemoteSession),
    ('monitorsBar', kKeyShowMonitorsToolbar),
    ('collapse', kOptionCollapseToolbar),
  ];
  static const _inputToggles = [
    ('wheel', kKeyReverseMouseWheel),
    ('buttons', kOptionSwapLeftRightMouse),
    ('viewOnly', kOptionViewOnly),
  ];
  static const _sessionToggles = [
    ('noClip', kOptionDisableClipboard),
    ('copyFiles', kOptionEnableFileCopyPaste),
    ('lockAfter', kOptionLockAfterSessionEnd),
    ('privacy', kOptionPrivacyMode),
    ('termKeep', kOptionTerminalPersistent),
    ('termClip', kOptionAllowTerminalClipboardWrite),
  ];

  List<(String, String)> _codecs() {
    final out = [
      ('auto', t('codec.auto')),
      ('vp8', 'VP8'),
      ('vp9', 'VP9'),
      ('av1', 'AV1'),
    ];
    try {
      final hw = jsonDecode(bind.mainSupportedHwdecodings()) as Map;
      if (hw['h264'] == true) out.add(('h264', 'H264'));
      if (hw['h265'] == true) out.add(('h265', 'H265'));
    } catch (e) {
      debugPrint('failed to parse supported hwdecodings: $e');
    }
    return out;
  }

  List<Widget> _privacyImpl() {
    List impls;
    try {
      impls = jsonDecode(bind.mainSupportedPrivacyModeImpls()) as List;
    } catch (e) {
      debugPrint('failed to parse privacy mode impls: $e');
      return [];
    }
    if (impls.length < 2) return [];
    const key = 'privacy-mode-impl-key';
    var value = bind.mainGetOptionSync(key: key);
    if (value.isEmpty) value = bind.mainDefaultPrivacyModeImpl();
    return [
      _choice(
        'privacy.impl',
        value: value,
        items: [
          for (final i in impls)
            ((i as List)[0] as String, translate(i[1] as String))
        ],
        onPick: (v) => bind.mainSetOption(key: key, value: v),
      ),
    ];
  }

  // ------------------------------------------------------------- network

  List<Widget> _network() {
    bool hidden(String key) => bind.mainGetBuildinOption(key: key) == 'Y';
    return [
      if (_locked) _unlock(),
      NxGroup(t('server'), [
        if (!hidden(kOptionHideServerSetting))
          NxRow(t('server.manual'),
              note: t('server.manual.note'),
              enabled: !_locked,
              trailing: _button('change',
                  () => showServerSettings(gFFI.dialogManager, setState))),
        if (!hidden(kOptionHideProxySetting))
          NxRow(t('proxy'),
              enabled: !_locked, trailing: _button('set', changeSocks5Proxy)),
        if (!hidden(kOptionHideWebSocketSetting))
          _server('websocket', kOptionAllowWebSocket,
              note: t('websocket.note'), guarded: true),
        _server('insecureTls', kOptionAllowInsecureTLSFallback,
            note: t('insecureTls.note'), guarded: true),
        NxRow(t('noUdp'),
            enabled: !_locked && !isOptionFixed(kOptionDisableUdp),
            trailing: NxSwitch(
                value: bind.mainGetOptionSync(key: kOptionDisableUdp) == 'Y',
                onChanged: (v) async {
                  await bind.mainSetOption(
                      key: kOptionDisableUdp, value: v ? 'Y' : 'N');
                  _refresh();
                })),
      ]),
      NxGroup(t('p2p'), [
        _local('p2p.tcp', kOptionEnableTcpPunch),
        _local('p2p.udp', kOptionEnableUdpPunch),
        _local('p2p.ipv6', kOptionEnableIpv6Punch),
        _local('p2p.webrtc', kOptionEnableWebrtc),
        if (mainGetLocalBoolOptionSync(kOptionEnableWebrtc))
          NxRow(t('p2p.wait'),
              sub: true,
              enabled: !isOptionFixed(kOptionRelayFallbackDelay),
              trailing: NxNumberBox(
                  value:
                      bind.mainGetLocalOption(key: kOptionRelayFallbackDelay),
                  hint: '2.5',
                  unit: t('seconds'),
                  allow: RegExp(r'^([0-9]|[1-9][0-9])(\.[0-9]?)?$'),
                  onSaved: (v) async {
                    if (v.isNotEmpty && (double.tryParse(v) ?? 0) == 0) return;
                    await bind.mainSetLocalOption(
                        key: kOptionRelayFallbackDelay, value: v);
                  })),
        _local('p2p.mux', kOptionEnablePortForwardMux),
      ]),
    ];
  }

  // --------------------------------------------------------------- print

  List<Widget> _print() {
    final options = PrinterOptions.load();
    final dismiss = options.action == kValuePrinterIncomingJobDismiss;
    return [
      NxGroup(t('print.in'), [
        _choice(
          'print.action',
          value: options.action,
          items: [
            (kValuePrinterIncomingJobDismiss, t('print.dismiss')),
            (kValuePrinterIncomingJobDefault, t('print.default')),
            (kValuePrinterIncomingJobSelected, t('print.selected')),
          ],
          onPick: (v) => bind.mainSetLocalOption(
              key: kKeyPrinterIncomingJobAction, value: v),
        ),
        if (options.printerNames.isNotEmpty &&
            options.action == kValuePrinterIncomingJobSelected)
          _choice(
            'print.which',
            sub: true,
            value: options.printerName,
            items: [for (final n in options.printerNames) (n, n)],
            onPick: (v) =>
                bind.mainSetLocalOption(key: kKeyPrinterSelected, value: v),
          ),
        if (!dismiss) _local('print.auto', kKeyPrinterAllowAutoPrint),
      ]),
      NxGroup(t('print.out'), [_printerDriver()]),
    ];
  }

  String _printerError = '';

  Widget _printerDriver() {
    if (bind.mainGetCommonSync(key: 'is-support-printer-driver') != 'true') {
      return NxRow(t('printer'), note: t('printer.os'));
    }
    if (!bind.mainIsInstalled()) {
      return NxRow(t('printer'), note: t('printer.needInstall'));
    }
    if (bind.mainGetCommonSync(key: 'is-printer-installed') == 'true') {
      return NxRow(t('printer'), note: t('printer.ready'));
    }
    return NxRow(t('printer'),
        note: _printerError.isEmpty ? t('printer.none') : _printerError,
        trailing: _button('install', () {
          platformFFI.registerEventHandler(
              'install-printer-res', 'install-printer-res', (evt) async {
            _printerError = evt['success'] == true ? '' : '${evt['msg'] ?? ''}';
            _refresh();
          }, replace: true);
          bind.mainSetCommon(key: 'install-printer', value: '');
        }));
  }

  // --------------------------------------------------------------- about

  List<Widget> _about() {
    final c = NxColors.of(context);
    Widget value(String s) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: SelectableText(s,
              textAlign: TextAlign.right,
              style: nxText(context, size: 13, color: c.muted, mono: true)),
        );
    return [
      _Later<(String, String)>(
        load: () async =>
            (await bind.mainGetBuildDate(), await bind.mainGetFingerprint()),
        builder: (v) => NxGroup(t('build'), [
          NxRow(t('build.date'), trailing: value(v.$1)),
          NxRow(t('build.fingerprint'), trailing: value(v.$2)),
          NxRow(t('source'),
              note: 'github.com/nyaasuki/nexdesk',
              trailing: _button(
                  'open',
                  () => launchUrl(
                      Uri.parse('https://github.com/nyaasuki/nexdesk')))),
          NxRow(t('copyright'),
              note: 'Copyright © nexdesk contributors\n'
                  'Copyright © Purslane Tech Pte. Ltd. (RustDesk)'),
        ]),
      ),
    ];
  }

  // --------------------------------------------------------------- parts

  Widget _button(String key, VoidCallback onTap) => NxButton(
      label: t(key), kind: NxButtonKind.outline, height: 34, onPressed: onTap);

  Widget _unlock() => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: NxCard(
          padding: EdgeInsets.zero,
          child: NxRow(t('locked'),
              trailing: NxButton(
                  label: t('unlock'),
                  height: 34,
                  onPressed: () async {
                    void done() => setState(() => _locked = false);
                    final pin = bind.mainGetUnlockPin();
                    if (pin.isNotEmpty && !isUnlockPinDisabled()) {
                      checkUnlockPinDialog(pin, done);
                    } else if (await callMainCheckSuperUserPermission()) {
                      done();
                    }
                  })),
        ),
      );

  /// A switch for a main (service) option. [guarded]: needs unlocking.
  Widget _server(String label, String key,
          {String? note,
          bool guarded = false,
          bool sub = false,
          bool? forced,
          void Function(bool)? after}) =>
      NxRow(t(label),
          note: note,
          sub: sub,
          enabled:
              !(guarded && _locked) && forced == null && !isOptionFixed(key),
          trailing: NxSwitch(
              value: forced ?? mainGetBoolOptionSync(key),
              onChanged: (v) async {
                try {
                  await mainSetBoolOption(key, v);
                } catch (e) {
                  showToast('$e');
                }
                after?.call(v);
                _refresh();
              }));

  /// A switch for an option of this app only.
  Widget _local(String label, String key,
          {String? note, bool sub = false, void Function(bool)? after}) =>
      NxRow(t(label),
          note: note,
          sub: sub,
          enabled: !isOptionFixed(key),
          trailing: NxSwitch(
              value: mainGetLocalBoolOptionSync(key),
              onChanged: (v) async {
                await mainSetLocalBoolOption(key, v);
                after?.call(v);
                _refresh();
              }));

  Widget _number(String label, String key,
          {required String hint, String unit = '', bool sub = false}) =>
      NxRow(t(label),
          sub: sub,
          enabled: !_locked && !isOptionFixed(key),
          trailing: NxNumberBox(
              value: bind.mainGetOptionSync(key: key),
              hint: hint,
              unit: unit,
              allow: RegExp(
                  r'^([0-9]|[1-9]\d|[1-9]\d{2}|[1-9]\d{3}|[1-5]\d{4}|6[0-4]\d{3}|65[0-4]\d{2}|655[0-2]\d|6553[0-5])$'),
              onSaved: (v) => bind.mainSetOption(key: key, value: v)));

  Widget _choice(String label,
      {required String value,
      required List<(String, String)> items,
      required Future<void> Function(String) onPick,
      bool enabled = true,
      bool sub = false}) {
    var shown = value;
    for (final i in items) {
      if (i.$1 == value) shown = i.$2;
    }
    return NxRow(t(label),
        sub: sub,
        enabled: enabled,
        trailing: NxPick<String>(
            label: shown,
            items: items,
            onPick: (v) async {
              await onPick(v);
              _refresh();
            }));
  }

  String _default(String key) => bind.mainGetUserDefaultOption(key: key);

  Future<void> _setDefault(String key, String value) async {
    await bind.mainSetUserDefaultOption(key: key, value: value);
    _refresh();
  }

  Widget _defaultChoice(
          String label, String key, List<(String, String)> items) =>
      _choice(label,
          value: _default(key),
          items: items,
          enabled: !isOptionFixed(key),
          onPick: (v) => _setDefault(key, v));

  Widget _defaultToggle(String label, String key) => NxRow(t(label),
      enabled: !isOtherDefaultSettingReadOnly(key),
      trailing: NxSwitch(
          value: getOtherDefaultSettingOption(key) == 'Y',
          onChanged: (v) async {
            await setOtherDefaultSettingOption(
                key,
                v
                    ? 'Y'
                    : (key == kOptionEnableFileCopyPaste
                        ? 'N'
                        : defaultOptionNo));
            _refresh();
          }));
}

/// Loads once and builds when the value is there.
class _Later<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(T) builder;
  const _Later({super.key, required this.load, required this.builder});

  @override
  State<_Later<T>> createState() => _LaterState<T>();
}

class _LaterState<T> extends State<_Later<T>> {
  late final _future = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (_, s) =>
            s.hasData ? widget.builder(s.data as T) : const SizedBox.shrink(),
      );
}
