import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/install_directory_confirmation.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:path/path.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:window_manager/window_manager.dart';

import '../../nexdesk/settings/settings_parts.dart';
import '../../nexdesk/strings.dart';
import '../../nexdesk/theme.dart';

class InstallPage extends StatefulWidget {
  const InstallPage({Key? key}) : super(key: key);

  @override
  State<InstallPage> createState() => _InstallPageState();
}

class _InstallPageState extends State<InstallPage> {
  final tabController = DesktopTabController(tabType: DesktopTabType.main);

  _InstallPageState() {
    Get.put<DesktopTabController>(tabController);
    const label = "install";
    tabController.add(TabInfo(
        key: label,
        label: label,
        closable: false,
        page: _InstallPageBody(
          key: const ValueKey(label),
        )));
  }

  @override
  void dispose() {
    super.dispose();
    Get.delete<DesktopTabController>();
  }

  @override
  Widget build(BuildContext context) {
    return DragToResizeArea(
      resizeEdgeSize: stateGlobal.resizeEdgeSize.value,
      enableResizeEdges: windowManagerEnableResizeEdges,
      child: Container(
        child: Scaffold(
            backgroundColor: Theme.of(context).colorScheme.background,
            body: DesktopTab(controller: tabController, showLogo: false)),
      ),
    );
  }
}

class _InstallPageBody extends StatefulWidget {
  const _InstallPageBody({Key? key}) : super(key: key);

  @override
  State<_InstallPageBody> createState() => _InstallPageBodyState();
}

class _InstallPageBodyState extends State<_InstallPageBody>
    with WindowListener {
  static const _printerStatusTimeout = Duration(seconds: 5);

  late final TextEditingController controller;
  final RxBool startmenu = true.obs;
  final RxBool desktopicon = true.obs;
  final RxBool printer = false.obs;
  final RxBool showProgress = false.obs;
  final RxBool btnEnabled = true.obs;
  final RxBool cancelEnabled = true.obs;

  _InstallPageBodyState() {
    controller = TextEditingController(text: bind.installInstallPath());
    final installOptions = jsonDecode(bind.installInstallOptions());
    startmenu.value = installOptions['STARTMENUSHORTCUTS'] != '0';
    desktopicon.value = installOptions['DESKTOPSHORTCUTS'] != '0';
    printer.value = installOptions['PRINTER'] == '1';
  }

  Future<void> _loadPrinterStatus() async {
    btnEnabled.value = false;
    showProgress.value = true;
    try {
      final status = await bind
          .mainGetCommon(key: 'is-printer-installed')
          .timeout(_printerStatusTimeout);
      printer.value = status == 'true';
      if (status != 'true' && status != 'false') {
        debugPrint('Failed to check printer installation status: $status');
      }
    } catch (e) {
      printer.value = false;
      debugPrint('Failed to check printer installation status: $e');
    } finally {
      showProgress.value = false;
      btnEnabled.value = true;
    }
  }

  @override
  void initState() {
    windowManager.addListener(this);
    super.initState();
    if (printer.value) {
      _loadPrinterStatus();
    }
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowClose() {
    gFFI.close();
    super.onWindowClose();
    windowManager.setPreventClose(false);
    windowManager.close();
  }

  Widget _option(RxBool option, String label) => Obx(() => NxRow(label,
      enabled: btnEnabled.value,
      trailing: NxSwitch(
          value: option.value, onChanged: (v) => option.value = v)));

  @override
  Widget build(BuildContext context) {
    final c = NxColors.of(context);
    return Scaffold(
        backgroundColor: c.bg,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nxT('install.title', [appName]),
                      style:
                          nxText(context, size: 22, weight: FontWeight.w600)),
                  const SizedBox(height: 22),
                  NxGroup(nxT('install.where'), [
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: controller,
                      builder: (context, value, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
                            child: Row(children: [
                              Expanded(
                                child: SelectableText(value.text,
                                    style: nxText(context,
                                        size: 13, mono: true)),
                              ),
                              const SizedBox(width: 12),
                              Obx(() => NxButton(
                                  label: nxT('install.change'),
                                  kind: NxButtonKind.outline,
                                  onPressed: btnEnabled.value
                                      ? selectInstallPath
                                      : null)),
                            ]),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: InstallDirectoryWarning(
                                directoryPath: value.text),
                          ),
                        ],
                      ),
                    ),
                  ]),
                  NxGroup(nxT('install.options'), [
                    _option(startmenu, nxT('install.startMenu')),
                    _option(desktopicon, nxT('install.desktop')),
                    _option(printer, nxT('install.printer', [appName])),
                  ]),
                  // NOT use Offstage to wrap LinearProgressIndicator
                  Obx(() => SizedBox(
                      height: 4,
                      child: showProgress.value
                          ? const LinearProgressIndicator()
                          : null)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(4),
                            onTap: () => launchUrlString(
                                'https://github.com/nyaasuki/nexdesk/blob/main/LICENSE'),
                            child: Text(nxT('install.license'),
                                style: nxText(context,
                                    size: 12.5, color: c.muted)),
                          ),
                        ),
                      ),
                      Obx(() => NxButton(
                          label: translate('Cancel'),
                          kind: NxButtonKind.outline,
                          onPressed: cancelEnabled.value
                              ? () => windowManager.close()
                              : null)),
                      if (!bind.installShowRunWithoutInstall())
                        Obx(() => NxButton(
                            label: nxT('install.run'),
                            kind: NxButtonKind.outline,
                            onPressed: btnEnabled.value
                                ? () => bind.installRunWithoutInstall()
                                : null)).marginOnly(left: 10),
                      const SizedBox(width: 10),
                      Obx(() => NxButton(
                          label: nxT('install.go'),
                          onPressed: btnEnabled.value ? install : null)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ));
  }

  Future<void> install() async {
    if (!btnEnabled.value) return;
    final installPath = controller.text;
    do_install() {
      btnEnabled.value = false;
      cancelEnabled.value = false;
      showProgress.value = true;
      String args = '';
      if (startmenu.value) args += ' startmenu';
      if (desktopicon.value) args += ' desktopicon';
      if (printer.value) args += ' printer';
      bind.installInstallMe(options: args, path: installPath);
    }

    btnEnabled.value = false;
    try {
      final confirmed =
          await confirmInstallDirectory(this.context, targetPath: installPath);
      if (!mounted || !confirmed) return;
      do_install();
    } finally {
      if (mounted && !showProgress.value) btnEnabled.value = true;
    }
  }

  void selectInstallPath() async {
    String? install_path = await FilePicker.platform
        .getDirectoryPath(initialDirectory: controller.text);
    if (install_path != null) {
      controller.text = join(install_path, await bind.mainGetAppName());
    }
  }
}
