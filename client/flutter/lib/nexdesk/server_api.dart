// Talks to a nexdesk server's account API (server/src/nx_api, docs/api.md).

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/hbbs/hbbs.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/http_service.dart' as http;

import 'api_errors.dart';
import 'strings.dart';

export 'api_errors.dart';

/// What `/api/nx/info` says about a server.
class NxServerInfo {
  /// Where the API answered, e.g. `https://desk.example.com` or
  /// `http://1.2.3.4:21114`.
  final String apiBase;

  /// Host for signalling and relay (ports 21116 / 21117).
  final String host;
  final String key;
  final bool needsSetup;

  NxServerInfo(
      {required this.apiBase,
      required this.host,
      required this.key,
      required this.needsSetup});

  bool get isHttps => apiBase.startsWith('https://');

  /// Plain HTTP is fine inside a LAN; anywhere else it needs a warning.
  bool get needsInsecureWarning => !isHttps && !nxIsLanHost(host);
}

bool nxIsLanHost(String host) {
  final ip = InternetAddress.tryParse(host);
  if (ip == null) {
    return host == 'localhost' ||
        host.endsWith('.local') ||
        host.endsWith('.lan');
  }
  if (ip.isLoopback || ip.isLinkLocal) return true;
  if (ip.type == InternetAddressType.IPv4) {
    final b = ip.rawAddress;
    return b[0] == 10 ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
        (b[0] == 192 && b[1] == 168) ||
        (b[0] == 100 && b[1] >= 64 && b[1] <= 127);
  }
  return (ip.rawAddress[0] & 0xfe) == 0xfc;
}

/// Splits what the user typed into the host and the API addresses to try,
/// in order. `desk.example.com` -> https://desk.example.com, then
/// http://desk.example.com:21114.
(String, List<String>) nxApiCandidates(String input) {
  var s = input.trim();
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  final explicit = s.startsWith('http://') || s.startsWith('https://');
  final uri = Uri.tryParse(explicit ? s : 'http://$s');
  final host = uri?.host ?? '';
  if (host.isEmpty) return ('', []);
  final hostForUrl = host.contains(':') ? '[$host]' : host;
  if (explicit) {
    final base =
        '${uri!.scheme}://$hostForUrl${uri.hasPort ? ':${uri.port}' : ''}';
    return (host, [base]);
  }
  if (uri!.hasPort && uri.port != 21114) {
    return (
      host,
      ['https://$hostForUrl:${uri.port}', 'http://$hostForUrl:${uri.port}']
    );
  }
  return (host, ['https://$hostForUrl', 'http://$hostForUrl:21114']);
}

Future<Map<String, dynamic>> _decode(http.Response resp) async {
  final text = decode_http_response(resp);
  dynamic body;
  try {
    body = jsonDecode(text);
  } catch (_) {
    throw NxApiException('HTTP ${resp.statusCode}');
  }
  if (body is Map<String, dynamic>) {
    if (resp.statusCode >= 400 || body['error'] != null) {
      throw NxApiException(nxServerError(
          (body['error'] ?? 'HTTP ${resp.statusCode}').toString()));
    }
    return body;
  }
  throw NxApiException('HTTP ${resp.statusCode}');
}

/// Finds the server's API and reads its info. Throws [NxApiException] with
/// a message for the user.
Future<NxServerInfo> nxProbeServer(String input) async {
  final (host, candidates) = nxApiCandidates(input);
  if (candidates.isEmpty) throw NxApiException(nxT('srv_empty'));
  var reachedSomething = false;
  for (final base in candidates) {
    try {
      // No Dart-side timeout: the HTTP service has its own (see
      // utils/http_service.dart for why it must not be raced).
      final resp = await http.get(Uri.parse('$base/api/nx/info'));
      reachedSomething = true;
      final body = jsonDecode(decode_http_response(resp));
      if (body is Map && body['product'] == 'nexdesk') {
        return NxServerInfo(
          apiBase: base,
          host: host,
          key: (body['key'] ?? '').toString(),
          needsSetup: body['needs_setup'] == true,
        );
      }
    } catch (e) {
      debugPrint('nexdesk probe $base failed: $e');
    }
  }
  throw NxApiException(
      nxT(reachedSomething ? 'srv_not_nexdesk' : 'srv_unreachable'));
}

/// Points this device at the server: signalling host, key and API.
Future<void> nxUseServer(NxServerInfo info) async {
  await setServerConfig(
      null,
      null,
      ServerConfig(
          idServer: info.host,
          relayServer: '',
          apiServer: info.apiBase,
          key: info.key));
}

Future<Map<String, dynamic>> _deviceIdentity() async => {
      'id': await bind.mainGetMyId(),
      'uuid': await bind.mainGetUuid(),
    };

/// Stores the session like the stock RustDesk login does, so the rest of
/// the app sees the user as signed in.
Future<void> _acceptLogin(Map<String, dynamic> body) async {
  final token = body['access_token'];
  if (token is! String || token.isEmpty) {
    throw NxApiException('No access token');
  }
  await bind.mainSetLocalOption(key: 'access_token', value: token);
  gFFI.userModel.getLoginResponseFromAuthBody(body);
}

Future<void> nxLogin(
    NxServerInfo info, String username, String password) async {
  final req = LoginRequest(
      username: username,
      password: password,
      id: await bind.mainGetMyId(),
      uuid: await bind.mainGetUuid(),
      type: HttpType.kAuthReqTypeAccount);
  final resp = await http.post(Uri.parse('${info.apiBase}/api/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(req.toJson()));
  await _acceptLogin(await _decode(resp));
}

Future<void> nxSetup(NxServerInfo info, String code, String username,
    String password, String displayName) async {
  final resp = await http.post(Uri.parse('${info.apiBase}/api/nx/setup'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'code': code,
        'username': username,
        'password': password,
        'display_name': displayName,
        ...await _deviceIdentity(),
      }));
  await _acceptLogin(await _decode(resp));
}

Future<void> nxRegister(NxServerInfo info, String invite, String username,
    String password, String displayName) async {
  final resp = await http.post(Uri.parse('${info.apiBase}/api/nx/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'invite': invite,
        'username': username,
        'password': password,
        'display_name': displayName,
        ...await _deviceIdentity(),
      }));
  await _acceptLogin(await _decode(resp));
}

/// Adapters that virtual machines, containers and VPNs add (VMware's VMnet,
/// VirtualBox host-only, Hyper-V and WSL's vEthernet, Docker, Tailscale...).
/// Matched on the adapter's name.
final _virtualAdapter = RegExp(
    r'vmware|vmnet|virtualbox|vbox|vethernet|hyper-v|wsl|docker|^br-|^veth|'
    r'virbr|^bridge|tailscale|zerotier|^utun|^tun|^tap',
    caseSensitive: false);

/// This computer's IPv4 addresses on local networks, the real network's
/// first: the first one is shown on the home page as the address to type.
Future<List<String>> nxLanAddresses() async {
  try {
    final ifaces = await NetworkInterface.list(
        includeLoopback: false, type: InternetAddressType.IPv4);
    final real = <String>[], virtual = <String>[];
    for (final i in ifaces) {
      for (final a in i.addresses) {
        if (!nxIsLanHost(a.address) || a.isLinkLocal) continue;
        (_virtualAdapter.hasMatch(i.name) ? virtual : real).add(a.address);
      }
    }
    return [...real, ...virtual];
  } catch (e) {
    debugPrint('nexdesk: listing network interfaces failed: $e');
    return [];
  }
}

/// A call to the signed-in server's API, `path` starting with `/api/`.
Future<Map<String, dynamic>> nxApiCall(String method, String path,
        [Map<String, dynamic>? body]) =>
    _authed(method, path, body);

/// A call to another server's API without signing in (assist links).
Future<Map<String, dynamic>> nxPublicPost(
    String api, String path, Map<String, dynamic> body,
    {String? bearer}) async {
  final headers = {'Content-Type': 'application/json'};
  if (bearer != null) headers['Authorization'] = 'Bearer $bearer';
  final resp = await http.post(Uri.parse('$api$path'),
      headers: headers, body: jsonEncode(body));
  if (resp.statusCode == 404) throw NxApiException(nxT('assist_invalid'));
  if (resp.statusCode == 429) throw NxApiException(nxT('assist_toosoon'));
  return _decode(resp);
}

/// The key of the server whose API is at [api].
Future<String> nxServerKey(String api) async {
  final resp = await http.get(Uri.parse('$api/api/nx/info'));
  final body = await _decode(resp);
  if (body['product'] != 'nexdesk') {
    throw NxApiException(nxT('srv_not_nexdesk'));
  }
  return (body['key'] ?? '').toString();
}

Future<Map<String, dynamic>> nxAdminCall(String method, String path,
        [Map<String, dynamic>? body]) =>
    _authed(method, '/api/nx/admin$path', body);

Future<Map<String, dynamic>> _authed(String method, String path,
    [Map<String, dynamic>? body]) async {
  final api = await bind.mainGetApiServer();
  if (api.isEmpty) throw NxSignedOut();
  final headers = getHttpHeaders();
  headers['Content-Type'] = 'application/json';
  final uri = Uri.parse('$api$path');
  final http.Response resp;
  switch (method) {
    case 'POST':
      resp = await http.post(uri, headers: headers, body: jsonEncode(body));
    case 'PUT':
      resp = await http.put(uri, headers: headers, body: jsonEncode(body));
    case 'DELETE':
      resp = await http.delete(uri, headers: headers);
    default:
      resp = await http.get(uri, headers: headers);
  }
  if (resp.statusCode == 401) throw NxSignedOut();
  return _decode(resp);
}

/// Devices the signed-in account can see, as the server lists them, and
/// computers waiting for me through my assist and help links.
Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>, int)>
    nxFetchDevices() async {
  final body = await _authed('GET', '/api/nx/devices');
  List<Map<String, dynamic>> list(String key) =>
      (body[key] as List? ?? []).whereType<Map<String, dynamic>>().toList();
  final now = body['server_time'];
  return (
    list('devices'),
    list('guests'),
    now is int ? now : DateTime.now().millisecondsSinceEpoch ~/ 1000
  );
}

Future<void> nxRenameDevice(String id, String alias) => _authed(
    'PUT', '/api/nx/devices/${Uri.encodeComponent(id)}', {'alias': alias});

/// Removes the device from the account (it is no longer listed).
Future<void> nxReleaseDevice(String id) =>
    _authed('DELETE', '/api/nx/devices/${Uri.encodeComponent(id)}');

const _kDeviceKey = 'nx-device-key';
const _kDeviceKeySent = 'nx-device-key-sent';

/// Makes this computer's device key if it has none, and gives it to the
/// signed-in account's server once (see OPTION_DEVICE_KEY in
/// src/nexdesk.rs). Failures are retried on the next refresh.
Future<void> nxSyncDeviceKey(String host, String user) async {
  if (host.isEmpty || user.isEmpty) return;
  var key = bind.mainGetOptionSync(key: _kDeviceKey);
  if (key.length < 32) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
    final r = Random.secure();
    key = List.generate(48, (_) => chars[r.nextInt(chars.length)]).join();
    await bind.mainSetOption(key: _kDeviceKey, value: key);
  }
  final id = await bind.mainGetMyId();
  final mark = '$host|$user|$id|${key.substring(key.length - 8)}';
  if (bind.mainGetLocalOption(key: _kDeviceKeySent) == mark) return;
  try {
    await nxApiCall(
        'PUT', '/api/nx/devices/${Uri.encodeComponent(id)}/key', {'key': key});
    await bind.mainSetLocalOption(key: _kDeviceKeySent, value: mark);
  } catch (_) {
    // Not claimed yet, or offline: next time.
  }
}
