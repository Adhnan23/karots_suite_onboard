import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Where this build's published note lives (`…/apps/<app>/latest.json`) and its own build number: baked in by the
/// Publish apps workflow (APP-1). A build without them (this PC) never checks.
const noteUrl = String.fromEnvironment('KAROTS_UPDATE_URL');
const ownBuild = int.fromEnvironment('KAROTS_BUILD');

/// A newer published version for this platform (APP-2).
class Offer {
  final String version, url, sha256;
  const Offer(this.version, this.url, this.sha256);
}

String? get platformKey => kIsWeb
    ? null
    : Platform.isAndroid
    ? 'android'
    : Platform.isWindows
    ? 'windows'
    : Platform.isLinux
    ? 'linux'
    : null;

/// The offer in [note] for [platform] when its build is above [own]; null for anything else, a bad note included.
Offer? offerFrom(String note, {required String noteUrl, required int own, required String platform}) {
  try {
    final m = jsonDecode(note) as Map<String, dynamic>;
    final build = m['build'], version = m['version'], f = (m['files'] as Map?)?[platform];
    if (build is! int || build <= own || version is! String || f is! Map) return null;
    final file = f['file'], sha = f['sha256'];
    if (file is! String || file.isEmpty || file.contains('/') || sha is! String || sha.length != 64) return null;
    return Offer(version, Uri.parse(noteUrl).resolve(file).toString(), sha);
  } catch (_) {
    return null;
  }
}

/// Reads the note: offline or anything wrong → null, and the app works on.
Future<Offer?> checkForUpdate({http.Client? client}) async {
  final platform = platformKey;
  if (noteUrl.isEmpty || ownBuild <= 0 || platform == null) return null;
  final c = client ?? http.Client();
  try {
    final r = await c.get(Uri.parse(noteUrl), headers: {'Cache-Control': 'no-cache'}).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return null;
    return offerFrom(r.body, noteUrl: noteUrl, own: ownBuild, platform: platform);
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}
