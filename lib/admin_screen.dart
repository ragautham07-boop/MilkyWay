// Admin interface: sidebar on wide screens, drawer on phones.
import 'package:flutter/material.dart';
import 'add_customer.dart';
import 'auth_screens.dart';
import 'customer_calendar.dart';
import 'customer_profile.dart';
import 'milkway_app.dart';
import 'rate_card.dart';
import 'staff_page.dart';
import 'subscription_plan.dart';

const _cream = Color(0xFFFBF8F0), _mint = Color(0xFFEFF7EC), _amberBg = Color(0xFFFDEBC4);
const _menu = [
  (Icons.home_outlined, 'Dashboard'),
  (Icons.group_outlined, 'Customers'),
  (Icons.person_outline, 'Staff'),
  (Icons.location_on_outlined, 'Routes'),
  (Icons.calendar_today_outlined, 'Calendar'),
  (Icons.local_drink_outlined, 'Products'),
];

class AdminHome extends StatefulWidget {
  const AdminHome({super.key});
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int tab = 1;
  String search = '';
  Customer? selected;
  DateTime date = DateTime.now();
  var staff = users.where('role', isEqualTo: 'staff').get();

  List<Customer> get found => store.customers
      .where((c) => '${c.name} ${c.phone} ${c.email}'.toLowerCase().contains(search.toLowerCase()))
      .toList();

  void profile(Customer c) => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => Scaffold(
              backgroundColor: _cream,
              appBar: AppBar(title: Text('Customer profile - ${c.name}')),
              body: ListView(padding: const EdgeInsets.all(20), children: [
                ListenableBuilder(
                    listenable: store,
                    builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text('Delivery plan • ${c.slots}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          SubscriptionPlan(c: c),
                          const SizedBox(height: 16),
                          const Text('Delivery calendar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          CustomerCalendar(c: c, isAdmin: true),
                          const SizedBox(height: 16),
                          CustomerProfile(c: c, isAdmin: true),
                        ])),
              ]))));

  Widget box(Widget child, [Color color = Colors.white]) => Card(
      color: color,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(padding: const EdgeInsets.all(14), child: child));

  Widget person(Customer c) => box(ListTile(
        leading: const CircleAvatar(child: Icon(Icons.person_outline)),
        title: Text(c.name),
        subtitle: Text('${custId(c.id)} • ${c.phone} • ${c.route} • ${c.slots} • ${c.approved ? 'Approved' : 'Pending'}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          OutlinedButton.icon(
              icon: const Icon(Icons.currency_rupee, size: 16),
              label: const Text('Rate card'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RateCardPage(c)))),
          const Icon(Icons.chevron_right),
        ]),
        onTap: () => profile(c),
      ));

  Widget stat(IconData icon, String label, Widget value, int target) => InkWell(
      onTap: () => setState(() => tab = target),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: green),
            const SizedBox(width: 8),
            Text('$label  '),
            DefaultTextStyle.merge(style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold), child: value),
          ])));

  Widget stats() => box(
      Wrap(alignment: WrapAlignment.spaceAround, spacing: 32, runSpacing: 12, children: [
        stat(Icons.group_outlined, 'Customers', Text('${store.customers.length}'), 1),
        stat(Icons.person_outline, 'Staff',
            FutureBuilder(future: staff, builder: (_, s) => Text('${s.data?.docs.length ?? '-'}')), 2),
        stat(Icons.location_on_outlined, 'Routes', Text('${routes.length}'), 3),
      ]),
      _mint);

  Widget requests(bool wide) {
    final waiting = found.where((c) => !c.approved || c.pending != null).toList();
    final current = waiting.contains(selected) ? selected : (waiting.isEmpty ? null : waiting.first);
    final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      box(Text('Pending (${waiting.length})', style: const TextStyle(fontWeight: FontWeight.bold)), _amberBg),
      for (final c in waiting)
        box(
            ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(c.name),
                subtitle: Text(c.approved ? 'Address change' : 'New customer'),
                onTap: () => setState(() => selected = c)),
            c == current ? _mint : Colors.white),
    ]);
    final detail = current == null ? box(const Text('No pending requests.')) : requestCard(current);
    if (!wide) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [list, detail]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 240, child: list),
      const SizedBox(width: 16),
      Expanded(child: detail),
    ]);
  }

  Widget requestCard(Customer c) {
    final p = c.pending;
    return box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(c.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      Text('${custId(c.id)} • ${c.phone} • ${c.email}'),
      const SizedBox(height: 8),
      Text(c.planText),
      const SizedBox(height: 8),
      Text('${p?['address'] ?? c.address}\n${p?['city'] ?? c.city} • ${p?['route'] ?? c.route}'),
      Row(children: [
        const Icon(Icons.location_on, color: green),
        Text('${p?['lat'] ?? c.lat}, ${p?['lng'] ?? c.lng}'),
      ]),
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 8, children: [
        FilledButton.icon(
            icon: const Icon(Icons.check),
            label: const Text('Approve'),
            onPressed: () => store.change(() {
                  if (p != null) {
                    c.address = p['address'] ?? c.address;
                    c.lat = p['lat'] ?? c.lat;
                    c.lng = p['lng'] ?? c.lng;
                    c.city = p['city'] ?? c.city;
                    c.route = p['route'] ?? c.route;
                  }
                  c.pending = null;
                  c.approved = true;
                })),
        OutlinedButton.icon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Request correction'),
            onPressed: () async {
              final note = await ask(context, 'What should be corrected?');
              if (note == null || note.isEmpty) return;
              try {
                await users.doc(c.id).update({'correction': note});
                if (mounted) toast(context, 'Correction note saved');
              } catch (e) {
                if (mounted) toast(context, 'Not saved: $e');
              }
            }),
        OutlinedButton.icon(icon: const Icon(Icons.visibility_outlined), label: const Text('Review'), onPressed: () => profile(c)),
        TextButton(
            child: const Text('Reject'),
            // For an address change, only the change is rejected.
            onPressed: () => store.change(() => c.approved ? c.pending = null : store.customers.remove(c))),
      ]),
    ]));
  }

  List<Widget> content(bool wide) {
    switch (tab) {
      case 0:
        return [stats(), requests(wide)];
      case 1:
        return [
          Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add New Customer'),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddCustomerPage())))),
          const SizedBox(height: 8),
          stats(),
          requests(wide),
          const Text('All customers', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          for (final c in found) person(c),
        ];
      case 2:
        return [
          StaffPage(
              search: search,
              onChanged: () => setState(() {
                    staff = users.where('role', isEqualTo: 'staff').get();
                  })),
        ];
      case 3:
        return [
          for (final r in routes) ...[
            Text('$r (${found.where((c) => c.route == r).length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            for (final c in found.where((c) => c.route == r)) person(c),
          ],
        ];
      case 4:
        final d = key(date);
        final due = found.where((c) => c.approved && c.packets(d) > 0).toList();
        return [
          box(CalendarDatePicker(
              initialDate: date,
              firstDate: DateTime(2026),
              lastDate: DateTime(2030),
              onDateChanged: (v) => setState(() => date = v))),
          Text('$d: ${due.fold<int>(0, (sum, c) => sum + c.packets(d))} packets planned'),
          for (final c in due)
            box(ListTile(
                title: Text(c.name),
                subtitle: Text('${c.packets(d)} packets • ${c.planText} • ${c.route}'),
                onTap: () => profile(c))),
        ];
      default:
        return [
          for (final p in store.products)
            box(SwitchListTile(
                secondary: CircleAvatar(backgroundColor: p.color),
                title: Text(p.name),
                value: p.active,
                onChanged: (v) => store.change(() => p.active = v))),
        ];
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final wide = MediaQuery.sizeOf(context).width >= 900;
          final side = ListView(padding: const EdgeInsets.all(10), children: [
            for (var i = 0; i < _menu.length; i++)
              ListTile(
                  leading: Icon(_menu[i].$1),
                  title: Text(_menu[i].$2),
                  selected: tab == i,
                  selectedColor: Colors.white,
                  selectedTileColor: green,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  onTap: () {
                    setState(() => tab = i);
                    if (!wide) Navigator.pop(context);
                  }),
            ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Logout'),
                onTap: () {
                  if (!wide) Navigator.pop(context);
                  Navigator.pop(this.context);
                }),
          ]);
          return Scaffold(
            backgroundColor: _cream,
            appBar: AppBar(
              backgroundColor: Colors.white,
              automaticallyImplyLeading: !wide,
              title: wide
                  ? Row(children: [SizedBox(width: 170, child: FittedBox(child: logo())), const SizedBox(width: 16), const Text('Admin dashboard')])
                  : const Text('MilkWay Admin'),
              actions: [
                SizedBox(
                    width: wide ? 260 : 130,
                    child: TextField(
                        decoration: const InputDecoration(hintText: 'Search', prefixIcon: Icon(Icons.search), isDense: true),
                        onChanged: (v) => setState(() => search = v))),
                const SizedBox(width: 12),
              ],
            ),
            drawer: wide ? null : Drawer(child: SafeArea(child: side)),
            body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (wide) SizedBox(width: 220, child: Material(color: Colors.white, child: side)),
              Expanded(
                  child: ListView(padding: const EdgeInsets.all(20), children: [
                Text(_menu[tab].$2, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                ...content(wide),
              ])),
            ]),
          );
        },
      );
}
