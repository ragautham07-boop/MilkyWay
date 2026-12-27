// Customer interface, in the same style as the admin and staff screens.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'auth_screens.dart';
import 'customer_calendar.dart';
import 'customer_dashboard.dart';
import 'customer_profile.dart';
import 'staff_home.dart';
import 'subscription_plan.dart';
import 'wallet_page.dart';
import 'milkway_app.dart';

const _menu = [
  (Icons.home_outlined, 'Dashboard Overview'),
  (Icons.sync, 'Subscription Plan'),
  (Icons.calendar_today_outlined, 'Delivery Calendar'),
  (Icons.route_outlined, 'Live Route & Google Map'),
  (Icons.credit_card, 'Wallet & Payments'),
  (Icons.person_outline, 'Profile & Mandatory Info'),
  (Icons.help_outline, 'Help & Support'),
];

class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key, required this.c});
  final Customer c;
  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  int tab = 0;
  Customer get c => widget.c;

  /// Saves extra packets and skip for one date. The rules enforce the 8 PM cut-off.
  Future<void> save(DateTime date) async {
    final d = key(date);
    try {
      await users.doc(c.id).collection('days').doc(dayId(date)).set({'extra': c.extra[d] ?? 0, 'skipped': c.skipped.contains(d), 'slots': (c.moreSlots[d] ?? const <String>{}).toList(), 'baseOff': c.baseOff.contains(d), if (c.dayMix[d] != null) 'mix': c.dayMix[d]});
    } catch (e) {
      if (mounted) toast(context, 'Not saved: $e');
    }
  }

  void change(DateTime date, VoidCallback f) {
    store.change(f);
    save(date);
  }

  Future<void> resume() async {
    final now = DateTime.now();
    var count = 0;
    for (var i = 1; i <= 365; i++) {
      final date = DateTime(now.year, now.month, now.day + i);
      if (c.skipped.contains(key(date)) && open(date)) {
        store.change(() => c.skipped.remove(key(date)));
        await save(date);
        count++;
      }
    }
    if (mounted) toast(context, count == 0 ? 'No paused dates can be changed' : 'Normal delivery resumed for $count days');
  }

  Future<void> pause() async {
    var first = DateTime.now().add(const Duration(days: 1));
    if (!open(first)) first = first.add(const Duration(days: 1));
    final range = await showDateRangePicker(context: context, firstDate: first, lastDate: first.add(const Duration(days: 90)));
    if (range == null || !mounted) return;
    for (var d = range.start; !d.isAfter(range.end); d = DateTime(d.year, d.month, d.day + 1)) {
      store.change(() => c.skipped.add(key(d)));
      await save(d);
    }
  }

  Widget box(Widget child, [Color color = Colors.white]) =>
      Card(color: color, child: Padding(padding: const EdgeInsets.all(14), child: child));

  Widget stat(IconData icon, String label, String value) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: green),
        const SizedBox(width: 8),
        Text('$label  '),
        Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      ]);

  Widget choice(String label, Widget menu) => Row(children: [SizedBox(width: 140, child: Text(label)), Expanded(child: menu)]);

  List<Widget> plan() => [
        box(
            Wrap(alignment: WrapAlignment.spaceAround, spacing: 32, runSpacing: 12, children: [
              stat(Icons.local_drink_outlined, 'Packets a day', '${c.qty}'),
              stat(Icons.straighten, 'Size', '${c.ml} ml'),
              stat(Icons.wb_sunny_outlined, 'Time', c.slot),
            ]),
            const Color(0xFFEFF7EC)),
        for (final p in store.products)
          box(ListTile(
            leading: CircleAvatar(backgroundColor: p.color),
            title: Text(p.name),
            subtitle: p.active && p.areas.contains(c.city) ? null : const Text('Not available in your city'),
            trailing: c.product == p.name ? const Icon(Icons.check_circle, color: green) : null,
            enabled: p.active && p.areas.contains(c.city),
            onTap: () => store.change(() => c.product = p.name),
          )),
        box(Column(children: [
          choice('Packet size (ml)', drop<int>(c.ml, const [500, 1000], (v) => store.change(() => c.ml = v))),
          choice('Delivery time', drop<String>(c.slot, const ['Morning', 'Evening'], (v) => store.change(() => c.slot = v))),
          choice('Packets a day', drop<int>(c.qty, const [1, 2, 3, 4, 5], (v) => store.change(() => c.qty = v))),
        ])),
      ];

  Widget day(DateTime date) {
    final d = key(date);
    final can = open(date);
    final today = d == key(DateTime.now());
    final extra = c.extra[d] ?? 0;
    return box(ListTile(
      title: Text('$d • ${c.packets(d)} x ${c.ml} ml ${c.product}'),
      subtitle: Text(c.delivered.contains(d)
          ? '✓ Delivered'
          : today
              ? 'Delivery OTP: ${c.otp(d)}'
              : can ? '$extra extra' : 'Locked after 8 PM'),
      trailing: !can
          ? null
          : Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              IconButton(
                  tooltip: 'Remove extra',
                  icon: const Icon(Icons.remove),
                  onPressed: extra > 0 ? () => change(date, () => c.extra[d] = extra - 1) : null),
              IconButton(tooltip: 'Add extra', icon: const Icon(Icons.add), onPressed: () => change(date, () => c.extra[d] = extra + 1)),
              TextButton(
                  onPressed: () => change(date, () => c.skipped.contains(d) ? c.skipped.remove(d) : c.skipped.add(d)),
                  child: Text(c.skipped.contains(d) ? 'Resume' : 'Skip')),
            ]),
    ));
  }

  List<Widget> content() {
    if (tab == 5) {
      return [CustomerProfile(c: c)];
    }
    if (tab == 3) {
      return [
        box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${c.route}\n${c.address}\nPin: ${c.lat}, ${c.lng}'),
          const SizedBox(height: 12),
          FilledButton.icon(
              icon: const Icon(Icons.map),
              label: const Text('Open in Google Maps'),
              onPressed: () => launchUrl(Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': c.lat.isEmpty || c.lng.isEmpty ? c.address : '${c.lat},${c.lng}'}), mode: LaunchMode.externalApplication)),
          const SizedBox(height: 8),
          const Text('Live delivery tracking is not available yet.'),
        ])),
      ];
    }
    if (tab == 4) return [WalletPage(c: c)];
    if (tab == 6) {
      return [
        box(const Text('Skip or add milk: open Delivery Calendar before 8 PM the previous day.\n\n'
            'Change address: open Profile & Mandatory Info. The admin approves it.\n\n'
            'Delivery: share today\'s OTP from the calendar only when you receive your milk.')),
      ];
    }
    if (!c.approved) return [box(const Text('Waiting for admin approval.'), const Color(0xFFFDEBC4))];
    if (tab == 0) return [CustomerDashboard(c: c, onModify: () => setState(() => tab = 1), onPause: pause, onResume: resume)];
    if (tab == 2) return [CustomerCalendar(c: c, onVacation: pause, onResume: resume)];
    return tab == 1 ? [SubscriptionPlan(c: c)] : [for (var i = 0; i < 14; i++) day(DateTime.now().add(Duration(days: i)))];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final wide = MediaQuery.sizeOf(context).width >= 900;
          final side = ListView(padding: const EdgeInsets.all(12), children: [
            ClipRect(
                child: Align(
                    widthFactor: .86,
                    heightFactor: .22,
                    child: Image.asset('assets/milkyway_logo_white.png',
                        width: 250,
                        errorBuilder: (_, __, ___) => const Text('Milkyway', style: TextStyle(color: Colors.white, fontSize: 28))))),
            const Text('• Customer', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
            const Divider(color: Colors.white24, height: 28),
            ListTile(
              leading: CircleAvatar(
                  backgroundColor: const Color(0xFFD7EBD9),
                  child: Text(c.name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join())),
              title: Text(c.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: Text('ID: ${custId(c.id)}', style: const TextStyle(color: Colors.white70)),
            ),
            const Divider(color: Colors.white24, height: 28),
            for (var i = 0; i < _menu.length; i++)
              ListTile(
                  leading: Icon(_menu[i].$1),
                  title: Text(_menu[i].$2),
                  iconColor: Colors.white,
                  textColor: Colors.white,
                  selected: tab == i,
                  selectedColor: Colors.white,
                  selectedTileColor: Colors.white24,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  onTap: () {
                    setState(() => tab = i);
                    if (!wide) Navigator.pop(context);
                  }),
            ListTile(
                iconColor: Colors.white,
                textColor: Colors.white,
                leading: const Icon(Icons.logout),
                title: const Text('Logout'),
                onTap: () {
                  if (!wide) Navigator.pop(context);
                  Navigator.pop(this.context);
                }),
          ]);
          return Scaffold(
            backgroundColor: const Color(0xFFFBF8F0),
            appBar: wide ? null : AppBar(backgroundColor: Colors.white, title: Text(custId(c.id))),
            drawer: wide ? null : Drawer(backgroundColor: green, child: SafeArea(child: side)),
            body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (wide) SizedBox(width: 270, child: Material(color: green, child: side)),
              Expanded(
                  child: ListView(padding: const EdgeInsets.all(20), children: [
                Text(_menu[tab].$2, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                ...content(),
              ])),
            ]),
          );
        },
      );
}
