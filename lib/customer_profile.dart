// Customer profile page.
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'auth_screens.dart';
import 'contact.dart';
import 'milkway_app.dart';

class CustomerProfile extends StatefulWidget {
  const CustomerProfile({super.key, required this.c, this.isAdmin = false});
  final Customer c;
  final bool isAdmin;
  @override
  State<CustomerProfile> createState() => _CustomerProfileState();
}

class _CustomerProfileState extends State<CustomerProfile> {
  Customer get c => widget.c;
  late Map<String, String> data = current();
  int version = 0; // rebuilds the fields after Cancel
  bool busy = false;
  int pinVersion = 0;
  String searched = '';

  /// Fills latitude and longitude once the address has been typed.
  Future<void> pinFromAddress() async {
    final address = (data['address'] ?? '').trim();
    if (address.length < 6 || address == c.address || address == searched) return;
    searched = address;
    try {
      final pin = await findPin(address);
      if (!mounted || (data['address'] ?? '').trim() != address) return;
      if (pin == null) return toast(context, 'Address not found on the map. Paste the location from Google Maps.');
      setState(() {
        data['lat'] = pin.lat;
        data['lng'] = pin.lng;
        pinVersion++;
      });
      if (!pin.exact) toast(context, 'Only the area was found. Check the pin in Google Maps.');
    } catch (e) {
      if (mounted) toast(context, 'Could not look up the address');
    }
  }
  Map<String, String> kyc = {'dob': '', 'gender': 'Select', 'idLast4': ''};

  @override
  void initState() {
    super.initState();
    loadDetails();
  }

  Future<void> loadDetails() async {
    try {
      final m = (await users.doc(c.id).get()).data() ?? {};
      if (!mounted) return;
      setState(() {
        kyc = {'dob': '${m['dob'] ?? ''}', 'gender': '${m['gender'] ?? 'Select'}', 'idLast4': '${m['idLast4'] ?? ''}'};
        data.addAll(kyc);
        // The admin reviews a requested address change, not the old values.
        if (widget.isAdmin) {
          for (final k in ['address', 'lat', 'lng', 'city', 'route']) {
            final asked = c.pending?[k];
            if (asked != null) data[k] = asked;
          }
        }
        version++;
      });
    } catch (e) {
      if (mounted) toast(context, 'Could not load your details: $e');
    }
  }

  int? get age {
    final born = DateTime.tryParse(data['dob'] ?? '');
    if (born == null) return null;
    final now = DateTime.now();
    final before = now.month < born.month || (now.month == born.month && now.day < born.day);
    return now.year - born.year - (before ? 1 : 0);
  }

  Future<void> pickDob() async {
    final picked = await showDatePicker(
        context: context,
        initialDate: DateTime.tryParse(data['dob'] ?? '') ?? DateTime(2000),
        firstDate: DateTime(1920),
        lastDate: DateTime.now());
    if (picked != null && mounted) setState(() => data['dob'] = picked.toIso8601String().substring(0, 10));
  }
  int request = 0;
  String note = '';

  /// Finds the address for a pin, using OpenStreetMap's free lookup service.
  Future<void> lookup(String lat, String lng) async {
    final id = ++request;
    await Future.delayed(const Duration(milliseconds: 1000)); // wait for typing to stop
    if (id != request || !mounted) return;
    setState(() => note = 'Finding address...');
    try {
      final reply = await http
          .get(Uri.https('nominatim.openstreetmap.org', '/reverse', {'format': 'jsonv2', 'lat': lat, 'lon': lng}))
          .timeout(const Duration(seconds: 10));
      if (id != request || !mounted) return;
      final address = reply.statusCode == 200 ? (jsonDecode(utf8.decode(reply.bodyBytes)) as Map)['display_name'] as String? : null;
      if (address == null) throw 'No address';
      setState(() {
        data['address'] = address;
        for (final city in cities) {
          if (address.contains(city.split(' - ').last)) data['city'] = city;
        }
        version++;
        note = 'Address filled in. Check it and add your door number.';
      });
    } catch (e) {
      if (id == request && mounted) setState(() => note = 'Could not find the address. Please type it.');
    }
  }

  Map<String, String> current() => {
        'name': c.name, 'phone': c.phone, 'email': c.email, 'altPhone': c.altPhone,
        'instructions': c.instructions, 'address': c.address, 'lat': c.lat, 'lng': c.lng,
        'city': c.city, 'route': c.route, 'slot': c.slot, ...kyc,
      };

  Future<void> save() async {
    final v = data.map((k, x) => MapEntry(k, x.trim()));
    final required = ['name', 'address'];
    final digits = v['idLast4'] ?? '';
    if ((v['phone']!.isEmpty && v['email']!.isEmpty) ||
        required.any((k) => (v[k] ?? '').isEmpty) ||
        (digits.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(digits)) ||
        [v['lat']!, v['lng']!].any((x) => x.isNotEmpty && double.tryParse(x) == null)) {
      return toast(context, 'Add your name, address, and a mobile number or email');
    }
    if (!widget.isAdmin && (v['phone'] != c.phone || v['email'] != c.email)) {
      final code = '${1000 + Random().nextInt(9000)}';
      final typed = await ask(context, 'Demo verification code: $code. Type it to confirm');
      if (typed != code || !mounted) return;
    }
    setState(() => busy = true);
    try {
      await users.doc(c.id).update({
        'altPhone': v['altPhone'], 'instructions': v['instructions'],
        'dob': v['dob'], 'gender': v['gender'], 'idLast4': v['idLast4'],
      });
      kyc = {'dob': v['dob']!, 'gender': v['gender']!, 'idLast4': v['idLast4']!};
      final moved = v['address'] != c.address || v['lat'] != c.lat || v['lng'] != c.lng || v['city'] != c.city || v['route'] != c.route;
      store.change(() {
        c.altPhone = v['altPhone']!;
        c.instructions = v['instructions']!;
        c.name = v['name']!;
        c.phone = v['phone']!;
        c.email = v['email']!;
        if (widget.isAdmin) {
          c.address = v['address']!;
          c.lat = v['lat']!;
          c.lng = v['lng']!;
          c.city = v['city']!;
          c.route = v['route']!;
          c.pending = null;
        } else if (moved) {
          c.pending = Map.of(v);
        }
      });
      if (mounted) toast(context, moved && !widget.isAdmin ? 'Saved. Address or route change sent to admin' : 'Saved');
    } catch (e) {
      if (mounted) toast(context, 'Not saved: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget field(String k, String label, {int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: ValueKey(k == 'lat' || k == 'lng' ? '$k$version-$pinVersion' : '$k$version'),
          initialValue: data[k],
          maxLines: lines,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          onChanged: (x) => data[k] = x,
        ),
      );

  Widget select(String k, String label, List<String> items) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          child: DropdownButtonHideUnderline(child: drop<String>(data[k]!, items, (x) => setState(() => data[k] = x))),
        ),
      );

  Widget card(IconData icon, String title, List<Widget> children) => Card(
      color: Colors.white,
      child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(icon, color: green),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            ]),
            const SizedBox(height: 14),
            ...children,
          ])));

  Widget chip(String text, Color color) => Chip(label: Text(text), backgroundColor: color);

  @override
  Widget build(BuildContext context) {
    final initials = c.name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    final header = Card(
        color: Colors.white,
        child: Padding(
            padding: const EdgeInsets.all(18),
            child: Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              CircleAvatar(radius: 36, child: Text(initials, style: const TextStyle(fontSize: 24))),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Customer ID: ${custId(c.id)}'),
                if (age != null) Text('Age: $age'),
                Text(c.phone),
                Text(c.email),
              ]),
              chip(c.approved ? 'Approved' : 'Pending approval', const Color(0xFFDFF0DA)),
              chip('${c.route} • ${c.slots}', const Color(0xFFFDEBC4)),
              chip('${c.product} ${c.ml} ml', const Color(0xFFE3F0FB)),
            ])));
    final left = [
      card(Icons.person_outline, 'Personal information', [
        field('name', 'Full name *'),
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text('Date of birth: ${data['dob']!.isEmpty ? 'Tap to choose' : data['dob']}'),
            subtitle: Text(age == null ? 'Age' : 'Age: $age years'),
            onTap: pickDob),
        select('gender', 'Gender', const ['Select', 'Male', 'Female', 'Other']),
        field('phone', 'Mobile number (or email) *'),
        field('email', 'Email address (optional if mobile given)'),
        field('altPhone', 'Alternate phone / emergency contact'),
        field('idLast4', 'Aadhaar: last 4 digits only'),
      ]),
      card(Icons.local_shipping_outlined, 'Delivery details', [
        select('city', 'State - City *', cities),
        select('route', 'Route *', routes),
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('Delivery plan: ${c.planText}\nChange delivery times in the plan section.')),
        field('instructions', 'Delivery instructions', lines: 3),
      ]),
    ];
    final right = [
      card(Icons.location_on_outlined, 'Delivery location', [
        OutlinedButton.icon(
            icon: const Icon(Icons.map, color: green),
            label: const Text('Open Google Maps to find your home'),
            onPressed: () {
              final q = data['address']!.trim().isEmpty ? '${data['lat']},${data['lng']}' : data['address']!;
              launchUrl(Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': q}), mode: LaunchMode.externalApplication);
            }),
        const SizedBox(height: 12),
        TextField(
            decoration: const InputDecoration(labelText: 'Paste copied location here (e.g. 12.9249, 80.1000)', border: OutlineInputBorder()),
            onChanged: (text) {
              final found = RegExp(r'(-?\d{1,3}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)').firstMatch(text);
              if (found == null) return;
              setState(() {
                data['lat'] = found.group(1)!;
                data['lng'] = found.group(2)!;
                version++; // refreshes latitude and longitude below
              });
              lookup(found.group(1)!, found.group(2)!);
            }),
        Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('$note Address data © OpenStreetMap contributors.', style: const TextStyle(fontSize: 12, color: Colors.black54))),
        const SizedBox(height: 12),
        Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (inside) {
              if (!inside) pinFromAddress();
            },
            child: field('address', 'Delivery address *', lines: 2)),
        field('lat', 'Latitude (optional)'),
        field('lng', 'Longitude (optional)'),
      ]),
      FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: busy ? null : save,
          child: Text(busy ? 'Saving...' : 'Save changes')),
      const SizedBox(height: 8),
      OutlinedButton(
          onPressed: () => setState(() {
                data = current();
                version++;
              }),
          child: const Text('Cancel')),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (c.pending != null)
        const Card(color: Color(0xFFFDEBC4), child: Padding(padding: EdgeInsets.all(14), child: Text('Your address or route change is waiting for admin approval.'))),
      header,
      LayoutBuilder(
        builder: (context, size) => size.maxWidth >= 800
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...left, ...right]),
      ),
    ]);
  }
}
