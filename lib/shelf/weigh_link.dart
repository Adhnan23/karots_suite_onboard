import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// The shop's Weigh & print page (the suite's /weigh, its own sign-in).
Uri weighUrl(String address) => Uri.parse('${address.endsWith('/') ? address.substring(0, address.length - 1) : address}/weigh');

/// Opens Weigh & print in the phone's browser; says so when it can't.
Future<void> openWeigh(BuildContext context, String address) async {
  final messenger = ScaffoldMessenger.of(context);
  var ok = false;
  try {
    ok = await launchUrl(weighUrl(address), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok) messenger.showSnackBar(const SnackBar(content: Text("Couldn't open the browser")));
}
