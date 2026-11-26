import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'widgets.dart';

/// Opens the phone's dialer with [phone] filled in.
Future<void> callNumber(BuildContext context, String? phone) =>
    _open(context, phone, (p) => Uri(scheme: 'tel', path: p), 'No phone number for this person');

/// Opens the messaging app to text [phone].
Future<void> textNumber(BuildContext context, String? phone) =>
    _open(context, phone, (p) => Uri(scheme: 'sms', path: p), 'No phone number for this person');

/// Opens Google Maps (app or website) at a point.
Future<void> openMap(BuildContext context, double latitude, double longitude) async {
  final uri = Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': '$latitude,$longitude',
  });
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showSnack(context, "Couldn't open maps", error: true);
}

/// Opens Google Maps searching for an address.
Future<void> openAddressInMap(BuildContext context, String address) async {
  final uri = Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': address});
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showSnack(context, "Couldn't open maps", error: true);
}

Future<void> _open(
  BuildContext context,
  String? phone,
  Uri Function(String phone) build,
  String missing,
) async {
  final number = (phone ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
  if (number.isEmpty) {
    showSnack(context, missing, error: true);
    return;
  }
  final ok = await launchUrl(build(number));
  if (!ok && context.mounted) showSnack(context, "Couldn't open the phone app", error: true);
}
