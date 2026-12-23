import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';

import '../../nexdesk/session/session_ui.dart' show nxPeerName;
import '../../nexdesk/strings.dart';
import '../../nexdesk/theme.dart';

const double _kArrowWidth = 40;
const double _kActionWidth = 96;

class _PortForward {
  int localPort;
  String remoteHost;
  int remotePort;

  _PortForward.fromJson(List<dynamic> json)
      : localPort = json[0] as int,
        remoteHost = json[1] as String,
        remotePort = json[2] as int;
}

class PortForwardPage extends StatefulWidget {
  PortForwardPage({
    Key? key,
    required this.id,
    required this.password,
    this.loginMethod = '',
    required this.tabController,
    required this.isRDP,
    required this.isSharedPassword,
    this.forceRelay,
    this.connToken,
  }) : super(key: key);
  final String id;
  final String? password;
  final String loginMethod;
  final DesktopTabController tabController;
  final bool isRDP;
  final bool? forceRelay;
  final bool? isSharedPassword;
  final String? connToken;
  final SimpleWrapper<State<PortForwardPage>?> _lastState = SimpleWrapper(null);

  FFI get ffi => (_lastState.value! as _PortForwardPageState)._ffi;

  @override
  State<PortForwardPage> createState() {
    final state = _PortForwardPageState();
    _lastState.value = state;
    return state;
  }
}

class _PortForwardPageState extends State<PortForwardPage>
    with AutomaticKeepAliveClientMixin {
  final TextEditingController localPortController = TextEditingController();
  final TextEditingController remoteHostController = TextEditingController();
  final TextEditingController remotePortController = TextEditingController();
  RxList<_PortForward> pfs = RxList.empty(growable: true);
  late FFI _ffi;

  @override
  void initState() {
    super.initState();
    _ffi = FFI(null);
    _ffi.start(widget.id,
        isPortForward: true,
        password: widget.password,
        loginMethod: widget.loginMethod,
        isSharedPassword: widget.isSharedPassword,
        forceRelay: widget.forceRelay,
        connToken: widget.connToken,
        isRdp: widget.isRDP);
    Get.put<FFI>(_ffi, tag: 'pf_${widget.id}');
    debugPrint("Port forward page init success with id ${widget.id}");
    // Call onSelected in post frame callback, since we cannot guarantee that the callback will not call setState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.tabController.onSelected?.call(widget.id);
    });
  }

  @override
  void dispose() {
    _ffi.close();
    _ffi.dialogManager.dismissAll();
    Get.delete<FFI>(tag: 'pf_${widget.id}');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: FutureBuilder(future: () async {
        if (!widget.isRDP) {
          refreshTunnelConfig();
        }
      }(), builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          final c = NxColors.of(context);
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                buildPrompt(context),
                const SizedBox(height: 14),
                Flexible(
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.border)),
                    child:
                        widget.isRDP ? buildRdp(context) : buildTunnel(context),
                  ),
                ),
              ],
            ),
          );
        }
        return const Offstage();
      }),
    );
  }

  buildPrompt(BuildContext context) {
    final c = NxColors.of(context);
    return Obx(() {
      final active = pfs.isNotEmpty || widget.isRDP;
      return Row(children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
              color: active ? NxColors.ok : c.off, shape: BoxShape.circle),
        ),
        const SizedBox(width: 9),
        Flexible(
          child: Text(
              nxT(widget.isRDP ? 'tunnel.rdpTitle' : 'tunnel.title',
                  [nxPeerName(widget.id)]),
              overflow: TextOverflow.ellipsis,
              style: nxText(context, size: 15, weight: FontWeight.w600)),
        ),
        const SizedBox(width: 10),
        if (active)
          Text(nxT('tunnel.keepOpen'),
              style: nxText(context, size: 12.5, color: c.muted)),
      ]);
    });
  }

  Widget _headRow(BuildContext context) {
    final c = NxColors.of(context);
    text(String key) => Expanded(
        child: Text(nxT(key),
            style: nxText(context,
                size: 12, weight: FontWeight.w500, color: c.muted)));
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: c.soft,
      child: Row(children: [
        text('tunnel.localPort'),
        const SizedBox(width: _kArrowWidth),
        text('tunnel.host'),
        const SizedBox(width: 12),
        text('tunnel.port'),
        const SizedBox(width: _kActionWidth),
      ]),
    );
  }

  Widget _row(BuildContext context, List<Widget> cells, {Widget? action}) {
    final c = NxColors.of(context);
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(children: [
        Expanded(child: cells[0]),
        SizedBox(
            width: _kArrowWidth,
            child: Icon(Icons.arrow_forward, size: 16, color: c.muted)),
        Expanded(child: cells[1]),
        const SizedBox(width: 12),
        Expanded(child: cells[2]),
        SizedBox(
            width: _kActionWidth,
            child: Align(alignment: Alignment.centerRight, child: action)),
      ]),
    );
  }

  Widget _value(BuildContext context, String text) => Text(text,
      overflow: TextOverflow.ellipsis,
      style: nxText(context, size: 14, mono: true));

  buildTunnel(BuildContext context) {
    return Obx(() => ListView(
          controller: ScrollController(),
          children: [
            _headRow(context),
            buildTunnelAddRow(context),
            for (final pf in pfs) buildTunnelDataRow(context, pf),
          ],
        ));
  }

  buildTunnelAddRow(BuildContext context) {
    var portInputFormatter = [
      FilteringTextInputFormatter.allow(RegExp(
          r'^([0-9]|[1-9]\d|[1-9]\d{2}|[1-9]\d{3}|[1-5]\d{4}|6[0-4]\d{3}|65[0-4]\d{2}|655[0-2]\d|6553[0-5])$'))
    ];

    return _row(
      context,
      [
        buildTunnelInputCell(context,
            controller: localPortController,
            inputFormatters: portInputFormatter),
        buildTunnelInputCell(context,
            controller: remoteHostController, hint: 'localhost'),
        buildTunnelInputCell(context,
            controller: remotePortController,
            inputFormatters: portInputFormatter),
      ],
      action: NxButton(
        label: nxT('tunnel.add'),
        height: 34,
        onPressed: () async {
          int? localPort = int.tryParse(localPortController.text);
          int? remotePort = int.tryParse(remotePortController.text);
          if (localPort != null &&
              remotePort != null &&
              (remoteHostController.text.isEmpty ||
                  remoteHostController.text.trim().isNotEmpty)) {
            await bind.sessionAddPortForward(
                sessionId: _ffi.sessionId,
                localPort: localPort,
                remoteHost: remoteHostController.text.trim().isEmpty
                    ? 'localhost'
                    : remoteHostController.text.trim(),
                remotePort: remotePort);
            localPortController.clear();
            remoteHostController.clear();
            remotePortController.clear();
            refreshTunnelConfig();
          }
        },
      ),
    );
  }

  buildTunnelInputCell(BuildContext context,
      {required TextEditingController controller,
      List<TextInputFormatter>? inputFormatters,
      String? hint}) {
    return SizedBox(
      height: 34,
      child: TextField(
          controller: controller,
          inputFormatters: inputFormatters,
          style: nxText(context, size: 14, mono: true),
          decoration: InputDecoration(
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            hintText: hint,
          )).workaroundFreezeLinuxMint(),
    );
  }

  Widget buildTunnelDataRow(BuildContext context, _PortForward pf) {
    return _row(
      context,
      [
        _value(context, pf.localPort.toString()),
        _value(context, pf.remoteHost),
        _value(context, pf.remotePort.toString()),
      ],
      action: IconButton(
        tooltip: nxT('tunnel.remove'),
        icon: Icon(Icons.close, size: 18, color: NxColors.of(context).muted),
        onPressed: () async {
          await bind.sessionRemovePortForward(
              sessionId: _ffi.sessionId, localPort: pf.localPort);
          refreshTunnelConfig();
        },
      ),
    );
  }

  void refreshTunnelConfig() async {
    String peer = bind.mainGetPeerSync(id: widget.id);
    Map<String, dynamic> config = jsonDecode(peer);
    List<dynamic> infos = config['port_forwards'] as List;
    List<_PortForward> result = List.empty(growable: true);
    for (var e in infos) {
      result.add(_PortForward.fromJson(e));
    }
    pfs.value = result;
  }

  buildRdp(BuildContext context) {
    return ListView(controller: ScrollController(), children: [
      _headRow(context),
      _row(context, [
        Align(
          alignment: Alignment.centerLeft,
          child: NxButton(
              label: nxT('tunnel.newRdp'),
              height: 34,
              onPressed: () => bind.sessionNewRdp(sessionId: _ffi.sessionId)),
        ),
        _value(context, 'localhost'),
        _value(context, 'RDP'),
      ]),
    ]);
  }

  @override
  bool get wantKeepAlive => true;
}
