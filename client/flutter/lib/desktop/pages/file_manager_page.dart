import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/desktop/widgets/dragable_divider.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/desktop/widgets/list_search_action_listener.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:get/get.dart';
import 'package:flutter_hbb/web/dummy.dart'
    if (dart.library.html) 'package:flutter_hbb/web/web_unique.dart';

import '../../consts.dart';
import '../../common.dart';
import '../../nexdesk/session/file_pane.dart';
import '../../nexdesk/session/file_transfer_ui.dart';
import '../../nexdesk/session/session_ui.dart' show nxPeerName;
import '../../nexdesk/strings.dart' show nxIsChinese, nxT;
import '../../nexdesk/theme.dart';
import '../../models/model.dart';
import '../../models/platform_model.dart';

/// status of location bar
enum LocationStatus {
  /// normal bread crumb bar
  bread,

  /// show path text field
  pathLocation,

  /// show file search bar text field
  fileSearchBar
}

/// The status of currently focused scope of the mouse
enum MouseFocusScope {
  /// Mouse is in local field.
  local,

  /// Mouse is in remote field.
  remote,

  /// Mouse is not in local field, remote neither.
  none
}

class FileManagerPage extends StatefulWidget {
  FileManagerPage(
      {Key? key,
      required this.id,
      required this.password,
      this.loginMethod = '',
      required this.isSharedPassword,
      this.tabController,
      this.connToken,
      this.forceRelay})
      : super(key: key);
  final String id;
  final String? password;
  final String loginMethod;
  final bool? isSharedPassword;
  final bool? forceRelay;
  final String? connToken;
  final DesktopTabController? tabController;
  final SimpleWrapper<State<FileManagerPage>?> _lastState = SimpleWrapper(null);

  FFI get ffi => (_lastState.value! as _FileManagerPageState)._ffi;

  @override
  State<StatefulWidget> createState() {
    final state = _FileManagerPageState();
    _lastState.value = state;
    return state;
  }
}

class _FileManagerPageState extends State<FileManagerPage>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  final _mouseFocusScope = Rx<MouseFocusScope>(MouseFocusScope.none);

  final _dropMaskVisible = false.obs; // TODO impl drop mask
  final _overlayKeyState = OverlayKeyState();
  final _uniqueKey = UniqueKey();

  late FFI _ffi;

  FileModel get model => _ffi.fileModel;
  JobController get jobController => model.jobController;

  @override
  void initState() {
    super.initState();
    _ffi = FFI(null);
    _ffi.start(widget.id,
        isFileTransfer: true,
        password: widget.password,
        loginMethod: widget.loginMethod,
        isSharedPassword: widget.isSharedPassword,
        connToken: widget.connToken,
        forceRelay: widget.forceRelay);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ffi.dialogManager
          .showLoading(translate('Connecting...'), onCancel: closeConnection);
    });
    Get.put<FFI>(_ffi, tag: 'ft_${widget.id}');
    WakelockManager.enable(_uniqueKey);
    if (isWeb) {
      _ffi.ffiModel.updateEventListener(_ffi.sessionId, widget.id);
    }
    debugPrint("File manager page init success with id ${widget.id}");
    _ffi.dialogManager.setOverlayState(_overlayKeyState);
    // Call onSelected in post frame callback, since we cannot guarantee that the callback will not call setState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.tabController?.onSelected?.call(widget.id);
    });
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    model.close().whenComplete(() {
      _ffi.close();
      _ffi.dialogManager.dismissAll();
      WakelockManager.disable(_uniqueKey);
      Get.delete<FFI>(tag: 'ft_${widget.id}');
    });
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      jobController.jobTable.refresh();
    }
  }

  Widget willPopScope(Widget child) {
    if (isWeb) {
      return WillPopScope(
        onWillPop: () async {
          clientClose(_ffi.sessionId, _ffi);
          return false;
        },
        child: child,
      );
    } else {
      return child;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Overlay(key: _overlayKeyState.key, initialEntries: [
      OverlayEntry(builder: (_) {
        return willPopScope(Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          // nexdesk: header, the two lists with arrows between them, and
          // the transfers along the bottom (upstream: lists + status column).
          body: Column(children: [
            if (!isWeb)
              NxFilesHeader(
                  zh: nxIsChinese(),
                  name: nxPeerName(widget.id),
                  onOpenRemote: () => connect(context, widget.id)),
            Expanded(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      if (!isWeb)
                        Flexible(
                            flex: 3,
                            child: dropArea(FileManagerView(
                                model.localController,
                                _ffi,
                                _mouseFocusScope))),
                      if (!isWeb)
                        Obx(() => NxTransferArrows(
                              zh: nxIsChinese(),
                              canSend: SelectedItems.valid(
                                  model.localController.selectedItems.items),
                              canFetch: SelectedItems.valid(
                                  model.remoteController.selectedItems.items),
                              onSend: () => _nxSend(model.localController),
                              onFetch: () => _nxSend(model.remoteController),
                            )),
                      Flexible(
                          flex: 3,
                          child: dropArea(FileManagerView(
                              model.remoteController, _ffi, _mouseFocusScope))),
                    ],
                  )),
            ),
            Obx(() => NxTransferPanel(
                  zh: nxIsChinese(),
                  jobs: jobController.jobTable.map(_nxTransfer).toList(),
                  onRemove: (index, job) {
                    jobController.jobTable.removeAt(index);
                    jobController.cancelJob(job.id);
                  },
                  onResume: (job) => jobController.resumeJob(job.id),
                )),
          ]),
        ));
      })
    ]);
  }

  static NxTransfer _nxTransfer(JobProgress j) => NxTransfer(
        id: j.id,
        name: j.jobName,
        fetch: j.isRemoteToLocal,
        delete: j.type == JobType.deleteDir || j.type == JobType.deleteFile,
        state: switch (j.state) {
          JobState.inProgress => NxTransferState.running,
          JobState.paused => NxTransferState.paused,
          JobState.done => NxTransferState.done,
          JobState.error => NxTransferState.error,
          _ => NxTransferState.other,
        },
        total: j.totalSize,
        done: j.finishedSize,
        speed: j.recvJobRes ? j.speed : 0,
        status: j.getStatus(),
      );

  void _nxSend(FileController controller) {
    final items = controller.selectedItems;
    if (!SelectedItems.valid(items.items)) return;
    controller.sendFiles(items, controller.getOtherSideDirectoryData());
    items.clear();
  }

  Widget dropArea(FileManagerView fileView) {
    return DropTarget(
        onDragDone: (detail) =>
            handleDragDone(detail, fileView.controller.isLocal),
        onDragEntered: (enter) {
          _dropMaskVisible.value = true;
        },
        onDragExited: (exit) {
          _dropMaskVisible.value = false;
        },
        child: fileView);
  }

  void handleDragDone(DropDoneDetails details, bool isLocal) {
    if (isLocal) {
      // ignore local
      return;
    }
    final items = SelectedItems(isLocal: false);
    for (var file in details.files) {
      final f = File(file.path);
      items.add(Entry()
        ..path = file.path
        ..name = file.name
        ..size = FileSystemEntity.isDirectorySync(f.path) ? 0 : f.lengthSync());
    }
    final otherSideData = model.localController.directoryData();
    model.remoteController.sendFiles(items, otherSideData);
  }
}

class FileManagerView extends StatefulWidget {
  final FileController controller;
  final FFI _ffi;
  final Rx<MouseFocusScope> _mouseFocusScope;

  FileManagerView(this.controller, this._ffi, this._mouseFocusScope);

  @override
  State<StatefulWidget> createState() => _FileManagerViewState();
}

class _FileManagerViewState extends State<FileManagerView> {
  final _locationStatus = LocationStatus.bread.obs;
  final _locationNode = FocusNode();
  final _locationText = TextEditingController();
  final _locationBarKey = GlobalKey();
  final _searchText = "".obs;
  final _breadCrumbScroller = ScrollController();
  final _keyboardNode = FocusNode();
  final _listSearchBuffer = TimeoutStringBuffer();
  final _modifiedColWidth = 128.0.obs;
  final _sizeColWidth = 72.0.obs;
  final _fileListScrollController = ScrollController();

  /// [_lastClickTime], [_lastClickEntry] help to handle double click
  var _lastClickTime =
      DateTime.now().millisecondsSinceEpoch - bind.getDoubleClickTime() - 1000;
  Entry? _lastClickEntry;

  FileController get controller => widget.controller;
  bool get isLocal => widget.controller.isLocal;
  FFI get _ffi => widget._ffi;
  SelectedItems get selectedItems => controller.selectedItems;

  @override
  void initState() {
    super.initState();
    // register location listener
    _locationNode.addListener(onLocationFocusChanged);
    controller.directory.listen((e) => breadCrumbScrollToEnd());
  }

  @override
  void dispose() {
    _locationNode.removeListener(onLocationFocusChanged);
    _locationNode.dispose();
    _locationText.dispose();
    _keyboardNode.dispose();
    _breadCrumbScroller.dispose();
    _fileListScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() => NxFilePane(
          title: isLocal ? nxT('files.local') : nxPeerName(_ffi.id),
          leading: [
            NxPaneButton(Icons.arrow_back, translate('Back'), onTap: () {
              selectedItems.clear();
              controller.goBack();
            }),
            NxPaneButton(Icons.arrow_upward, translate('Parent directory'),
                onTap: () {
              selectedItems.clear();
              controller.goToParentDirectory();
            }),
          ],
          path: _pathBar(),
          actions: _paneActions(),
          child: MouseRegion(
            onEnter: (evt) {
              widget._mouseFocusScope.value =
                  isLocal ? MouseFocusScope.local : MouseFocusScope.remote;
              _keyboardNode.requestFocus();
            },
            onExit: (evt) =>
                widget._mouseFocusScope.value = MouseFocusScope.none,
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: _onFileListKeyEvent,
              child: _buildFileList(context, _fileListScrollController),
            ),
          ),
        ));
  }

  void onLocationFocusChanged() {
    debugPrint("focus changed on local");
    if (_locationNode.hasFocus) {
      // ignore
    } else {
      // lost focus, change to bread
      if (_locationStatus.value != LocationStatus.fileSearchBar) {
        _locationStatus.value = LocationStatus.bread;
      }
    }
  }

  Widget _pathBar() {
    if (_locationStatus.value != LocationStatus.bread) {
      return buildPathLocation();
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _editLocation(
          LocationStatus.pathLocation, controller.directory.value.path),
      child: SizedBox(height: 28, child: buildBread()),
    );
  }

  void _editLocation(LocationStatus status, String text) {
    _locationText.value = TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: text.length));
    _locationStatus.value = status;
    Future.delayed(Duration.zero, _locationNode.requestFocus);
  }

  List<Widget> _paneActions() => [
        if (_locationStatus.value == LocationStatus.bread)
          NxPaneButton(Icons.search, translate('Search'),
              onTap: () => _editLocation(
                  LocationStatus.fileSearchBar, _searchText.value))
        else
          NxPaneButton(Icons.close, translate('Clear'), onTap: () {
            if (_locationStatus.value == LocationStatus.fileSearchBar) {
              onSearchText("", isLocal);
            }
            _locationStatus.value = LocationStatus.bread;
          }),
        NxPaneButton(Icons.refresh, translate('Refresh File'),
            onTap: controller.refresh),
        if (SelectedItems.valid(selectedItems.items))
          NxPaneButton(Icons.delete_outline, translate('Delete'),
              onTap: _deleteSelected),
        NxPaneButton(Icons.more_horiz, translate('More'), onTapDown: (d) {
          nxShowMenu(context, d.globalPosition, [
            NxMenuItem(nxT('files.newFolder'),
                icon: Icons.create_new_folder_outlined, onTap: _createFolder),
            NxMenuItem(translate('Home'),
                icon: Icons.home_outlined, onTap: controller.goToHomeDirectory),
            if (isWeb && isLocal) ...[
              NxMenuItem(translate('Upload files'),
                  icon: Icons.upload_file_outlined,
                  onTap: () => webselectFiles(is_folder: false)),
              NxMenuItem(translate('Upload folder'),
                  icon: Icons.drive_folder_upload_outlined,
                  onTap: () => webselectFiles(is_folder: true)),
            ],
            NxMenuItem(translate('Select All'),
                divided: true,
                onTap: () => selectedItems
                    .selectAll(controller.directory.value.entries)),
            NxMenuItem(translate('Unselect All'), onTap: selectedItems.clear),
            NxMenuItem(translate('Show Hidden Files'),
                divided: true,
                checked: controller.options.value.showHidden,
                onTap: controller.toggleShowHidden),
          ]);
        }),
      ];

  Future<void> _deleteSelected() async {
    await controller.removeAction(selectedItems);
    selectedItems.clear();
  }

  void _createFolder() {
    final name = TextEditingController();
    String? errorText;
    _ffi.dialogManager.show((setState, close, context) {
      name.addListener(() {
        if (errorText != null) {
          setState(() {
            errorText = null;
          });
        }
      });
      submit() {
        if (name.value.text.isNotEmpty) {
          if (!PathUtil.validName(
              name.value.text, controller.options.value.isWindows)) {
            setState(() {
              errorText = translate("Invalid folder name");
            });
            return;
          }
          controller.createDir(PathUtil.join(
            controller.directory.value.path,
            name.value.text,
            controller.options.value.isWindows,
          ));
          close();
        }
      }

      cancel() => close(false);
      return CustomAlertDialog(
        title: Text(nxT('files.newFolder')),
        content: TextFormField(
          decoration: InputDecoration(
            labelText: nxT('files.folderName'),
            errorText: errorText,
          ),
          controller: name,
          autofocus: true,
        ).workaroundFreezeLinuxMint(),
        actions: [
          dialogButton("Cancel", onPressed: cancel, isOutline: true),
          dialogButton("Ok", onPressed: submit),
        ],
        onSubmit: submit,
        onCancel: cancel,
      );
    });
  }

  Widget _buildFileList(
      BuildContext context, ScrollController scrollController) {
    final fd = controller.directory.value;
    final entries = fd.entries;
    Rx<Entry?> rightClickEntry = Rx(null);

    return ListSearchActionListener(
      node: _keyboardNode,
      buffer: _listSearchBuffer,
      onNext: (buffer) {
        debugPrint("searching next for $buffer");
        assert(buffer.length == 1);
        assert(selectedItems.items.length <= 1);
        var skipCount = 0;
        if (selectedItems.items.isNotEmpty) {
          final index = entries.indexOf(selectedItems.items.first);
          if (index < 0) {
            return;
          }
          skipCount = index + 1;
        }
        var searchResult = entries
            .skip(skipCount)
            .where((element) => element.name.toLowerCase().startsWith(buffer));
        if (searchResult.isEmpty) {
          // cannot find next, lets restart search from head
          debugPrint("restart search from head");
          searchResult = entries.where(
              (element) => element.name.toLowerCase().startsWith(buffer));
        }
        if (searchResult.isEmpty) {
          selectedItems.clear();
          return;
        }
        _jumpToEntry(isLocal, searchResult.first, scrollController,
            kDesktopFileTransferRowHeight);
      },
      onSearch: (buffer) {
        debugPrint("searching for $buffer");
        final selectedEntries = selectedItems;
        final searchResult = entries
            .where((element) => element.name.toLowerCase().startsWith(buffer));
        selectedEntries.clear();
        if (searchResult.isEmpty) {
          selectedItems.clear();
          return;
        }
        _jumpToEntry(isLocal, searchResult.first, scrollController,
            kDesktopFileTransferRowHeight);
      },
      child: Obx(() {
        final entries = controller.directory.value.entries;
        final filteredEntries = _searchText.isNotEmpty
            ? entries.where((element) {
                return element.name.contains(_searchText.value);
              }).toList(growable: false)
            : entries;
        // Keep rows lazy so large directories only build visible list items.
        final rows = filteredEntries.map((entry) {
          final sizeStr =
              entry.isFile ? readableFileSize(entry.size.toDouble()) : "";
          final time = entry.lastModified().toString();
          final lastModifiedStr =
              entry.isDrive || time.length < 16 ? "" : time.substring(0, 16);
          onTap() {
            _keyboardNode.requestFocus();
            final items = selectedItems;
            // handle double click
            if (_checkDoubleClick(entry)) {
              controller.openDirectory(entry.path);
              items.clear();
              return;
            }
            _onSelectedChanged(items, filteredEntries, entry, isLocal);
          }

          onSecondaryTap(Offset at) {
            final items = [
              if (!entry.isFile)
                NxMenuItem(nxT('files.open'), onTap: () {
                  controller.openDirectory(entry.path);
                  selectedItems.clear();
                }),
              if (!entry.isDrive &&
                  versionCmp(_ffi.ffiModel.pi.version, "1.3.0") >= 0)
                NxMenuItem(translate("Rename"),
                    onTap: () => controller.renameAction(entry, isLocal)),
              if (!entry.isDrive)
                NxMenuItem(translate("Delete"), danger: true, onTap: () {
                  if (!selectedItems.items.contains(entry)) {
                    selectedItems.clear();
                    selectedItems.add(entry);
                  }
                  _deleteSelected();
                }),
            ];
            rightClickEntry.value = entry;
            nxShowMenu(context, at, items)
                .whenComplete(() => rightClickEntry.value = null);
          }

          return (double sizeWidth, double timeWidth) => Obx(() => NxFileRow(
                key: ValueKey(entry.name),
                kind: entry.isDrive
                    ? NxFileKind.drive
                    : entry.isFile
                        ? NxFileKind.file
                        : NxFileKind.folder,
                name: entry.name.nonBreaking,
                size: sizeStr,
                time: lastModifiedStr,
                sizeWidth: sizeWidth,
                timeWidth: timeWidth,
                height: kDesktopFileTransferRowHeight,
                selected: selectedItems.items.contains(entry),
                marked: rightClickEntry.value == entry,
                onTap: onTap,
                onMenu: onSecondaryTap,
              ));
        });

        return LayoutBuilder(
          builder: (context, box) => Obx(() {
            final w = nxFileColumns(
                box.maxWidth, _sizeColWidth.value, _modifiedColWidth.value);
            return Column(
              children: [
                _buildFileBrowserHeader(context, w.size, w.time),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    itemExtent: kDesktopFileTransferRowHeight,
                    itemBuilder: (context, index) =>
                        rows.elementAt(index)(w.size, w.time),
                    itemCount: rows.length,
                  ),
                ),
              ],
            );
          }),
        );
      }),
    );
  }

  onSearchText(String searchText, bool isLocal) {
    selectedItems.clear();
    _searchText.value = searchText;
  }

  void _jumpToEntry(bool isLocal, Entry entry,
      ScrollController scrollController, double rowHeight) {
    final entries = controller.directory.value.entries;
    final index = entries.indexOf(entry);
    if (index == -1) {
      debugPrint("entry is not valid: ${entry.path}");
    }
    final selectedEntries = selectedItems;
    final searchResult = entries.where((element) => element == entry);
    selectedEntries.clear();
    if (searchResult.isEmpty) {
      return;
    }
    final offset = min(
        max(scrollController.position.minScrollExtent,
            entries.indexOf(searchResult.first) * rowHeight),
        scrollController.position.maxScrollExtent);
    scrollController.jumpTo(offset);
    selectedEntries.add(searchResult.first);
    debugPrint("focused on ${searchResult.first.name}");
  }

  KeyEventResult _onFileListKeyEvent(FocusNode node, KeyEvent event) {
    // A focused child such as a sort header keeps its default keys, e.g.
    // Enter to sort.
    if (!_keyboardNode.hasPrimaryFocus) return KeyEventResult.ignored;
    for (final binding in _fileListKeyBindings().entries) {
      if (binding.key.accepts(event, HardwareKeyboard.instance)) {
        binding.value();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Map<ShortcutActivator, VoidCallback> _fileListKeyBindings() {
    int all() => controller.directory.value.entries.length;
    return {
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          _moveSelectionByKey(-1, false),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          _moveSelectionByKey(1, false),
      const SingleActivator(LogicalKeyboardKey.arrowUp, shift: true): () =>
          _moveSelectionByKey(-1, true),
      const SingleActivator(LogicalKeyboardKey.arrowDown, shift: true): () =>
          _moveSelectionByKey(1, true),
      // Unhandled, they would move keyboard focus to the other pane.
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () {},
      const SingleActivator(LogicalKeyboardKey.arrowRight): () {},
      const SingleActivator(LogicalKeyboardKey.pageUp): () =>
          _moveSelectionByKey(_pageDelta(false), false),
      const SingleActivator(LogicalKeyboardKey.pageDown): () =>
          _moveSelectionByKey(_pageDelta(true), false),
      const SingleActivator(LogicalKeyboardKey.home): () =>
          _moveSelectionByKey(-all(), false),
      const SingleActivator(LogicalKeyboardKey.end): () =>
          _moveSelectionByKey(all(), false),
      const SingleActivator(LogicalKeyboardKey.pageUp, shift: true): () =>
          _moveSelectionByKey(_pageDelta(false), true),
      const SingleActivator(LogicalKeyboardKey.pageDown, shift: true): () =>
          _moveSelectionByKey(_pageDelta(true), true),
      const SingleActivator(LogicalKeyboardKey.home, shift: true): () =>
          _moveSelectionByKey(-all(), true),
      const SingleActivator(LogicalKeyboardKey.end, shift: true): () =>
          _moveSelectionByKey(all(), true),
      const SingleActivator(LogicalKeyboardKey.enter): _openSelectedDirectory,
      const SingleActivator(LogicalKeyboardKey.numpadEnter):
          _openSelectedDirectory,
    };
  }

  void _openSelectedDirectory() {
    final items = selectedItems.items;
    if (items.length != 1 || items.first.isFile) return;
    controller.openDirectory(items.first.path);
    selectedItems.clear();
  }

  List<Entry> _filteredEntries() {
    final entries = controller.directory.value.entries;
    return _searchText.isNotEmpty
        ? entries.where((element) {
            return element.name.contains(_searchText.value);
          }).toList(growable: false)
        : entries;
  }

  int _pageDelta(bool down) {
    final entries = _filteredEntries();
    final items = selectedItems.items;
    final index = items.isEmpty ? -1 : entries.indexOf(items.last);
    final position = _fileListScrollController.position;
    final first = (position.pixels / kDesktopFileTransferRowHeight).ceil();
    final last = ((position.pixels + position.viewportDimension) /
                kDesktopFileTransferRowHeight)
            .floor() -
        1;
    return pageDelta(
        index >= 0 ? index : (down ? -1 : entries.length), first, last, down);
  }

  void _moveSelectionByKey(int delta, bool extend) {
    final filteredEntries = _filteredEntries();
    final selection =
        navigateSelection(filteredEntries, selectedItems.items, delta, extend);
    if (selection.isEmpty) return;
    selectedItems.items.assignAll(selection.where((e) => !e.isDrive));
    final position = _fileListScrollController.position;
    final top =
        filteredEntries.indexOf(selection.last) * kDesktopFileTransferRowHeight;
    final bottom = top + kDesktopFileTransferRowHeight;
    if (top < position.pixels) {
      _fileListScrollController.jumpTo(top);
    } else if (bottom > position.pixels + position.viewportDimension) {
      _fileListScrollController.jumpTo(bottom - position.viewportDimension);
    }
  }

  void _onSelectedChanged(SelectedItems selectedItems, List<Entry> entries,
      Entry entry, bool isLocal) {
    final isCtrlDown = RawKeyboard.instance.keysPressed
            .contains(LogicalKeyboardKey.controlLeft) ||
        RawKeyboard.instance.keysPressed
            .contains(LogicalKeyboardKey.controlRight);
    final isShiftDown = RawKeyboard.instance.keysPressed
            .contains(LogicalKeyboardKey.shiftLeft) ||
        RawKeyboard.instance.keysPressed
            .contains(LogicalKeyboardKey.shiftRight);
    if (isCtrlDown) {
      if (selectedItems.items.contains(entry)) {
        selectedItems.remove(entry);
      } else {
        selectedItems.add(entry);
      }
    } else if (isShiftDown) {
      final List<int> indexGroup = [];
      for (var selected in selectedItems.items) {
        indexGroup.add(entries.indexOf(selected));
      }
      indexGroup.add(entries.indexOf(entry));
      indexGroup.removeWhere((e) => e == -1);
      final maxIndex = indexGroup.reduce(max);
      final minIndex = indexGroup.reduce(min);
      selectedItems.clear();
      entries
          .getRange(minIndex, maxIndex + 1)
          .forEach((e) => selectedItems.add(e));
    } else {
      selectedItems.clear();
      selectedItems.add(entry);
    }
    setState(() {});
  }

  bool _checkDoubleClick(Entry entry) {
    final current = DateTime.now().millisecondsSinceEpoch;
    final elapsed = current - _lastClickTime;
    _lastClickTime = current;
    if (_lastClickEntry == entry) {
      if (elapsed < bind.getDoubleClickTime()) {
        return true;
      }
    } else {
      _lastClickEntry = entry;
    }
    return false;
  }

  Widget _buildFileBrowserHeader(
      BuildContext context, double sizeWidth, double timeWidth) {
    final c = NxColors.of(context);
    Widget line(void Function(double dx) onMove) => DraggableDivider(
          axis: Axis.vertical,
          color: c.border,
          padding: const EdgeInsets.symmetric(
              horizontal: (kNxFileColumnGap - 1) / 2, vertical: 9),
          onPointerMove: onMove,
        );
    return Container(
      height: kNxFileHeaderHeight,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      color: c.soft,
      child: Row(children: [
        _headerCell(SortBy.name, nxT('files.name')),
        line((dx) => _sizeColWidth.value = (sizeWidth - dx).clamp(40.0, 400.0)),
        _headerCell(SortBy.size, nxT('files.size'),
            width: sizeWidth, right: true),
        line((dx) {
          _sizeColWidth.value = (sizeWidth + dx).clamp(40.0, 400.0);
          _modifiedColWidth.value = (timeWidth - dx).clamp(40.0, 400.0);
        }),
        _headerCell(SortBy.modified, nxT('files.modified'), width: timeWidth),
      ]),
    );
  }

  Widget _headerCell(SortBy sortBy, String label,
      {double? width, bool right = false}) {
    final active = controller.sortBy.value == sortBy;
    return NxFileHeaderCell(
      label: label,
      width: width,
      right: right,
      ascending: active ? controller.sortAscending : null,
      onTap: () => controller.changeSortStyle(sortBy,
          isLocal: isLocal,
          ascending: active ? !controller.sortAscending : true),
    );
  }

  Widget buildBread() {
    final path = controller.directory.value.path;
    final isPeerWindows = controller.options.value.isWindows;
    final atRoot = isPeerWindows && path == '/';
    final parts =
        atRoot ? [translate('This PC')] : PathUtil.split(path, isPeerWindows);
    if (path.isEmpty) return const SizedBox();
    return Row(
      key: _locationBarKey,
      children: [
        Flexible(
          child: NxPathCrumbs(
            parts: parts,
            controller: _breadCrumbScroller,
            onOpen: (index) {
              if (atRoot) {
                controller.openDirectory('/');
                return;
              }
              var target = "";
              for (final part in parts.take(index + 1)) {
                target = PathUtil.join(target, part, isPeerWindows);
              }
              controller.openDirectory(target);
            },
          ),
        ),
        NxPaneButton(Icons.keyboard_arrow_down, nxT('files.goTo'),
            onTap: _showPlaces),
      ],
    );
  }

  /// The root and, on Windows, the drives.
  Future<void> _showPlaces() async {
    final box =
        _locationBarKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final at = box.localToGlobal(Offset(0, box.size.height + 4));
    final isPeerWindows = controller.options.value.isWindows;
    final items = [
      NxMenuItem(isPeerWindows ? translate('This PC') : '/',
          icon: Icons.computer_outlined,
          onTap: () => controller.openDirectory('/')),
    ];
    if (isPeerWindows) {
      final loadingTag =
          isLocal ? null : _ffi.dialogManager.showLoading("Waiting");
      try {
        final fd = await controller.fileFetcher
            .fetchDirectory("/", isLocal, controller.options.value.showHidden);
        for (final (i, entry) in fd.entries.indexed) {
          items.add(NxMenuItem(entry.name,
              icon: Icons.storage_outlined,
              divided: i == 0,
              onTap: () => controller.openDirectory('${entry.name}\\')));
        }
      } catch (e) {
        debugPrint("fetch drives err=$e");
      } finally {
        if (loadingTag != null) _ffi.dialogManager.dismissByTag(loadingTag);
      }
    }
    if (mounted) await nxShowMenu(context, at, items);
  }

  breadCrumbScrollToEnd() {
    Future.delayed(Duration(milliseconds: 200), () {
      if (_breadCrumbScroller.hasClients) {
        _breadCrumbScroller.animateTo(
            _breadCrumbScroller.position.maxScrollExtent,
            duration: Duration(milliseconds: 200),
            curve: Curves.fastLinearToSlowEaseIn);
      }
    });
  }

  Widget buildPathLocation() {
    final c = NxColors.of(context);
    final none = OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: c.border));
    return SizedBox(
      height: 28,
      child: TextField(
        focusNode: _locationNode,
        style: nxText(context, size: 12.5),
        decoration: InputDecoration(
          isDense: true,
          hintText: _locationStatus.value == LocationStatus.fileSearchBar
              ? translate('Search')
              : null,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          border: none,
          enabledBorder: none,
          focusedBorder: none.copyWith(borderSide: BorderSide(color: c.fg)),
        ),
        controller: _locationText,
        onSubmitted: (path) {
          if (_locationStatus.value == LocationStatus.pathLocation) {
            controller.openDirectory(path);
          }
        },
        onChanged: _locationStatus.value == LocationStatus.fileSearchBar
            ? (searchText) => onSearchText(searchText, isLocal)
            : null,
      ).workaroundFreezeLinuxMint(),
    );
  }

  // openDirectory(String path, {bool isLocal = false}) {
  //   model.openDirectory(path, isLocal: isLocal);
  // }
}

/// Selection after a navigation key moves it by [delta] rows. A shift range is
/// returned ordered from its anchor to the moved end, so the first and last
/// items of [selected] stand for those two ends on the next press without
/// separate state.
@visibleForTesting
List<Entry> navigateSelection(
    List<Entry> entries, List<Entry> selected, int delta, bool extend) {
  if (entries.isEmpty) return [];
  final current = selected.isEmpty ? -1 : entries.indexOf(selected.last);
  // With nothing selected, moving down starts above the first row and moving
  // up below the last one, as the Sciter grid did.
  final lead = current >= 0 ? current : (delta > 0 ? -1 : entries.length);
  final next = (lead + delta).clamp(0, entries.length - 1);
  if (!extend || current < 0) return [entries[next]];
  final first = entries.indexOf(selected.first);
  final anchor = first < 0 ? current : first;
  final step = next < anchor ? -1 : 1;
  return [for (var i = anchor; i != next + step; i += step) entries[i]];
}

/// Rows a PageUp/PageDown press moves from [lead] while rows [first]..[last]
/// are fully visible: to that edge first, then a page further, as list views
/// do.
@visibleForTesting
int pageDelta(int lead, int first, int last, bool down) {
  final page = max(1, last - first);
  if (down) return lead < last ? last - lead : page;
  return lead > first ? first - lead : -page;
}

Widget buildWindowsThisPC(BuildContext context, [TextStyle? textStyle]) {
  final color = Theme.of(context).iconTheme.color?.withOpacity(0.7);
  return Row(children: [
    Icon(Icons.computer, size: 20, color: color),
    SizedBox(width: 10),
    Text(translate('This PC'), style: textStyle)
  ]);
}
