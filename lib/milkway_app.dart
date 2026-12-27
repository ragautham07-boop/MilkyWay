// MilkWay demo: one app, three roles. Data is in memory and resets on restart.
import 'dart:math';
import 'package:flutter/material.dart';

const routes = ['Route 1', 'Route 2', 'Route 3'];
// Short Customer ID shown to people, made from the Firebase user id.
String custId(String uid) => 'CUS-${uid.length > 6 ? uid.substring(0, 6).toUpperCase() : uid}';
const cities = ['Tamil Nadu - Chennai', 'Tamil Nadu - Coimbatore', 'Karnataka - Bengaluru'];

class Product {
  Product(this.name, this.color, {this.active = true});
  final String name;
  final Color color;
  bool active;
  final Set<String> areas = {...cities};
}

class Customer {
  Customer(this.id);
  final String id;
  String name = '', phone = '', email = '', address = '', lat = '', lng = '';
  String altPhone = '', instructions = '';
  String city = cities.first, route = routes.first, product = 'Blue', slot = 'Morning';
  int ml = 500, qty = 1;
  Map<String, bool> productStatus = {}; // set by admin on the rate card
  bool canBuy(Product p) => productStatus[p.name] ?? (p.active && p.areas.contains(city));
  Map<String, int> mix = {}; // usual packets, key 'slot|product|ml'
  final dayMix = <String, Map<String, int>>{}; // packets changed for one date
  Map<String, int> mixOn(String d) => dayMix[d] ?? (mix.isEmpty ? {'$slot|$product|$ml': qty} : mix);
  String get slots => mix.isEmpty ? slot : mix.keys.map((k) => k.split('|').first).toSet().join(' + ');
  String get planText => mix.isEmpty
      ? '$qty x $ml ml $product'
      : mix.entries.map((e) {
          final p = e.key.split('|');
          return '${p[0]}: ${e.value} x ${p[1]} ${p[2]} ml';
        }).join(', ');
  bool approved = false;
  Map<String, String>? pending; // address change waiting for admin
  final extra = <String, int>{};
  final moreSlots = <String, Set<String>>{}; // extra delivery times per date
  final skipped = <String>{};
  final baseOff = <String>{}; // dates where the usual time slot is switched off
  final delivered = <String>{};
  final otps = <String, String>{};
  String otp(String d) => otps.putIfAbsent(d, () => '${1000 + Random().nextInt(9000)}');
  int packets(String d) => skipped.contains(d)
      ? 0
      : dayMix[d] != null
          ? dayMix[d]!.values.fold(0, (a, b) => a + b)
          : (baseOff.contains(d) ? 0 : qty) + (extra[d] ?? 0) + (moreSlots[d]?.length ?? 0);
}

class Store extends ChangeNotifier {
  final products = [
    Product('Violet', Colors.deepPurple),
    Product('Blue', Colors.blue),
    Product('Orange', Colors.orange),
    Product('Green', Colors.green, active: false),
  ];
  final customers = [
    Customer('CUS-1001')
      ..name = 'Ramesh Kumar'
      ..phone = '9876543210'
      ..address = 'Tambaram, Chennai'
      ..lat = '12.9249'
      ..lng = '80.1000'
      ..qty = 2
      ..approved = true,
  ];
  String staffName = 'Delivery Staff', staffPhone = '9000000000', staffRoute = routes.first;
  void change(VoidCallback f) {
    f();
    notifyListeners();
  }
}

final store = Store();

String key(DateTime d) => '${d.day}/${d.month}/${d.year}';
// Changes close at 8 PM on the previous day.
bool open(DateTime d) => DateTime.now().isBefore(DateTime(d.year, d.month, d.day - 1, 20));

void toast(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));

Future<String?> ask(BuildContext c, String title) {
  var value = '';
  return showDialog<String>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(autofocus: true, onChanged: (v) => value = v),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, value.trim()), child: const Text('OK')),
      ],
    ),
  );
}

Widget drop<T>(T value, List<T> items, ValueChanged<T> onChanged) => DropdownButton<T>(
      value: value,
      isExpanded: true,
      items: [for (final i in items) DropdownMenuItem(value: i, child: Text('$i'))],
      onChanged: (v) => onChanged(v as T),
    );

class MilkWayApp extends StatelessWidget {
  const MilkWayApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MilkWay',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xFF176B35)),
        home: const Login(),
      );
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  String user = '', pass = '';

  void go(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  void login() {
    final found = store.customers
        .where((c) => c.id == user.toUpperCase() || (user == 'customer' && c.id == 'CUS-1001'));
    if (pass != '1234') {
      toast(context, 'Wrong password');
    } else if (user == 'admin') {
      go(const Shell(role: 'Admin'));
    } else if (user == 'staff') {
      go(const Shell(role: 'Staff'));
    } else if (found.isNotEmpty) {
      go(Shell(role: 'Customer', customer: found.first));
    } else {
      toast(context, 'User not found');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SizedBox(
            width: 340,
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
              const Text('MilkWay', textAlign: TextAlign.center, style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold)),
              TextField(decoration: const InputDecoration(labelText: 'User: admin, staff or customer'), onChanged: (v) => user = v.trim()),
              TextField(decoration: const InputDecoration(labelText: 'Password (demo: 1234)'), obscureText: true, onChanged: (v) => pass = v),
              const SizedBox(height: 16),
              FilledButton(onPressed: login, child: const Text('Login')),
              TextButton(
                onPressed: () => go(Scaffold(
                    appBar: AppBar(title: const Text('New customer')),
                    body: ProfileForm(Customer('CUS-${1001 + store.customers.length}'), isNew: true))),
                child: const Text('New customer? Register'),
              ),
            ]),
          ),
        ),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.role, this.customer});
  final String role;
  final Customer? customer;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    final names = switch (widget.role) {
      'Admin' => ['Requests', 'Customers', 'Products'],
      'Staff' => ['Deliveries', 'Profile'],
      _ => ['Plan', 'Calendar', 'Profile'],
    };
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text('${widget.role} - ${names[tab]}${c == null ? '' : ' • ${custId(c.id)}'}')),
        body: switch (widget.role) {
          'Admin' => [requests, customers, products][tab](),
          'Staff' => [deliveries, staffProfile][tab](),
          _ => !c!.approved
              ? const Center(child: Text('Waiting for admin approval'))
              : [() => plan(c), () => calendar(c), () => ProfileForm(c)][tab](),
        },
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: [for (final n in names) NavigationDestination(icon: const Icon(Icons.circle_outlined), label: n)],
        ),
      ),
    );
  }

  Widget page(List<Widget> children) => ListView(padding: const EdgeInsets.all(16), children: children);

  // ----- Customer -----
  Widget plan(Customer c) => page([
        const Text('Daily milk packet (changes apply to all undelivered days)'),
        for (final p in store.products)
          ListTile(
            leading: CircleAvatar(backgroundColor: p.color),
            title: Text(p.name),
            subtitle: p.active && p.areas.contains(c.city) ? null : const Text('Not available'),
            trailing: c.product == p.name ? const Icon(Icons.check_circle) : null,
            enabled: p.active && p.areas.contains(c.city),
            onTap: () => store.change(() => c.product = p.name),
          ),
        drop<int>(c.ml, const [500, 1000], (v) => store.change(() => c.ml = v)),
        drop<String>(c.slot, const ['Morning', 'Evening'], (v) => store.change(() => c.slot = v)),
        drop<int>(c.qty, const [1, 2, 3, 4, 5], (v) => store.change(() => c.qty = v)),
      ]);

  Widget calendar(Customer c) => page([
        for (var i = 0; i < 14; i++) day(c, DateTime.now().add(Duration(days: i))),
      ]);

  Widget day(Customer c, DateTime date) {
    final d = key(date);
    final can = open(date);
    return Card(
      child: ListTile(
        title: Text('$d : ${c.packets(d)} x ${c.ml} ml ${c.product}'),
        subtitle: Text(c.delivered.contains(d)
            ? 'Delivered'
            : d == key(DateTime.now())
                ? 'Delivery OTP: ${c.otp(d)}'
                : can ? '${c.extra[d] ?? 0} extra' : 'Locked after 8 PM'),
        trailing: !can
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    tooltip: 'Remove extra',
                    icon: const Icon(Icons.remove),
                    onPressed: (c.extra[d] ?? 0) > 0 ? () => store.change(() => c.extra[d] = c.extra[d]! - 1) : null),
                IconButton(tooltip: 'Add extra', icon: const Icon(Icons.add), onPressed: () => store.change(() => c.extra[d] = (c.extra[d] ?? 0) + 1)),
                TextButton(
                    onPressed: () => store.change(() => c.skipped.contains(d) ? c.skipped.remove(d) : c.skipped.add(d)),
                    child: Text(c.skipped.contains(d) ? 'Resume' : 'Skip')),
              ]),
      ),
    );
  }

  // ----- Delivery staff (customer details are read only) -----
  Widget deliveries() {
    final d = key(DateTime.now());
    final list = store.customers.where((c) => c.approved && c.route == store.staffRoute && c.packets(d) > 0);
    return page([
      drop<String>(store.staffRoute, routes, (v) => store.change(() => store.staffRoute = v)),
      for (final c in list)
        Card(
          child: ListTile(
            title: Text('${c.name} (${c.id}) - ${c.slot}'),
            subtitle: Text('${c.packets(d)} x ${c.ml} ml ${c.product}\n${c.address}\nMap: ${c.lat}, ${c.lng}'),
            trailing: c.delivered.contains(d)
                ? const Text('Delivered')
                : FilledButton(
                    child: const Text('Deliver'),
                    onPressed: () async {
                      final code = await ask(context, 'Enter customer OTP');
                      if (code == null || !mounted) return;
                      if (code == c.otp(d)) {
                        store.change(() => c.delivered.add(d));
                      } else {
                        toast(context, 'Wrong OTP');
                      }
                    }),
          ),
        ),
    ]);
  }

  Widget staffProfile() => page([
        TextFormField(initialValue: store.staffName, decoration: const InputDecoration(labelText: 'Name'), onChanged: (v) => store.staffName = v),
        TextFormField(initialValue: store.staffPhone, decoration: const InputDecoration(labelText: 'Phone'), onChanged: (v) => store.staffPhone = v),
      ]);

  // ----- Admin -----
  Widget requests() => page([
        for (final c in store.customers.where((c) => !c.approved || c.pending != null))
          Card(
            child: ListTile(
              title: Text('${c.name} (${c.id}) - ${c.approved ? 'Address change' : 'New registration'}'),
              subtitle: Text('${c.pending?['address'] ?? c.address}\nMap: ${c.pending?['lat'] ?? c.lat}, ${c.pending?['lng'] ?? c.lng}\nRoute: ${c.pending?['route'] ?? c.route}'),
              trailing: Wrap(children: [
                TextButton(
                    onPressed: () => store.change(() => c.approved ? c.pending = null : store.customers.remove(c)),
                    child: const Text('Reject')),
                FilledButton(
                    onPressed: () => store.change(() {
                          final p = c.pending;
                          if (p != null) {
                            c.address = p['address']!;
                            c.lat = p['lat']!;
                            c.lng = p['lng']!;
                            c.city = p['city']!;
                            c.route = p['route']!;
                          }
                          c.pending = null;
                          c.approved = true;
                        }),
                    child: const Text('Approve')),
              ]),
            ),
          ),
      ]);

  Widget customers() => page([
        for (final c in store.customers)
          ListTile(
            title: Text('${c.name} (${c.id})'),
            subtitle: Text('${c.phone} - ${c.route}'),
            trailing: const Icon(Icons.edit),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(c.id)), body: ProfileForm(c, isAdmin: true)))),
          ),
      ]);

  Widget products() => page([
        for (final p in store.products) ...[
          SwitchListTile(
              secondary: CircleAvatar(backgroundColor: p.color),
              title: Text(p.name),
              value: p.active,
              onChanged: (v) => store.change(() => p.active = v)),
          Wrap(spacing: 8, children: [
            for (final a in cities)
              FilterChip(label: Text(a), selected: p.areas.contains(a), onSelected: (v) => store.change(() => v ? p.areas.add(a) : p.areas.remove(a))),
          ]),
        ],
      ]);
}

class ProfileForm extends StatefulWidget {
  const ProfileForm(this.c, {super.key, this.isAdmin = false, this.isNew = false});
  final Customer c;
  final bool isAdmin, isNew;
  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  late final c = widget.c;
  late final data = {
    'name': c.name, 'phone': c.phone, 'email': c.email, 'address': c.address,
    'lat': c.lat, 'lng': c.lng, 'city': c.city, 'route': c.route,
    // The admin reviews the requested change, not the old saved values.
    if (widget.isAdmin && c.pending != null)
      for (final k in ['address', 'lat', 'lng', 'city', 'route'])
        if (c.pending![k] != null) k: c.pending![k]!,
  };

  Future<void> save() async {
    if (['name', 'phone', 'address', 'lat', 'lng'].any((k) => data[k]!.trim().isEmpty)) {
      return toast(context, 'Fill name, phone, address and map location');
    }
    final direct = widget.isAdmin || widget.isNew;
    if (!direct && (data['phone'] != c.phone || data['email'] != c.email)) {
      final code = '${1000 + Random().nextInt(9000)}';
      final typed = await ask(context, 'Demo verification code: $code. Type it to confirm');
      if (typed != code || !mounted) return;
    }
    final old = {'address': c.address, 'lat': c.lat, 'lng': c.lng, 'city': c.city, 'route': c.route};
    final moved = old.keys.any((k) => data[k] != old[k]);
    store.change(() {
      c.name = data['name']!;
      c.phone = data['phone']!;
      c.email = data['email']!;
      if (direct) {
        c.address = data['address']!;
        c.lat = data['lat']!;
        c.lng = data['lng']!;
        c.city = data['city']!;
        c.route = data['route']!;
        if (widget.isAdmin) c.pending = null;
        if (widget.isNew) store.customers.add(c);
      } else if (moved) {
        c.pending = Map.of(data);
      }
    });
    toast(context, widget.isNew ? 'Registered. Your login ID is ${c.id}, password 1234' : !direct && moved ? 'Sent to admin for approval' : 'Saved');
    if (widget.isNew || widget.isAdmin) Navigator.pop(context);
  }

  Widget field(String k, String label) =>
      TextFormField(initialValue: data[k], decoration: InputDecoration(labelText: label), onChanged: (v) => data[k] = v);

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        if (widget.isAdmin && c.pending != null)
          const Text('Showing the requested new details. Saving applies them.', style: TextStyle(color: Colors.deepOrange)),
        field('name', 'Name'),
        field('phone', 'Phone'),
        field('email', 'Email'),
        field('address', 'Address'),
        field('lat', 'Latitude (from Google Maps)'),
        field('lng', 'Longitude (from Google Maps)'),
        drop<String>(data['city']!, cities, (v) => setState(() => data['city'] = v)),
        drop<String>(data['route']!, routes, (v) => setState(() => data['route'] = v)),
        const SizedBox(height: 16),
        FilledButton(onPressed: save, child: const Text('Save')),
      ]);
}
