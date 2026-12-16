/// An error from the nexdesk server, with a message for the user.
class NxApiException implements Exception {
  final String message;
  NxApiException(this.message);
  @override
  String toString() => message;
}

/// Thrown when the stored sign-in is no longer accepted by the server.
class NxSignedOut implements Exception {}

/// Calls an admin endpoint: (method, path under /api/nx/admin, body).
typedef NxAdminCall = Future<Map<String, dynamic>>
    Function(String method, String path, [Map<String, dynamic>? body]);
