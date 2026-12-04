import 'dart:async';
import 'dart:io';

/// Lightweight reachability check before social sign-in sheets.
Future<bool> isAuthOnline({
  Duration timeout = const Duration(seconds: 3),
  String host = 'firebase.google.com',
}) async {
  try {
    final results = await InternetAddress.lookup(host).timeout(timeout);
    return results.isNotEmpty && results.first.rawAddress.isNotEmpty;
  } on SocketException {
    return false;
  } on TimeoutException {
    return false;
  } catch (_) {
    return false;
  }
}
