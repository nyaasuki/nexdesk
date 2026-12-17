import 'package:flutter/material.dart';
import 'package:flutter_hbb/nexdesk/home/admin_page.dart';
import 'package:flutter_hbb/nexdesk/home/home_strings.dart';
import 'package:flutter_hbb/nexdesk/home/home_view.dart';
import 'package:flutter_test/flutter_test.dart';

NxDevice _d(String id, String name, NxStatus s,
        {bool self = false, NxPlatform p = NxPlatform.windows}) =>
    NxDevice(
        id: id,
        name: name,
        os: 'Windows 11',
        platform: p,
        status: s,
        isSelf: self,
        meta: '2 天前在线');

final sample = NxHomeData(
  groups: [
    NxGroup(
        id: 'a',
        name: 'home.example.com',
        role: '主服务器',
        primary: true,
        isServer: true,
        canManage: true,
        devices: [
          _d('1', '书房台式机', NxStatus.online, self: true),
          _d('2', 'MacBook Air', NxStatus.busy, p: NxPlatform.macos),
          _d('3', 'NAS', NxStatus.abnormal, p: NxPlatform.linux),
          _d('4', '旧笔记本', NxStatus.offline),
        ]),
    const NxGroup(
        id: 'lan',
        name: '附近的设备',
        role: '',
        emptyText: '还没有发现附近的设备',
        emptyAction: '重新查找'),
  ],
  recent: [_d('2', 'MacBook Air', NxStatus.busy, p: NxPlatform.macos)],
  avatarText: '岛',
  accountLabel: 'dao',
  isAdmin: true,
);

final noServer = NxHomeData(
  groups: [
    NxGroup(
        id: 'local',
        name: '本机',
        role: '',
        devices: [_d('1', '本机', NxStatus.online, self: true)]),
    sample.groups.last,
  ],
  recent: const [],
  avatarText: '',
  accountLabel: '未登录',
  isAdmin: false,
);

Future<List<String>> _pump(WidgetTester tester, ThemeData theme,
    {List<String>? connected, NxHomeData? data}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = connected ?? <String>[];
  await tester.pumpWidget(MaterialApp(
    theme: theme,
    home: NxHomeView(
      data: data ?? sample,
      text: nxHomeText(true),
      on: NxHomeCallbacks(
        onConnect: (d) => calls.add(d.id),
        onFileTransfer: (_) {},
        onMore: (_, __) {},
        onSearchSubmit: (_) {},
        onToggleTheme: () {},
        onAssist: () {},
        onAdmin: () {},
        onSettings: () {},
        onAdd: (_) {},
        onHelp: () {},
        onAccount: (_) {},
        onManage: (_) {},
      ),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 300));
  return calls;
}

void main() {
  for (final (name, theme) in [
    ('light', ThemeData(brightness: Brightness.light)),
    ('dark', ThemeData(brightness: Brightness.dark)),
  ]) {
    testWidgets('home shows status of each device ($name)', (tester) async {
      await _pump(tester, theme);
      expect(tester.takeException(), isNull);
      expect(find.text('在线 · 本机'), findsOneWidget);
      expect(find.text('异常'), findsOneWidget);
      expect(find.text('离线'), findsWidgets);
      expect(find.text('还没有发现附近的设备'), findsOneWidget);
    });
  }

  testWidgets('server filter lists servers only', (tester) async {
    await _pump(tester, ThemeData());
    expect(find.text('服务器'), findsOneWidget);
    await tester.tap(find.text('服务器'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('home.example.com'), findsWidgets);
    expect(find.text('附近的设备'), findsOneWidget); // group title only
  });

  testWidgets('no server: no server filter, default avatar', (tester) async {
    await _pump(tester, ThemeData(), data: noServer);
    expect(tester.takeException(), isNull);
    expect(find.text('服务器'), findsNothing);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.textContaining('分组'), findsNothing);
  });

  testWidgets('admin page lists accounts from the server', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: NxAdminPage(
          zh: true,
          host: 'home.example.com',
          myName: 'dao',
          onSignedOut: () {},
          toast: (_) {},
          call: (method, path, [body]) async {
            calls.add('$method $path');
            return {
              'users': [
                {'id': 1, 'name': 'dao', 'status': 1, 'is_admin': true},
                {'id': 2, 'name': 'mom', 'status': 0, 'is_admin': false},
              ]
            };
          },
        ),
      ),
    ));
    await tester.pump();
    expect(calls, ['GET /users']);
    expect(find.text('mom'), findsOneWidget);
    expect(find.text('已停用'), findsOneWidget);
    // The signed-in admin cannot change their own account from this list.
    expect(find.byIcon(Icons.more_horiz), findsOneWidget);
  });

  testWidgets('admin guests and server tabs', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: NxAdminPage(
          zh: true,
          host: 'home.example.com',
          myName: 'dao',
          onSignedOut: () {},
          toast: (_) {},
          call: (method, path, [body]) async {
            calls.add('$method $path');
            return switch (path) {
              '/guests' => {
                  'guests': [
                    {
                      'id': '123456789',
                      'kind': 'once',
                      'hostname': 'MOM-PC',
                      'platform': 'windows',
                      'expires_at': now + 3600,
                      'owner': 'dao',
                      'owner_name': '岛风',
                      'status': 'online',
                    }
                  ]
                },
              '/server' => {
                  'version': '1.1.16',
                  'url': 'https://home.example.com',
                  'key': 'KEY123',
                  'users': 4,
                  'devices': 9,
                  'always_relay': true,
                  'allow_anonymous': false,
                  'release_repo': 'nyaasuki/nexdesk',
                },
              _ => {'users': []},
            };
          },
        ),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('在线访客'));
    await tester.pump();
    await tester.pump();
    expect(calls, contains('GET /guests'));
    expect(find.textContaining('MOM-PC'), findsOneWidget);
    expect(find.text('岛风 的协助码 · 还剩 1 小时'), findsOneWidget);
    await tester.tap(find.text('服务器设置'));
    await tester.pump();
    await tester.pump();
    expect(calls, contains('GET /server'));
    expect(find.text('4 个账号，9 台设备'), findsOneWidget);
    expect(find.text('KEY123'), findsOneWidget);
  });
}
