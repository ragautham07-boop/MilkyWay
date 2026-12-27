// Delivery staff interface: deliveries, calendar, profile and driving licence.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'auth_screens.dart';
import 'milkway_app.dart';

String dayId(DateTime d) => d.toIso8601String().substring(0, 10);

const _menu = [
  (Icons.home_outlined, 'Dashboard Overview'),
  (Icons.map_outlined, 'Today\'s Route'),
  (Icons.navigation_outlined, 'Live Navigation Map'),
  (Icons.inventory_2_outlined, 'Crates & Inventory Stock'),
  (Icons.attach_money, 'Earnings & Incentives'),
  (Icons.calendar_today_outlined, 'Attendance & Shifts'),
  (Icons.badge_outlined, 'Profile & Licence'),
  (Icons.headset_mic_outlined, 'Dispatch Support'),
];

class StaffHome extends StatefulWidget {
  const StaffHome({super.key});
  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  int tab = 0;
  String? view; // the count that was opened, or null for the overview
  DateTime date = DateTime.now();
  final done = <String>{};
  Map<String, dynamic> me = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      me = (await users.doc(uid).get()).data() ?? {};
      for (final c in store.customers) {
        final d = await users.doc(c.id).collection('deliveries').doc(dayId(DateTime.now())).get();
        if (d.exists) done.add(c.id);
      }
    } catch (e) {
      if (mounted) toast(context, 'Could not load: $e');
    }
    if (mounted) setState(() {});
  }

  Future<void> deliver(Customer c) async {
    final code = await ask(context, 'Enter customer OTP');
    if (code == null || code.isEmpty) return;
    try {
      // The security rules accept this only if the OTP matches the customer's.
      await users.doc(c.id).collection('deliveries').doc(dayId(DateTime.now())).set({'otp': code, 'by': uid});
      if (mounted) setState(() => done.add(c.id));
    } catch (e) {
      if (mounted) toast(context, 'Not accepted. Check the OTP. ($e)');
    }
  }

  Future<void> edit(String title, Map<String, String> fields, {bool submit = false}) async {
    final values = {for (final k in fields.keys) k: '${me[k] ?? ''}'};
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final f in fields.entries)
              TextFormField(
                  initialValue: values[f.key],
                  decoration: InputDecoration(labelText: f.value),
                  onChanged: (v) => values[f.key] = v.trim()),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(submit ? 'Submit for review' : 'Save')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (values.values.any((v) => v.isEmpty)) return toast(context, 'Please fill all fields');
    try {
      await users.doc(uid).update({...values, if (submit) 'submitted': true});
      store.staffName = values['name'] ?? store.staffName;
      store.staffPhone = values['phone'] ?? store.staffPhone;
      if (mounted) setState(() => me = {...me, ...values, if (submit) 'submitted': true});
    } catch (e) {
      if (mounted) toast(context, 'Not saved: $e');
    }
  }

  Widget box(List<Widget> children) => Card(
      color: Colors.white,
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)));

  Widget info(String label, Object? value) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: const TextStyle(fontSize: 13, color: Colors.black54)),
      subtitle: Text('${value ?? 'Not given'}', style: const TextStyle(fontSize: 17, color: Colors.black)));

  Widget title(IconData icon, String text) => Row(children: [
        Icon(icon, color: green),
        const SizedBox(width: 8),
        Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ]);

  List<Customer> due(DateTime d) => store.customers.where((c) => c.route == store.staffRoute && c.packets(key(d)) > 0).toList();

  List<Widget> content(bool wide) {
    if (tab <= 1) {
      final all = due(DateTime.now());
      final delivered = all.where((c) => done.contains(c.id)).toList();
      final pending = all.where((c) => !done.contains(c.id)).toList();
      final list = view == 'Delivered' ? delivered : view == 'Pending' ? pending : all;
      return [
        if (tab == 0 && view == null)
          Card(
              color: const Color(0xFFEFF7EC),
              child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Wrap(alignment: WrapAlignment.spaceAround, spacing: 32, runSpacing: 12, children: [
                    count(Icons.location_on_outlined, 'Stops today', all.length),
                    count(Icons.check_circle_outline, 'Delivered', delivered.length),
                    count(Icons.schedule, 'Pending', pending.length),
                  ])))
        else if (view != null)          Row(children: [
            TextButton.icon(onPressed: () => setState(() => view = null), icon: const Icon(Icons.arrow_back), label: const Text('Back')),
            Text('$view (${list.length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ]),
        if (list.isEmpty) box([const Text('Nothing here yet.')]),
        drop<String>(store.staffRoute, routes, (v) => setState(() => store.staffRoute = v)),
        if (tab == 1 || view != null)
        for (final c in list)
          box([
            Text('${c.name} • ${c.mixOn(key(DateTime.now())).keys.map((k) => k.split('|').first).toSet().join(' + ')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text('${c.packets(key(DateTime.now()))} packets: ${c.mixOn(key(DateTime.now())).entries.map((e) => '${e.key.split('|')[0]} ${e.value} x ${e.key.split('|')[1]} ${e.key.split('|')[2]} ml').join(', ')}\n${c.phone}\n${c.address}\nMap: ${c.lat}, ${c.lng}${c.instructions.isEmpty ? '' : '\nNote: ${c.instructions}'}'),
            const SizedBox(height: 8),
            done.contains(c.id)
                ? const Text('✓ Delivered', style: TextStyle(color: green, fontWeight: FontWeight.bold))
                : FilledButton(onPressed: () => deliver(c), child: const Text('Deliver with OTP')),
          ]),
      ];
    }
    if (tab == 5) {
      final list = due(date);
      return [
        box([
          CalendarDatePicker(
              initialDate: date,
              firstDate: DateTime(2026),
              lastDate: DateTime(2030),
              onDateChanged: (v) => setState(() => date = v)),
        ]),
        Text('${key(date)}: ${list.length} stops on ${store.staffRoute}'),
        for (final c in list) box([Text('${c.name} • ${c.packets(key(date))} x ${c.ml} ml ${c.product} • ${c.slot}')]),
      ];
    }
    if (tab == 2) {
      final list = due(DateTime.now());
      return [
        if (list.isEmpty) box([const Text('No stops today.')]),
        for (final c in list)
          box([
            Text('${c.name}\n${c.address}'),
            TextButton.icon(
                icon: const Icon(Icons.navigation),
                label: const Text('Navigate in Google Maps'),
                onPressed: () => launchUrl(Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': c.lat.isEmpty || c.lng.isEmpty ? c.address : '${c.lat},${c.lng}'}), mode: LaunchMode.externalApplication)),
          ]),
      ];
    }
    if (tab == 3) {
      final stock = <String, int>{};
      for (final c in due(DateTime.now())) {
        final today = key(DateTime.now());
        var rest = c.packets(today); // extras are counted as the main packet
        final own = c.dayMix[today] ?? c.mix;
        if (own.isNotEmpty && (c.dayMix[today] != null || !c.baseOff.contains(today))) {
          for (final e in own.entries) {
            final p = e.key.split('|');
            stock['${p[1]} ${p[2]} ml'] = (stock['${p[1]} ${p[2]} ml'] ?? 0) + e.value;
            rest -= e.value;
          }
        }
        final item = '${c.product} ${c.ml} ml';
        if (rest > 0) stock[item] = (stock[item] ?? 0) + rest;
      }
      return [
        box([
          const Text('Packets to load today', style: TextStyle(fontWeight: FontWeight.bold)),
          if (stock.isEmpty) const Text('Nothing to load.'),
          for (final s in stock.entries) Text('${s.key}: ${s.value}'),
        ]),
      ];
    }
    if (tab == 4) return [box([const Text('Earnings and incentives are not available yet.')])];
    if (tab == 7) {
      return [
        box([const Text('Wrong OTP: ask the customer to open today\'s date in their calendar.\n\nWrong address or route problem: contact your admin.')]),
      ];
    }
    final profile = box([
      title(Icons.person_outline, 'Staff Profile'),
      info('Name', me['name']),
      info('Mobile', me['phone']),
      info('Email', me['email']),
      OutlinedButton.icon(
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit Profile'),
          onPressed: () => edit('Edit profile', {'name': 'Name', 'phone': 'Mobile'})),
    ]);
    final licence = box([
      title(Icons.badge_outlined, 'Driving Licence'),
      info('Licence number', me['licence'] == null ? null : '•••••••••'),
      info('Vehicle class', me['vehicle']),
      info('Expiry date', me['expiry']),
      info('Documents', 'Upload not available yet'),
      if (me['submitted'] == true) const Text('Submitted to admin'),
      if (me['correction'] != null) Text('Admin asks: ${me['correction']}'),
      OutlinedButton(
          onPressed: () => edit('Driving licence',
              {'licence': 'Licence number', 'vehicle': 'Vehicle class', 'expiry': 'Expiry (dd-mm-yyyy)'},
              submit: true),
          child: const Text('Update and submit')),
    ]);
    return [
      wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: profile), Expanded(child: licence)])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [profile, licence]),
    ];
  }

  Widget count(IconData icon, String label, int value) => InkWell(
      onTap: () => setState(() => view = label),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: green),
            const SizedBox(width: 8),
            Text('$label  '),
            Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const Icon(Icons.chevron_right),
          ])));

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final side = ListView(padding: const EdgeInsets.all(12), children: [
      ClipRect(
          child: Align(
              widthFactor: .86,
              heightFactor: .22,
              child: Image.asset('assets/milkyway_logo_white.png',
                  width: 250,
                  errorBuilder: (_, __, ___) => const Text('Milkyway', style: TextStyle(color: Colors.white, fontSize: 28))))),
      const Text('• Delivery Staff', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
      const Divider(color: Colors.white24, height: 28),
      ListTile(
        leading: CircleAvatar(
            backgroundColor: const Color(0xFFD7EBD9),
            child: Text(store.staffName.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join())),
        title: Text(store.staffName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        subtitle: Text('ID: STF-${uid.substring(0, 6).toUpperCase()}\n${store.staffRoute} Driver • ${me['vehicle'] ?? 'Vehicle not given'}',
            style: const TextStyle(color: Colors.white70)),
      ),
      const Divider(color: Colors.white24, height: 28),
      for (var i = 0; i < _menu.length; i++)
        ListTile(
            leading: Icon(_menu[i].$1),
            title: Text(i == 1 ? '${_menu[i].$2} (${due(DateTime.now()).length} Stops)' : _menu[i].$2),
            iconColor: Colors.white,
            textColor: Colors.white,
            selected: tab == i,
            selectedColor: Colors.white,
            selectedTileColor: Colors.white24,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            onTap: () {
              setState(() {
                tab = i;
                view = null;
              });
              if (!wide) Navigator.pop(context);
            }),
      ListTile(
          iconColor: Colors.white,
          textColor: Colors.white,
          leading: const Icon(Icons.logout),
          title: const Text('Logout'),
          onTap: () {
            if (!wide) Navigator.pop(context);
            Navigator.pop(context);
          }),
    ]);
    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F0),
      appBar: wide ? null : AppBar(backgroundColor: Colors.white, title: const Text('Milkyway Staff')),
      drawer: wide ? null : Drawer(backgroundColor: green, child: SafeArea(child: side)),
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (wide) SizedBox(width: 270, child: Material(color: green, child: side)),
        Expanded(
            child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(_menu[tab].$2, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          ...content(wide),
        ])),
      ]),
    );
  }
}
