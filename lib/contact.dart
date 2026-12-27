// Email-or-mobile logins, and finding a map pin from a typed address.
import 'dart:convert';
import 'package:http/http.dart' as http;

/// Firebase logins need an email, so a mobile number gets a placeholder one.
/// Returns '' if the input is neither an email nor a 10-digit mobile number.
String loginEmail(String input) {
  final text = input.trim();
  if (text.contains('@')) return text;
  var digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 12 && digits.startsWith('91')) digits = digits.substring(2);
  return digits.length == 10 ? '$digits@phone.milkyway.app' : '';
}

/// Looks up an address with OpenStreetMap. If the full address is unknown,
/// the first parts (door number, street) are dropped to find the area.
Future<({String lat, String lng, bool exact})?> findPin(String address) async {
  final parts = address.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
  for (var skip = 0; skip < parts.length && skip < 4; skip++) {
    if (skip > 0) await Future.delayed(const Duration(seconds: 1)); // service limit
    final reply = await http
        .get(Uri.https('nominatim.openstreetmap.org', '/search',
            {'format': 'jsonv2', 'limit': '1', 'countrycodes': 'in', 'q': parts.sublist(skip).join(', ')}))
        .timeout(const Duration(seconds: 10));
    if (reply.statusCode != 200) return null;
    final found = jsonDecode(utf8.decode(reply.bodyBytes)) as List;
    if (found.isNotEmpty) return (lat: '${found[0]['lat']}', lng: '${found[0]['lon']}', exact: skip == 0);
  }
  return null;
}
