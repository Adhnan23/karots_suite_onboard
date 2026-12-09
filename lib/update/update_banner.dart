import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';
import 'package:url_launcher/url_launcher.dart';

import 'update.dart';

/// A strip over the app when a newer version is published (APP-2): Android downloads it, checks its SHA-256 and opens
/// Android's installer; Windows / Linux open the download. Never forced; checked at start and on resume, at most
/// every 6 hours.
class UpdateBanner extends StatefulWidget {
  final Widget child;
  const UpdateBanner({super.key, required this.child});
  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> with WidgetsBindingObserver {
  Offer? offer;
  DateTime? checked;
  String? status; // "Downloading 40%", an error, or null
  bool busy = false, hidden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final now = DateTime.now();
    if (busy || (checked != null && now.difference(checked!) < const Duration(hours: 6))) return;
    checked = now;
    final o = await checkForUpdate();
    if (mounted && o != null) setState(() => offer = o);
  }

  Future<void> _get() async {
    final o = offer!;
    if (!Platform.isAndroid) {
      await launchUrl(Uri.parse(o.url), mode: LaunchMode.externalApplication);
      return;
    }
    setState(() {
      busy = true;
      status = 'Downloading…';
    });
    try {
      await for (final e in OtaUpdate().execute(o.url, destinationFilename: 'karots-update.apk', sha256checksum: o.sha256)) {
        if (!mounted) return;
        setState(
          () => status = switch (e.status) {
            OtaStatus.DOWNLOADING => 'Downloading ${e.value ?? ''}%',
            OtaStatus.INSTALLING || OtaStatus.INSTALLATION_DONE => null,
            OtaStatus.CHECKSUM_ERROR => 'The download was damaged — try again',
            OtaStatus.PERMISSION_NOT_GRANTED_ERROR => 'Allow installing apps from Karots, then try again',
            _ => 'The update didn\'t download — try again',
          },
        );
      }
    } catch (_) {
      if (mounted) setState(() => status = 'The update didn\'t download — try again');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = offer;
    if (o == null || hidden) return widget.child;
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Material(
          color: cs.primaryContainer,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
              child: Row(
                children: [
                  Icon(Icons.system_update, color: cs.onPrimaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(status ?? 'New version ${o.version}', style: TextStyle(color: cs.onPrimaryContainer)),
                  ),
                  if (!busy) TextButton(onPressed: _get, child: Text(Platform.isAndroid ? 'Update' : 'Download')),
                  if (!busy) IconButton(tooltip: 'Later', onPressed: () => setState(() => hidden = true), icon: const Icon(Icons.close)),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: true, child: widget.child),
        ),
      ],
    );
  }
}
