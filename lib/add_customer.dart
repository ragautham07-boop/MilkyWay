// Admin page that creates a new customer, laid out like the customer profile.
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'auth_screens.dart';
import 'contact.dart';
import 'milkway_app.dart';
import 'subscription_plan.dart';

class AddCustomerPage extends StatefulWidget {
  const AddCustomerPage({super.key});
  @override
  State<AddCustomerPage> createState() => _AddCustomerPageState();
}

class _AddCustomerPageState extends State<AddCustomerPage> {
  final data = <String, String>{
    'gender': 'Select', 'city': cities.first, 'route': routes.first,
  };
  final draft = Customer('new-customer'); // holds the plan being chosen
  Map<String, int> plan = {};
  DateTime? dob;
  bool busy = false;
  int version = 0, request = 0, pinVersion = 0;
  String searched = '';

  /// Fills latitude and longitude once the address has been typed.
  Future<void> pinFromAddress() async {
    final address = v('address');
    if (address.length < 6 || address == searched) return;
    searched = address;
    try {
      final pin = await findPin(address);
      if (!mounted || v('address') != address) return;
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
  String v(String k) => (data[k] ?? '').trim();

  int? get age {
    final born = dob;
    if (born == null) return null;
    final now = DateTime.now();
    final before = now.month < born.month || (now.month == born.month && now.day < born.day);
    return now.year - born.year - (before ? 1 : 0);
  }

  /// Fills the address from a pin (OpenStreetMap lookup).
  Future<void> lookup(String lat, String lng) async {
    final id = ++request;
    await Future.delayed(const Duration(seconds: 1));
    if (id != request || !mounted) return;
    try {
      final reply = await http
          .get(Uri.https('nominatim.openstreetmap.org', '/reverse', {'format': 'jsonv2', 'lat': lat, 'lon': lng}))
          .timeout(const Duration(seconds: 10));
      final address = (jsonDecode(utf8.decode(reply.bodyBytes)) as Map)['display_name'] as String?;
      if (id != request || !mounted || address == null) return;
      setState(() {
        data['address'] = address;
        for (final city in cities) {
          if (address.contains(city.split(' - ').last)) data['city'] = city;
        }
        version++;
      });
    } catch (e) {
      if (mounted) toast(context, 'Could not find the address. Please type it.');
    }
  }

  Widget field(String k, String label, {int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: ValueKey(k == 'lat' || k == 'lng' ? '$k$version-$pinVersion' : '$k$version'),
          initialValue: data[k],
          obscureText: k == 'password',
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
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 14),
            ...children,
          ])));

  Future<void> create() async {
    final login = loginEmail(v('email').isNotEmpty ? v('email') : v('phone'));
    final missing = [
      if (v('name').isEmpty) 'name',
      if (login.isEmpty) 'email or 10-digit mobile number',
      if (v('password').length < 6) 'password (6+ characters)',
      if (plan.isEmpty) 'at least one milk packet in the delivery plan',
      if (v('address').isEmpty) 'delivery address',
      if ([v('lat'), v('lng')].any((x) => x.isNotEmpty && double.tryParse(x) == null)) 'valid latitude and longitude (or leave both empty)',
    ];
    if (missing.isNotEmpty) return toast(context, 'Please add: ${missing.join(', ')}');
    if (v('idLast4').isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(v('idLast4'))) {
      return toast(context, 'Aadhaar: enter only the last 4 digits');
    }
    setState(() => busy = true);
    try {
      // A second Firebase app creates the login without signing the admin out.
      final app = Firebase.apps.any((a) => a.name == 'customerCreator')
          ? Firebase.app('customerCreator')
          : await Firebase.initializeApp(name: 'customerCreator', options: Firebase.app().options);
      final auth = FirebaseAuth.instanceFor(app: app);
      final result = await auth.createUserWithEmailAndPassword(email: login, password: data['password']!);
      final uid = result.user!.uid;
      await auth.signOut();
      final first = plan.keys.first.split('|');
      final c = fromMap(uid, {
        ...data,
        'mix': plan,
        'qty': plan.values.fold(0, (a, b) => a + b),
        'slot': first[0],
        'product': first[1],
        'ml': int.parse(first[2]),
        'approved': true,
      });
      await users.doc(uid).set({
        ...toMap(c),
        'role': 'customer',
        'customerId': custId(uid),
        'altPhone': v('altPhone'),
        'instructions': v('instructions'),
        'dob': dob?.toIso8601String().substring(0, 10) ?? '',
        'gender': v('gender'),
        'idLast4': v('idLast4'),
      });
      store.change(() => store.customers.add(c));
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Customer created'),
          content: SelectableText('Customer ID: ${custId(uid)}\nLogin: ${c.email.isEmpty ? c.phone : c.email}\nShare the temporary password with the customer.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('OK'))],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        toast(context, e is FirebaseAuthException ? e.message ?? e.code : 'Could not create: $e');
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    draft.city = data['city']!;
    final left = [
      card(Icons.person_outline, 'Personal information', [
        field('name', 'Full name *'),
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(dob == null ? 'Date of birth: Tap to choose' : 'Date of birth: ${key(dob!)}'),
            subtitle: Text(age == null ? 'Age' : 'Age: $age years'),
            onTap: () async {
              final picked = await showDatePicker(context: context, initialDate: dob ?? DateTime(2000), firstDate: DateTime(1920), lastDate: DateTime.now());
              if (picked != null && mounted) setState(() => dob = picked);
            }),
        select('gender', 'Gender', const ['Select', 'Male', 'Female', 'Other']),
        const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('Enter a mobile number or an email (either one is enough) *')),
        field('phone', 'Mobile number'),
        field('email', 'Email address'),
        field('password', 'Temporary password (6+ characters) *'),
        field('altPhone', 'Alternate phone / emergency contact'),
        field('idLast4', 'Aadhaar: last 4 digits only'),
      ]),
      card(Icons.local_shipping_outlined, 'Delivery details', [
        select('city', 'State - City *', cities),
        select('route', 'Route *', routes),
        field('instructions', 'Delivery instructions', lines: 3),
      ]),
    ];
    final right = [
      card(Icons.location_on_outlined, 'Delivery location', [
        OutlinedButton.icon(
            icon: const Icon(Icons.map, color: green),
            label: const Text('Open Google Maps to find the home'),
            onPressed: () => launchUrl(Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': v('address').isEmpty ? v('city') : v('address')}), mode: LaunchMode.externalApplication)),
        const SizedBox(height: 12),
        TextField(
            decoration: const InputDecoration(labelText: 'Paste copied location here (e.g. 12.9249, 80.1000)', border: OutlineInputBorder()),
            onChanged: (text) {
              final found = RegExp(r'(-?\d{1,3}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)').firstMatch(text);
              if (found == null) return;
              setState(() {
                data['lat'] = found.group(1)!;
                data['lng'] = found.group(2)!;
                version++;
              });
              lookup(found.group(1)!, found.group(2)!);
            }),
        const Text('Address data © OpenStreetMap contributors.', style: TextStyle(fontSize: 12, color: Colors.black54)),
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
          onPressed: busy ? null : create,
          child: Text(busy ? 'Creating...' : 'Create Customer')),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
    ];
    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F0),
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('Add New Customer')),
      body: LayoutBuilder(
        builder: (context, size) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            size.maxWidth >= 800
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...left, ...right]),
            const Padding(
                padding: EdgeInsets.only(top: 16, bottom: 8),
                child: Text('Delivery plan *', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
            SubscriptionPlan(key: const ValueKey('new-plan'), c: draft, onChanged: (m) => plan = m),
            const SizedBox(height: 8),
            FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: busy ? null : create,
                child: Text(busy ? 'Creating...' : 'Create Customer')),
          ]),
        ),
      ),
    );
  }
}
