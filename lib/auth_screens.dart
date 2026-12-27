// Welcome screen, Firebase sign-in, registration, and saving of profiles.
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'admin_screen.dart';
import 'customer_home.dart';
import 'staff_home.dart';
import 'milkway_app.dart';
import 'register_screen.dart';

const green = Color(0xFF176B35), cream = Color(0xFFFAF7EC);
CollectionReference<Map<String, dynamic>> get users => FirebaseFirestore.instance.collection('users');

Widget logo() => ClipRect(
      child: Align(
        widthFactor: .86,
        heightFactor: .22,
        child: Image.asset('assets/milkyway_logo_green.png',
            width: 260,
            errorBuilder: (_, __, ___) => const Text('MilkWay', style: TextStyle(fontSize: 32, color: green, fontWeight: FontWeight.bold))),
      ),
    );

Map<String, dynamic> toMap(Customer c) => {
      'name': c.name, 'phone': c.phone, 'email': c.email, 'address': c.address,
      'lat': c.lat, 'lng': c.lng, 'city': c.city, 'route': c.route,
      'product': c.product, 'ml': c.ml, 'qty': c.qty, 'slot': c.slot, 'mix': c.mix,
      'approved': c.approved, 'pending': c.pending,
    };

Customer fromMap(String id, Map<String, dynamic> m) {
  String s(String k, [String d = '']) => '${m[k] ?? d}';
  String pick(String k, List<String> list) => list.contains(m[k]) ? m[k] as String : list.first;
  return Customer(id)
    ..name = s('name')
    ..phone = s('phone')
    ..altPhone = s('altPhone')
    ..instructions = s('instructions')
    ..email = s('email')
    ..address = s('address')
    ..lat = s('lat')
    ..lng = s('lng')
    ..city = pick('city', cities)
    ..route = pick('route', routes)
    ..product = s('product', 'Blue')
    ..ml = m['ml'] == 1000 ? 1000 : 500
    ..qty = (int.tryParse(s('qty', '1')) ?? 1).clamp(1, 160).toInt()
    ..mix = {for (final e in (m['mix'] as Map? ?? const {}).entries) '${e.key}': (e.value as num).toInt()}
    ..slot = const ['Morning', 'Afternoon', 'Evening', 'Night'].contains(m['slot']) ? m['slot'] as String : 'Morning'
    ..productStatus = {
      for (final e in ((m['rateCard'] as Map?)?['status'] as Map? ?? const {}).entries) '${e.key}': e.value == true
    }
    ..approved = m['approved'] == true
    ..pending = m['pending'] == null ? null : Map<String, String>.from(m['pending'] as Map);
}

/// Loads data for the signed-in role, opens the app and saves changes.
Future<void> openApp(BuildContext context, String uid, String role, Map<String, dynamic> me) async {
  store.customers.clear();
  if (role == 'customer') {
    store.customers.add(fromMap(uid, me));
  } else {
    var q = users.where('role', isEqualTo: 'customer');
    if (role == 'staff') q = q.where('approved', isEqualTo: true);
    final result = await q.get();
    for (final d in result.docs) {
      if (d.data()['rejected'] != true) store.customers.add(fromMap(d.id, d.data()));
    }
  }
  if (role == 'staff') {
    final self = fromMap(uid, me);
    store.staffName = self.name;
    store.staffPhone = self.phone;
    store.staffRoute = self.route;
  }
  if (!context.mounted) return;

  final saved = {for (final c in store.customers) c.id: toMap(c)};
  const customerFields = ['name', 'phone', 'email', 'product', 'ml', 'qty', 'slot', 'pending', 'mix'];
  final messenger = ScaffoldMessenger.of(context);
  Future<void> write(String id, Map<String, dynamic> data) => users
      .doc(id)
      .set(data, SetOptions(mergeFields: data.keys.toList()))
      .catchError((Object e) {
        messenger.showSnackBar(SnackBar(content: Text('Not saved: $e')));
      });

  void sync() {
    if (role == 'staff') return;
    for (final c in store.customers) {
      final now = toMap(c);
      final old = saved[c.id] ?? {};
      final diff = <String, dynamic>{
        for (final k in now.keys)
          if (jsonEncode(now[k]) != jsonEncode(old[k]) && (role == 'admin' || customerFields.contains(k))) k: now[k],
      };
      saved[c.id] = now;
      if (diff.isNotEmpty) write(c.id, diff);
    }
    if (role == 'admin') {
      final ids = {for (final c in store.customers) c.id};
      for (final id in saved.keys.where((id) => !ids.contains(id)).toList()) {
        saved.remove(id);
        write(id, {'rejected': true});
      }
    }
  }

  // Load saved extra packets and skipped dates, for every role.
  try {
    for (final c in store.customers) {
      for (final d in (await users.doc(c.id).collection('days').get()).docs) {
        final k = key(DateTime.parse(d.id));
        c.extra[k] = (d.data()['extra'] as num?)?.toInt() ?? 0;
        if (d.data()['skipped'] == true) c.skipped.add(k);
        c.moreSlots[k] = {for (final s in (d.data()['slots'] as List? ?? const [])) if (s != 'Night') '$s'};
        if (d.data()['baseOff'] == true) c.baseOff.add(k);
        final own = d.data()['mix'] as Map?;
        if (own != null) c.dayMix[k] = {for (final e in own.entries) '${e.key}': (e.value as num).toInt()};
      }
    }
  } catch (e) {
    if (context.mounted) toast(context, 'Calendar not loaded: $e');
  }
  if (!context.mounted) return;
  if (role == 'customer') {
    // Publish today's OTP so that staff delivery can be checked against it.
    try {
      final c = store.customers.first;
      final today = DateTime.now();
      final otp = users.doc(uid).collection('otps').doc(dayId(today));
      final found = await otp.get();
      if (found.exists) {
        c.otps[key(today)] = '${found.data()!['code']}';
      } else {
        await otp.set({'code': c.otp(key(today))});
      }
      if ((await users.doc(uid).collection('deliveries').doc(dayId(today)).get()).exists) {
        c.delivered.add(key(today));
      }
    } catch (e) {
      if (context.mounted) toast(context, 'OTP not saved: $e');
    }
    if (!context.mounted) return;
  }
  store.addListener(sync);
  final Widget page = role == 'admin' ? const AdminHome() : role == 'staff' ? const StaffHome() : CustomerHome(c: store.customers.first);
  await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  store.removeListener(sync);
  if (role == 'staff') {
    await write(uid, {'name': store.staffName, 'phone': store.staffPhone, 'route': store.staffRoute});
  }
  await FirebaseAuth.instance.signOut();
}

class Welcome extends StatelessWidget {
  const Welcome({super.key});

  Widget choice(BuildContext context, String role, String label, IconData icon) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: green),
          icon: Icon(icon),
          label: Text(label),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SignIn(role: role))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final card = Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          logo(),
          const Text('Choose how to sign in', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          choice(context, 'admin', 'Admin Login', Icons.shield_outlined),
          choice(context, 'staff', 'Delivery Staff Login', Icons.delivery_dining),
          choice(context, 'customer', 'Customer Login', Icons.group_outlined),
          TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
            child: const Text('New Customer? Register'),
          ),
        ]),
      ),
    );
    const headline = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Fresh milk delivered\nto your home', style: TextStyle(fontSize: 44, height: 1.2, color: Colors.white, fontWeight: FontWeight.bold)),
      SizedBox(height: 12),
      Text('One platform for customers, delivery staff and administrators.', style: TextStyle(color: Colors.white)),
    ]);
    return Scaffold(
      backgroundColor: const Color(0xFF101C3D),
      body: Container(
        constraints: const BoxConstraints.expand(),
        decoration: const BoxDecoration(
          image: DecorationImage(image: AssetImage('assets/clear_bg.png'), fit: BoxFit.cover, alignment: Alignment.bottomLeft),
        ),
        child: LayoutBuilder(builder: (context, size) {
        if (size.maxWidth < 900) {
          return Center(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: card));
        }
        return Row(children: [
          const Expanded(child: Align(alignment: Alignment(0, -.55), child: headline)),
          Expanded(child: Center(child: SingleChildScrollView(child: SizedBox(width: 420, child: card)))),
        ]);
      })),
    );
  }
}

class SignIn extends StatefulWidget {
  const SignIn({super.key, required this.role, this.register = false});
  final String role;
  final bool register;
  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final data = <String, String>{'city': cities.first, 'route': routes.first};
  bool busy = false;
  String v(String k) => (data[k] ?? '').trim();

  Future<void> submit() async {
    final needed = widget.register ? ['email', 'password', 'name', 'phone', 'address', 'lat', 'lng'] : ['email', 'password'];
    if (needed.any((k) => v(k).isEmpty)) return toast(context, 'Please fill all fields');
    setState(() => busy = true);
    final auth = FirebaseAuth.instance;
    try {
      final String uid;
      if (widget.register) {
        final result = await auth.createUserWithEmailAndPassword(email: v('email'), password: data['password']!);
        uid = result.user!.uid;
        final c = fromMap(uid, data);
        await users.doc(uid).set({...toMap(c), 'role': 'customer', 'approved': false});
      } else {
        final result = await auth.signInWithEmailAndPassword(email: v('email'), password: data['password']!);
        uid = result.user!.uid;
      }
      final me = (await users.doc(uid).get()).data();
      if (me == null || me['role'] != widget.role || me['rejected'] == true) {
        throw 'This account cannot use this login.';
      }
      if (widget.role == 'staff' && me['approved'] != true) throw 'Waiting for admin approval.';
      if (!mounted) return;
      await openApp(context, uid, widget.role, me);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      await auth.signOut();
      if (mounted) toast(context, e is FirebaseAuthException ? e.message ?? e.code : '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget field(String k, String label) => TextField(
        obscureText: k == 'password',
        decoration: InputDecoration(labelText: label),
        onChanged: (t) => data[k] = t,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(title: Text(widget.register ? 'New customer' : '${widget.role} login')),
        body: Center(
          child: SizedBox(
            width: 380,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              logo(),
              field('email', 'Email'),
              field('password', 'Password'),
              if (widget.register) ...[
                field('name', 'Name'),
                field('phone', 'Phone'),
                field('address', 'Address'),
                field('lat', 'Latitude (from Google Maps)'),
                field('lng', 'Longitude (from Google Maps)'),
                drop<String>(data['city']!, cities, (x) => setState(() => data['city'] = x)),
              ],
              const SizedBox(height: 16),
              FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Please wait...' : widget.register ? 'Register' : 'Login')),
            ]),
          ),
        ),
      );
}
