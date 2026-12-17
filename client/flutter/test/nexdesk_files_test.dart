import 'package:flutter/material.dart';
import 'package:flutter_hbb/nexdesk/session/file_transfer_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const _mb = 1024 * 1024;
const sampleJobs = [
  NxTransfer(
      id: 1,
      name: '照片备份_2026.zip',
      state: NxTransferState.running,
      total: 1800 * _mb,
      done: 1100 * _mb,
      speed: 12.0 * _mb),
  NxTransfer(
      id: 2,
      name: '打印机安装.exe',
      fetch: true,
      state: NxTransferState.done,
      total: 64 * _mb),
];

void main() {
  testWidgets('transfer panel shows progress and lets you remove',
      (tester) async {
    final removed = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: NxTransferPanel(
          zh: true,
          jobs: sampleJobs,
          onRemove: (i, j) => removed.add(j.id),
          onResume: (_) {},
        ),
      ),
    ));
    expect(find.text('1 个进行中'), findsOneWidget);
    expect(find.textContaining('还剩 58 秒'), findsOneWidget);
    expect(find.text('64.0 MB   完成'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).last);
    expect(removed, [2]);
  });

  testWidgets('arrows only work with a selection', (tester) async {
    var sent = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: NxTransferArrows(
          zh: true,
          canSend: true,
          canFetch: false,
          onSend: () => sent++,
          onFetch: () => sent += 10,
        ),
      ),
    ));
    await tester.tap(find.byIcon(Icons.arrow_forward));
    await tester.tap(find.byIcon(Icons.arrow_back));
    expect(sent, 1);
  });
}
