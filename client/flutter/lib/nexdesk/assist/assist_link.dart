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

/// A 协助码: one string that carries everything the other person needs.
/// `nx1-` + base64url (no padding) of
/// - `S|<server>|<api>|<key>|<link code>`: a link on a nexdesk server, or
/// - `L||<ip>,<ip>`: this computer on the local network. The middle field
///   (a password) is left empty: like every temporary code, the person
///   being helped still clicks 允许 when the other side connects.
class NxAssistCode {
  final NxAssistLink? link;
  final List<String> ips;
  final String password;

  const NxAssistCode.server(NxAssistLink this.link)
      : ips = const [],
        password = '';
  const NxAssistCode.lan(this.ips, this.password) : link = null;

  bool get isLan => link == null;

  static const prefix = 'nx1-';

  String encode() {
    final l = link;
    final body = l != null
        ? 'S|${l.server}|${l.api}|${l.key}|${l.code}'
        : 'L|$password|${ips.join(',')}';
    return prefix + base64Url.encode(utf8.encode(body)).replaceAll('=', '');
  }

  /// Only an `nx1-` code, anywhere in [text] (e.g. a whole pasted message).
  /// What the clipboard check uses, so ordinary links never pop up.
  static NxAssistCode? find(String text) {
    final m =
        RegExp(r'nx1-([A-Za-z0-9_-]+)', caseSensitive: false).firstMatch(text);
    if (m == null) return null;
    final String body;
    try {
      body = utf8.decode(base64Url.decode(base64Url.normalize(m.group(1)!)));
    } catch (_) {
      return null;
    }
    final p = body.split('|');
    if (p[0] == 'S' && p.length == 5) {
      final l = NxAssistLink.fromJson(
          {'server': p[1], 'api': p[2], 'key': p[3], 'code': p[4]});
      if (l == null) return null;
      return NxAssistCode.server(l.server.isEmpty
          ? NxAssistLink(
              server: Uri.parse(l.api).host,
              api: l.api,
              key: l.key,
              code: l.code)
          : l);
    }
    if (p[0] == 'L' && p.length == 3) {
      final ips = p[2].split(',').where(_Ip.isIPv4).toList();
      if (ips.isEmpty) return null;
      return NxAssistCode.lan(ips, p[1]);
    }
    return null;
  }

  /// What a person pastes or types: an `nx1-` code, or a link
  /// (`https://host/a/CODE`, `nexdesk://…`).
  static NxAssistCode? parse(String text) {
    final code = find(text);
    if (code != null) return code;
    final link = NxAssistLink.parse(text.trim());
    return link == null ? null : NxAssistCode.server(link);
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
