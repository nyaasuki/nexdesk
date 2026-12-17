// Assist and help links (docs/api.md, "协助链接和求助入口"). Pure Dart, so
// tests can use it without the Rust core.

import 'dart:convert';

/// Where a link points: the helper's server and the link's code.
class NxAssistLink {
  /// Signalling host, e.g. `desk.example.com`.
  final String server;

  /// API base, e.g. `https://desk.example.com`.
  final String api;

  /// The server's public key. Empty when the link was pasted as a web
  /// address; fetch it from `/api/nx/info` before use.
  final String key;
  final String code;

  const NxAssistLink(
      {required this.server,
      required this.api,
      required this.key,
      required this.code});

  NxAssistLink withKey(String key) =>
      NxAssistLink(server: server, api: api, key: key, code: code);

  /// `nexdesk://nx/assist?server=…&api=…&key=…&code=…`
  static NxAssistLink? fromAppUri(Uri uri) {
    if (uri.host != 'nx' || uri.path != '/assist') return null;
    final q = uri.queryParameters;
    final api = (q['api'] ?? '').trim();
    final code = (q['code'] ?? '').trim();
    if (!_validApi(api) || !_validCode(code)) return null;
    var server = (q['server'] ?? '').trim();
    if (server.isEmpty) server = Uri.parse(api).host;
    return NxAssistLink(
        server: server, api: api, key: (q['key'] ?? '').trim(), code: code);
  }

  /// What a person pastes: the web link `https://host/a/CODE`, or the app
  /// link the web page opens.
  static NxAssistLink? parse(String text) {
    final s = text.trim();
    final uri = Uri.tryParse(s);
    if (uri == null) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return fromAppUri(uri);
    }
    final segs = uri.pathSegments.where((p) => p.isNotEmpty).toList();
    if (segs.length != 2 || segs[0] != 'a' || !_validCode(segs[1])) {
      return null;
    }
    final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    final api = '${uri.scheme}://$host${uri.hasPort ? ':${uri.port}' : ''}';
    return NxAssistLink(server: uri.host, api: api, key: '', code: segs[1]);
  }

  /// The Windows download's own file name,
  /// `nexdesk-assist.<api in hex>.<code>.exe` (Windows may add " (1)").
  static NxAssistLink? fromExeName(String name) {
    final m = RegExp(
            r'nexdesk-assist\.([0-9a-fA-F]{2,512})\.([A-Za-z0-9]{4,32})',
            caseSensitive: false)
        .firstMatch(name);
    if (m == null) return null;
    final hex = m.group(1)!;
    if (hex.length.isOdd) return null;
    final bytes = <int>[
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16)
    ];
    final String api;
    try {
      api = utf8.decode(bytes);
    } catch (_) {
      return null;
    }
    if (!_validApi(api) || Uri.parse(api).path.isNotEmpty) return null;
    return parse('$api/a/${m.group(2)}');
  }

  static bool _validApi(String api) {
    final u = Uri.tryParse(api);
    return u != null &&
        (u.scheme == 'http' || u.scheme == 'https') &&
        u.host.isNotEmpty;
  }

  static bool _validCode(String code) =>
      RegExp(r'^[A-Za-z0-9-]{4,32}$').hasMatch(code);

  /// Same server and code: the same link.
  bool sameAs(NxAssistLink o) => api == o.api && _norm(code) == _norm(o.code);

  static String _norm(String c) => c.replaceAll('-', '').toUpperCase();

  Map<String, dynamic> toJson() =>
      {'server': server, 'api': api, 'key': key, 'code': code};

  static NxAssistLink? fromJson(dynamic j) {
    if (j is! Map) return null;
    final l = NxAssistLink(
        server: '${j['server'] ?? ''}',
        api: '${j['api'] ?? ''}',
        key: '${j['key'] ?? ''}',
        code: '${j['code'] ?? ''}');
    return _validApi(l.api) && _validCode(l.code) ? l : null;
  }
}

/// A long-term help link this computer keeps: "Ask 岛风 for help".
class NxHelpEntry {
  final NxAssistLink link;
  final String helper;
  final String note;

  const NxHelpEntry({required this.link, required this.helper, this.note = ''});

  /// What the list shows first: the note if there is one.
  String get title => note.trim().isEmpty ? helper : note.trim();

  NxHelpEntry withNote(String note) =>
      NxHelpEntry(link: link, helper: helper, note: note);

  Map<String, dynamic> toJson() =>
      {...link.toJson(), 'helper': helper, 'note': note};

  static NxHelpEntry? fromJson(dynamic j) {
    final link = NxAssistLink.fromJson(j);
    if (link == null) return null;
    return NxHelpEntry(
        link: link,
        helper: '${(j as Map)['helper'] ?? ''}',
        note: '${j['note'] ?? ''}');
  }
}

/// A help or assist session this computer is in: the helper may connect
/// until [expiresAt] (seconds since the epoch).
class NxGuestSession {
  final NxAssistLink link;
  final String helper;
  final String kind;
  final String token;
  final int expiresAt;

  /// For "control": the helper's computer that this one may connect to.
  final String target;

  const NxGuestSession(
      {required this.link,
      required this.helper,
      required this.kind,
      required this.token,
      required this.expiresAt,
      this.target = ''});

  /// This computer came to control the link owner's computer, rather than
  /// to be helped.
  bool get controls => kind == 'control';

  Map<String, dynamic> toJson() => {
        'link': link.toJson(),
        'helper': helper,
        'kind': kind,
        'token': token,
        'expires_at': expiresAt,
        'target': target,
      };

  static NxGuestSession? fromJson(dynamic j) {
    if (j is! Map) return null;
    final link = NxAssistLink.fromJson(j['link']);
    if (link == null) return null;
    return NxGuestSession(
      link: link,
      helper: '${j['helper'] ?? ''}',
      kind: '${j['kind'] ?? ''}',
      token: '${j['token'] ?? ''}',
      expiresAt: j['expires_at'] is int ? j['expires_at'] as int : 0,
      target: '${j['target'] ?? ''}',
    );
  }
}

/// One of my links, as `/api/nx/assist` lists it.
class NxMyLink {
  final int id;
  final String kind;
  final String note;
  final String? url;
  final int createdAt;
  final int? expiresAt;
  final int? usedAt;

  const NxMyLink(
      {required this.id,
      required this.kind,
      required this.note,
      required this.url,
      required this.createdAt,
      this.expiresAt,
      this.usedAt});

  bool get isHelp => kind == 'help';

  static NxMyLink fromJson(Map<String, dynamic> j) => NxMyLink(
        id: j['id'] is int ? j['id'] as int : 0,
        kind: '${j['kind'] ?? ''}',
        note: '${j['note'] ?? ''}',
        url: j['url'] is String ? j['url'] as String : null,
        createdAt: j['created_at'] is int ? j['created_at'] as int : 0,
        expiresAt: j['expires_at'] is int ? j['expires_at'] as int : null,
        usedAt: j['used_at'] is int ? j['used_at'] as int : null,
      );
}

/// A 协助码: one string that carries everything the other person needs,
/// pasted with one button. `NX.` + base64url of
/// - `S|<api>|<link code>`: a link on a nexdesk server, or
/// - `L|<one-time password>|<ip>,<ip>`: this computer on the local network.
class NxAssistCode {
  final NxAssistLink? link;
  final List<String> ips;
  final String password;

  const NxAssistCode.server(NxAssistLink this.link)
      : ips = const [],
        password = '';
  const NxAssistCode.lan(this.ips, this.password) : link = null;

  bool get isLan => link == null;

  static const _prefix = 'NX.';

  String encode() {
    final body = link != null
        ? 'S|${link!.api}|${link!.code}'
        : 'L|$password|${ips.join(',')}';
    return _prefix + base64Url.encode(utf8.encode(body)).replaceAll('=', '');
  }

  /// A pasted 协助码, or a link (`https://host/a/CODE`, `nexdesk://…`).
  static NxAssistCode? parse(String text) {
    final s = text.replaceAll(RegExp(r'\s'), '');
    final link = NxAssistLink.parse(s);
    if (link != null) return NxAssistCode.server(link);
    final at = s.toUpperCase().indexOf(_prefix);
    if (at < 0) return null;
    var b64 = s.substring(at + _prefix.length);
    final end = RegExp(r'[^A-Za-z0-9_-]').firstMatch(b64);
    if (end != null) b64 = b64.substring(0, end.start);
    final String body;
    try {
      body = utf8.decode(base64Url.decode(base64Url.normalize(b64)));
    } catch (_) {
      return null;
    }
    final p = body.split('|');
    if (p.length != 3) return null;
    if (p[0] == 'S') {
      final l = NxAssistLink.parse('${p[1]}/a/${p[2]}');
      return l == null ? null : NxAssistCode.server(l);
    }
    if (p[0] == 'L') {
      final ips = p[2].split(',').where((ip) => _Ip.isIPv4(ip)).toList();
      if (ips.isEmpty || p[1].isEmpty) return null;
      return NxAssistCode.lan(ips, p[1]);
    }
    return null;
  }

  /// The address to try first: the one on the same /24 as one of [mine].
  String bestIp(List<String> mine) {
    String net(String ip) => ip.substring(0, ip.lastIndexOf('.'));
    final nets = mine.where(_Ip.isIPv4).map(net).toSet();
    return ips.firstWhere((ip) => nets.contains(net(ip)),
        orElse: () => ips.first);
  }
}

class _Ip {
  static bool isIPv4(String s) {
    final p = s.split('.');
    return p.length == 4 &&
        p.every((x) {
          final n = int.tryParse(x);
          return n != null && n >= 0 && n <= 255 && '$n' == x;
        });
  }
}
