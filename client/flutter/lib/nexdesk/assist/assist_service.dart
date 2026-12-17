// Assist and help links on this computer: joining a helper's server for a
// session, and the help links kept here. See docs/api.md.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/models/platform_model.dart';

import '../server_api.dart';
import 'assist_link.dart';
import 'assist_strings.dart';

/// Server options that a session changes and puts back afterwards.
const _kServerOptions = [
  'custom-rendezvous-server',
  'relay-server',
  'api-server',
  'key',
  'approve-mode',
];

const _kStateKey = 'nx-assist-state';

/// Sent with connection requests instead of the account token while this
/// computer controls a link owner's computer (read in ui_session_interface.rs).
const _kGuestTokenKey = 'nx-guest-token';
const _kHelpKey = 'nx-help-entries';
const _kExeDoneKey = 'nx-exe-link-done';

class NxAssist {
  NxAssist._();

  /// The session this computer is in, if any.
  static final session = ValueNotifier<NxGuestSession?>(null);

  /// A link the app was opened with, waiting for the home page to act on it.
  static final pending = ValueNotifier<NxAssistLink?>(null);

  /// Already confirmed (e.g. on the onboarding page): don't ask again.
  static NxAssistLink? approved;

  /// Help links kept on this computer.
  static final helpEntries = ValueNotifier<List<NxHelpEntry>>(const []);

  static Timer? _expiry;

  /// `nexdesk://nx/...` links. Returns whether the link was ours.
  static bool handleUri(Uri uri) {
    if (uri.host != 'nx') return false;
    final link = NxAssistLink.fromAppUri(uri);
    if (link != null) pending.value = link;
    return true;
  }

  /// On start: a session left over from before (the app quit or crashed)
  /// is ended, and this computer's own server settings put back.
  static Future<void> recoverOnStart() async {
    _loadHelp();
    if (bind.mainGetLocalOption(key: _kStateKey).isNotEmpty) {
      await end();
    }
  }

  /// The Windows download from a link's page is named after the link; on
  /// its first start, open that link. Each link only once, so starting the
  /// same file again later does nothing.
  static void checkLaunchName() {
    if (!Platform.isWindows) return;
    // The single-file exe unpacks itself and passes on its own name.
    final name = Platform.environment['RUSTDESK_APPNAME'] ??
        Platform.resolvedExecutable.split(RegExp(r'[\\/]')).last;
    final link = NxAssistLink.fromExeName(name);
    if (link == null) return;
    final done = bind.mainGetLocalOption(key: _kExeDoneKey);
    if (done == '${link.api} ${link.code}') return;
    bind.mainSetLocalOption(
        key: _kExeDoneKey, value: '${link.api} ${link.code}');
    pending.value = link;
  }

  /// Joins the link's server. To be helped ("once", "help"): so its owner
  /// can connect, and the person still clicks "Allow" for every connection
  /// (approve mode "click"). To help ("control"): so this computer can
  /// connect to the owner's computer, `session.target`.
  static Future<NxGuestSession> start(NxAssistLink link) async {
    if (session.value != null ||
        bind.mainGetLocalOption(key: _kStateKey).isNotEmpty) {
      await end();
    }
    var l = link;
    if (l.key.isEmpty) l = l.withKey(await nxServerKey(l.api));
    final body = await nxPublicPost(l.api, '/api/nx/guest/redeem', {
      'code': l.code,
      'id': await bind.mainGetMyId(),
      'hostname': Platform.localHostname,
      'platform': Platform.operatingSystem,
    });
    final s = NxGuestSession(
      link: l,
      helper: '${body['helper'] ?? ''}',
      kind: '${body['kind'] ?? ''}',
      token: '${body['token'] ?? ''}',
      expiresAt: body['expires_at'] is int ? body['expires_at'] as int : 0,
      target: '${body['target'] ?? ''}',
    );
    if (s.kind == 'help') addHelp(NxHelpEntry(link: l, helper: s.helper));

    final backup = <String, String>{
      for (final k in _kServerOptions) k: bind.mainGetOptionSync(key: k),
      'access_token': bind.mainGetLocalOption(key: 'access_token'),
    };
    // Saved first, so a crash from here on still restores everything.
    await bind.mainSetLocalOption(
        key: _kStateKey,
        value: jsonEncode({'session': s.toJson(), 'backup': backup}));
    // This computer's own account token must not go to the helper's server.
    await bind.mainSetLocalOption(key: 'access_token', value: '');
    await bind.mainSetOption(key: 'custom-rendezvous-server', value: l.server);
    await bind.mainSetOption(key: 'relay-server', value: '');
    await bind.mainSetOption(key: 'api-server', value: l.api);
    await bind.mainSetOption(key: 'key', value: l.key);
    if (s.controls) {
      await bind.mainSetLocalOption(key: _kGuestTokenKey, value: s.token);
    } else {
      await bind.mainSetOption(key: 'approve-mode', value: 'click');
    }

    session.value = s;
    _expiry?.cancel();
    final left = s.expiresAt - DateTime.now().millisecondsSinceEpoch ~/ 1000;
    _expiry = Timer(Duration(seconds: left > 0 ? left : 1), end);
    return s;
  }

  /// Ends the session: the helper can no longer connect, and this
  /// computer's own server settings come back.
  static Future<void> end() async {
    _expiry?.cancel();
    _expiry = null;
    final raw = bind.mainGetLocalOption(key: _kStateKey);
    Map<String, dynamic>? state;
    try {
      final j = jsonDecode(raw);
      if (j is Map<String, dynamic>) state = j;
    } catch (_) {}
    final s = NxGuestSession.fromJson(state?['session']);
    if (s != null && s.token.isNotEmpty) {
      try {
        await nxPublicPost(s.link.api, '/api/nx/guest/end', {},
            bearer: s.token);
      } catch (e) {
        // It expires on the server by itself.
        debugPrint('nexdesk: ending the assist session failed: $e');
      }
    }
    final backup = state?['backup'];
    if (backup is Map) {
      for (final k in _kServerOptions) {
        await bind.mainSetOption(key: k, value: '${backup[k] ?? ''}');
      }
      await bind.mainSetLocalOption(
          key: 'access_token', value: '${backup['access_token'] ?? ''}');
    }
    await bind.mainSetLocalOption(key: _kGuestTokenKey, value: '');
    await bind.mainSetLocalOption(key: _kStateKey, value: '');
    session.value = null;
  }

  /// `(kind, helper)` of a link without using it.
  static Future<(String, String)> peek(NxAssistLink link) async {
    final (kind, helper, _) = await peekWho(link);
    return (kind, helper);
  }

  /// Kind, the link owner's display name and their username on the server.
  static Future<(String, String, String)> peekWho(NxAssistLink link) async {
    final body =
        await nxPublicPost(link.api, '/api/nx/guest/peek', {'code': link.code});
    return (
      '${body['kind'] ?? ''}',
      '${body['helper'] ?? ''}',
      '${body['helper_username'] ?? ''}'
    );
  }

  // ---- help links kept here ----

  static void _loadHelp() {
    final list = <NxHelpEntry>[];
    try {
      final j = jsonDecode(bind.mainGetLocalOption(key: _kHelpKey));
      if (j is List) {
        for (final e in j) {
          final h = NxHelpEntry.fromJson(e);
          if (h != null) list.add(h);
        }
      }
    } catch (_) {}
    helpEntries.value = list;
  }

  static void _saveHelp(List<NxHelpEntry> list) {
    helpEntries.value = List.unmodifiable(list);
    bind.mainSetLocalOption(
        key: _kHelpKey, value: jsonEncode([for (final e in list) e.toJson()]));
  }

  /// Adds or updates (same link) a help link.
  static void addHelp(NxHelpEntry e) {
    final list = [...helpEntries.value];
    final i = list.indexWhere((x) => x.link.sameAs(e.link));
    if (i >= 0) {
      // Keep the note the person set; take the newest helper name.
      final note = e.note.isNotEmpty ? e.note : list[i].note;
      list[i] = NxHelpEntry(link: e.link, helper: e.helper, note: note);
    } else {
      list.add(e);
    }
    _saveHelp(list);
  }

  static void removeHelp(NxHelpEntry e) => _saveHelp(
      helpEntries.value.where((x) => !x.link.sameAs(e.link)).toList());
}

/// My links on the signed-in server.
Future<List<NxMyLink>> nxMyLinks() async {
  final body = await nxApiCall('GET', '/api/nx/assist');
  return (body['links'] as List? ?? [])
      .whereType<Map<String, dynamic>>()
      .map(NxMyLink.fromJson)
      .toList();
}

Future<(NxMyLink, String)> nxCreateLink(String kind, String note) async {
  final body = await nxApiCall('POST', '/api/nx/assist', {
    'kind': kind,
    'note': note,
    // "control" lets the other person connect to this computer.
    if (kind == 'control') 'id': await bind.mainGetMyId(),
  });
  return (NxMyLink.fromJson(body), '${body['url'] ?? ''}');
}

Future<void> nxRevokeLink(int id) => nxApiCall('DELETE', '/api/nx/assist/$id');

(int, NxAssistCode, String)? _myLastCode;

/// "复制我的协助码": what to put on the clipboard, in the app's language.
/// Signed in to a server: a one-time "control" link for this computer,
/// reused while still unused so copying twice doesn't use up links.
/// Otherwise this computer's LAN addresses and one-time password (local
/// network only). Returns null when there is nothing to share.
Future<String?> nxMyAssistText(
    {required bool signedIn, required bool zh}) async {
  if (signedIn) {
    var last = _myLastCode;
    if (last != null) {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final id = last.$1;
      final still = (await nxMyLinks()).any((l) =>
          l.id == id && l.usedAt == null && (l.expiresAt ?? 0) > now + 60);
      if (!still) last = null;
    }
    if (last == null) {
      final (made, url) = await nxCreateLink('control', '');
      final link = nxLinkOnMyServer(url);
      if (link == null) throw NxApiException('Bad link from server');
      last = _myLastCode = (made.id, NxAssistCode.server(link), url);
    }
    nxSeenCode(last.$2);
    return nxAssistT(zh, 'share.text.control', [last.$3, last.$2.encode()]);
  }
  final ips = await nxLanAddresses();
  if (ips.isEmpty) return null;
  // No password in it: they connect, and this computer clicks 允许.
  final code = NxAssistCode.lan(ips, '');
  nxSeenCode(code);
  return nxAssistT(zh, 'get.mytext', [code.encode()]);
}

/// A link this computer's server just made, with the server's address and
/// key filled in so the 协助码 needs no extra lookup.
NxAssistLink? nxLinkOnMyServer(String url) {
  final l = NxAssistLink.parse(url);
  if (l == null) return null;
  final server = bind.mainGetOptionSync(key: 'custom-rendezvous-server');
  return NxAssistLink(
      server: server.isEmpty ? l.server : server,
      api: l.api,
      key: bind.mainGetOptionSync(key: 'key'),
      code: l.code);
}

/// The 协助码 for a link of mine, remembered so the clipboard check
/// doesn't offer my own code back to me.
String nxCodeForMyLink(String url) {
  final l = nxLinkOnMyServer(url);
  if (l == null) return '';
  final code = NxAssistCode.server(l);
  nxSeenCode(code);
  return code.encode();
}

final _seenCodes = <String>{};

/// Offered once, or made here: the clipboard check skips it from now on.
void nxSeenCode(NxAssistCode c) => _seenCodes.add(c.encode());

/// An `nx1-` 协助码 on the clipboard. With [fresh], only one not offered
/// or made here before.
Future<NxAssistCode?> nxClipboardCode({bool fresh = false}) async {
  final data = await Clipboard.getData(Clipboard.kTextPlain);
  final c = NxAssistCode.find(data?.text ?? '');
  if (c == null || (fresh && _seenCodes.contains(c.encode()))) return null;
  return c;
}

/// What the confirm asks, and the small line under it. Throws
/// [NxApiException] when the server says the link is no good.
Future<(String, String)> nxCodeQuestion(
    NxAssistCode c, bool zh, List<String> myIps) async {
  if (c.isLan) {
    return (nxAssistT(zh, 'ask.lan', [c.bestIp(myIps)]), '');
  }
  final l = c.link!;
  final host = Uri.parse(l.api).host;
  try {
    final (kind, helper, user) =
        await NxAssist.peekWho(l).timeout(const Duration(seconds: 6));
    if (helper.isNotEmpty) {
      final key = switch (kind) {
        'control' => 'ask.control',
        'help' => 'ask.help',
        _ => 'ask.once',
      };
      // The username can't be faked on that server; the display name can.
      final who = user.isNotEmpty && user != helper ? '@$user · ' : '';
      return (nxAssistT(zh, key, [helper]), '$who$host');
    }
  } on NxApiException {
    rethrow;
  } catch (_) {
    // Server slow or unreachable: still ask, by address.
  }
  return (nxAssistT(zh, 'ask.host', [host]), '');
}
