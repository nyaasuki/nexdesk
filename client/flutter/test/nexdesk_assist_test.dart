import 'package:flutter/material.dart';
import 'package:flutter_hbb/nexdesk/api_errors.dart';
import 'package:flutter_hbb/nexdesk/assist/assist_link.dart';
import 'package:flutter_hbb/nexdesk/assist/assist_views.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('links', () {
    test('app link from the web page', () {
      final l = NxAssistLink.fromAppUri(Uri.parse(
          'nexdesk://nx/assist?server=home.example.com&api=https%3A%2F%2Fhome.example.com&key=AB%2B%2F%3D&code=K7Q2-9XMA'))!;
      expect(l.server, 'home.example.com');
      expect(l.api, 'https://home.example.com');
      expect(l.key, 'AB+/=');
      expect(l.code, 'K7Q2-9XMA');
    });

    test('pasted web links', () {
      final l = NxAssistLink.parse(' https://home.example.com/a/K7Q2-9XMA ')!;
      expect(l.api, 'https://home.example.com');
      expect(l.server, 'home.example.com');
      expect(l.key, '');
      final p = NxAssistLink.parse('http://1.2.3.4:21114/a/K7Q2-9XMA')!;
      expect(p.api, 'http://1.2.3.4:21114');
      expect(p.server, '1.2.3.4');
    });

    test('the Windows download names its link', () {
      // What the server names it: api in hex, code without the dash.
      const hex = '68747470733a2f2f686f6d652e6578616d706c652e636f6d';
      final l =
          NxAssistLink.fromExeName('nexdesk-assist.$hex.K7Q29XMA (1).exe')!;
      expect(l.api, 'https://home.example.com');
      expect(l.server, 'home.example.com');
      expect(l.code, 'K7Q29XMA');
      expect(
          l.sameAs(NxAssistLink.parse('https://home.example.com/a/K7Q2-9XMA')!),
          isTrue);
      expect(NxAssistLink.fromExeName('nexdesk.exe'), isNull);
      // Not a web address: ignored.
      expect(
          NxAssistLink.fromExeName(
              'nexdesk-assist.6a6176617363726970743a.AAAA.exe'),
          isNull);
    });

    test('rejects other links', () {
      expect(NxAssistLink.parse('https://example.com/'), isNull);
      expect(NxAssistLink.parse('https://example.com/a/<x>'), isNull);
      expect(NxAssistLink.parse('nexdesk://connection/new/123'), isNull);
      expect(
          NxAssistLink.fromAppUri(Uri.parse(
              'nexdesk://nx/assist?api=javascript:alert(1)&code=AAAA')),
          isNull);
    });

    test('help entries survive a round trip', () {
      final e = NxHelpEntry(
          link: NxAssistLink.parse('https://h.example.com/a/AAAA-BBBB')!
              .withKey('k'),
          helper: '岛风',
          note: '儿子');
      final back = NxHelpEntry.fromJson(e.toJson())!;
      expect(back.title, '儿子');
      expect(back.link.sameAs(e.link), isTrue);
      expect(back.link.key, 'k');
    });
  });

  testWidgets('the helped person sees who can connect', (tester) async {
    var ended = false;
    await tester.pumpWidget(_app(NxGuestPanel(
        zh: true, helper: '岛风', kind: 'help', onEnd: () => ended = true)));
    expect(find.text('已向 岛风 求助'), findsOneWidget);
    await tester.tap(find.text('结束协助'));
    expect(ended, isTrue);
  });

  testWidgets('help someone: make a link and share it', (tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final made = <String>[];
    String? copied;
    await tester.pumpWidget(_app(SingleChildScrollView(
      child: NxHelpOthers(
        zh: true,
        signedIn: true,
        load: () async => [
          const NxMyLink(
              id: 1,
              kind: 'help',
              note: '给妈妈',
              url: 'https://h/a/X',
              createdAt: 0),
        ],
        create: (kind, note) async {
          made.add('$kind:$note');
          return (
            NxMyLink(id: 2, kind: kind, note: note, url: null, createdAt: 0),
            'https://h/a/NEW1-CODE'
          );
        },
        revoke: (_) async {},
        copy: (t) => copied = t,
      ),
    )));
    await tester.pump();
    expect(find.text('给妈妈'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '给爸爸');
    await tester.tap(find.text('我帮对方'));
    await tester.pumpAndSettle();
    expect(made, ['once:给爸爸']);
    expect(find.textContaining('https://h/a/NEW1-CODE'), findsOneWidget);
    await tester.tap(find.text('复制'));
    expect(copied, contains('30 分钟内有效'));
  });

  testWidgets('helping someone through their link', (tester) async {
    var connects = 0;
    await tester.pumpWidget(_app(NxGuestPanel(
      zh: true,
      helper: '岛风',
      kind: 'control',
      onEnd: () {},
      onConnect: () => connects++,
    )));
    expect(find.text('岛风 请你帮忙'), findsOneWidget);
    await tester.tap(find.text('连接 岛风 的电脑'));
    expect(connects, 1);
  });

  test('a control session remembers whose computer', () {
    final s = NxGuestSession(
        link: NxAssistLink.parse('https://h.example.com/a/AAAA-BBBB')!,
        helper: '岛风',
        kind: 'control',
        token: 't',
        expiresAt: 1,
        target: '123456789');
    final back = NxGuestSession.fromJson(s.toJson())!;
    expect(back.controls, isTrue);
    expect(back.target, '123456789');
  });

  testWidgets('adding a help link checks whose it is', (tester) async {
    await tester.pumpWidget(_app(Builder(
      builder: (context) => TextButton(
        onPressed: () => showDialog(
            context: context,
            builder: (_) => NxAddHelpDialog(
                zh: true,
                peek: (l) async {
                  if (l.code == 'ONCE-ONLY') return ('once', '岛风');
                  if (l.code == 'GONE-GONE') {
                    throw NxApiException('这个链接已失效');
                  }
                  return ('help', '岛风');
                })),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'not a link');
    await tester.tap(find.text('检查链接'));
    await tester.pumpAndSettle();
    expect(find.text('这不是 nexdesk 的求助链接'), findsOneWidget);
    await tester.enterText(
        find.byType(TextField), 'https://h.example.com/a/ONCE-ONLY');
    await tester.tap(find.text('检查链接'));
    await tester.pumpAndSettle();
    expect(find.textContaining('一次性协助链接'), findsOneWidget);
    await tester.enterText(
        find.byType(TextField), 'https://h.example.com/a/HELP-LINK');
    await tester.tap(find.text('检查链接'));
    await tester.pumpAndSettle();
    expect(find.text('向 岛风 求助'), findsOneWidget);
    expect(find.text('添加'), findsOneWidget);
  });

  group('help codes', () {
    const link = NxAssistLink(
        server: 'desk.example.com:21116',
        api: 'https://desk.example.com',
        key: 'Zm9vYmFy+/=',
        code: 'ABCD-EFGH');

    test('server code round trip, found inside a message', () {
      final text = const NxAssistCode.server(link).encode();
      expect(text, startsWith('nx1-'));
      expect(text.contains('='), isFalse);
      final back = NxAssistCode.find('点这个链接：https://x/a/1\n协助码：$text')!;
      expect(back.isLan, isFalse);
      expect(back.link!.server, 'desk.example.com:21116');
      expect(back.link!.api, 'https://desk.example.com');
      expect(back.link!.key, 'Zm9vYmFy+/=');
      expect(back.link!.code, 'ABCD-EFGH');
    });

    test('lan code round trip and best address', () {
      final text =
          const NxAssistCode.lan(['10.0.0.249', '192.168.56.1'], 'zxhbry')
              .encode();
      final back = NxAssistCode.parse(text)!;
      expect(back.isLan, isTrue);
      expect(back.password, 'zxhbry');
      expect(back.bestIp(['192.168.56.20']), '192.168.56.1');
      expect(back.bestIp(['172.16.0.2']), '10.0.0.249');
    });

    test('clipboard check takes only nx1- codes; paste also takes links', () {
      const url = 'https://desk.example.com/a/ABCD-EFGH';
      expect(NxAssistCode.find(url), isNull);
      expect(NxAssistCode.parse(url)!.link!.code, 'ABCD-EFGH');
      expect(NxAssistCode.parse('123456789'), isNull);
      expect(NxAssistCode.find('nx1-@@@'), isNull);
      expect(NxAssistCode.find('nx1-THx8MS4yLjM'), isNull); // L||1.2.3
    });

    test('lan codes carry no password', () {
      final text = const NxAssistCode.lan(['10.0.0.2'], '').encode();
      final back = NxAssistCode.find(text)!;
      expect(back.isLan, isTrue);
      expect(back.password, isEmpty);
      expect(back.ips, ['10.0.0.2']);
    });
  });

  testWidgets('get help: one big paste button, small copy link',
      (tester) async {
    var pasted = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: NxGetHelp(
                zh: true,
                lanOnly: true,
                onPaste: () async => pasted++,
                onCopy: () async {}))));
    expect(find.text('粘贴协助码'), findsOneWidget);
    expect(find.text('复制我的协助码（仅限本地网络）'), findsOneWidget);
    await tester.tap(find.text('粘贴协助码'));
    await tester.pump();
    expect(pasted, 1);
  });

  test('share text carries the link and the code', () {
    final text = nxShareText(true, 'once', 'https://h/a/AB12', 'nx1-xyz');
    expect(text, contains('https://h/a/AB12'));
    expect(text, contains('协助码：nx1-xyz'));
    expect(nxShareText(true, 'once', 'https://h/a/AB12', ''),
        isNot(contains('协助码')));
  });
}
