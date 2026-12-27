// New customer sign-up.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'auth_screens.dart';
import 'contact.dart';
import 'milkway_app.dart';

const _plans = {
  'Morning • ½ L': ('Morning', 500, 1),
  'Morning • 1 L': ('Morning', 1000, 1),
  'Morning • 2 L': ('Morning', 1000, 2),
  'Evening • ½ L': ('Evening', 500, 1),
  'Evening • 1 L': ('Evening', 1000, 1),
  'Evening • 2 L': ('Evening', 1000, 2),
};

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final data = <String, String>{'city': cities.first};
  String plan = _plans.keys.first;
  DateTime start = DateTime.now().add(const Duration(days: 1));
  bool hidden = true, busy = false;
  String searched = '';

  /// Sets the map pin once the address has been typed.
  Future<void> pinFromAddress() async {
    final address = v('address');
    if (address.length < 6 || address == searched) return;
    searched = address;
    try {
      final pin = await findPin(address);
      if (!mounted || v('address') != address) return;
      if (pin == null) return toast(context, 'Address not found on the map. Use Set map pin.');
      setState(() {
        data['lat'] = pin.lat;
        data['lng'] = pin.lng;
      });
      if (!pin.exact) toast(context, 'Only your area was found. Please check the pin.');
    } catch (e) {
      if (mounted) toast(context, 'Could not look up the address');
    }
  }
  String v(String k) => (data[k] ?? '').trim();

  Widget field(String k, String label, IconData icon, {TextInputType? type, int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          keyboardType: type,
          obscureText: k == 'password' && hidden,
          maxLines: lines,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
            border: const OutlineInputBorder(),
            suffixIcon: k != 'password'
                ? null
                : IconButton(
                    icon: Icon(hidden ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => hidden = !hidden)),
          ),
          onChanged: (t) => data[k] = t,
        ),
      );

  Future<void> setPin() async {
    final text = await ask(context, 'In Google Maps, right-click your home, click the numbers to copy them, and paste here');
    if (text == null || !mounted) return;
    final parts = text.split(',').map((p) => p.trim()).toList();
    if (parts.length != 2 || parts.any((p) => double.tryParse(p) == null)) {
      return toast(context, 'Use the format 12.9249, 80.1000');
    }
    setState(() {
      data['lat'] = parts[0];
      data['lng'] = parts[1];
    });
  }

  Future<void> submit() async {
    final login = loginEmail(v('email').isNotEmpty ? v('email') : v('phone'));
    if (login.isEmpty) return toast(context, 'Enter a 10-digit mobile number or an email');
    if (['name', 'password', 'address'].any((k) => v(k).isEmpty)) {
      return toast(context, 'Fill name, password and address');
    }
    setState(() => busy = true);
    final auth = FirebaseAuth.instance;
    try {
      final result = await auth.createUserWithEmailAndPassword(email: login, password: data['password']!);
      final uid = result.user!.uid;
      final (slot, ml, qty) = _plans[plan]!;
      final values = Map<String, dynamic>.from(data)..remove('password');
      final c = fromMap(uid, {...values, 'slot': slot, 'ml': ml, 'qty': qty});
      await users.doc(uid).set({
        ...toMap(c),
        'role': 'customer',
        'approved': false,
        'customerId': custId(uid),
        'startDate': key(start),
      });
      await auth.signOut();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (d) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: green, size: 48),
          title: const Text('Account created'),
          content: SelectableText('Your Customer ID\n\n${custId(uid)}\n\nAdmin will verify your address. Log in with your mobile number or email, and your password.', textAlign: TextAlign.center),
          actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('OK'))],
        ),
      );
      if (mounted) Navigator.pop(context);
      return;
    } catch (e) {
      if (mounted) toast(context, e is FirebaseAuthException ? e.message ?? e.code : '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final left = Column(children: [
      field('name', 'Name', Icons.person_outline),
      field('phone', 'Mobile (or email below)', Icons.phone_outlined, type: TextInputType.phone),
      field('email', 'Email (optional if mobile given)', Icons.email_outlined, type: TextInputType.emailAddress),
      field('password', 'Password', Icons.lock_outline),
    ]);
    final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (inside) {
            if (!inside) pinFromAddress();
          },
          child: field('address', 'Delivery address', Icons.location_on_outlined, lines: 2)),
      OutlinedButton.icon(
          onPressed: setPin,
          icon: const Icon(Icons.location_on, color: green),
          label: Text(v('lat').isEmpty ? 'Set map pin (optional)' : 'Pin: ${v('lat')}, ${v('lng')}')),
      drop<String>(data['city']!, cities, (x) => setState(() => data['city'] = x)),
      drop<String>(plan, _plans.keys.toList(), (x) => setState(() => plan = x)),
      ListTile(
          leading: const Icon(Icons.calendar_today_outlined),
          title: const Text('Start date'),
          subtitle: Text(key(start)),
          onTap: () async {
            final picked = await showDatePicker(
                context: context,
                initialDate: start,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 90)));
            if (picked != null && mounted) setState(() => start = picked);
          }),
    ]);
    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F0),
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('Register')),
      body: LayoutBuilder(
        builder: (context, size) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Align(alignment: Alignment.centerLeft, child: logo()),
                    const Text('Create your account', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                    const Text('Register and set up your first delivery'),
                    const SizedBox(height: 18),
                    if (size.maxWidth >= 700)
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: left),
                        const SizedBox(width: 20),
                        Expanded(child: right),
                      ])
                    else ...[left, right],
                    const SizedBox(height: 16),
                    FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                        onPressed: busy ? null : submit,
                        child: Text(busy ? 'Please wait...' : 'Submit')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
