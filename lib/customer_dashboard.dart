// Customer dashboard: plan, month calendar, location and profile.
import 'package:flutter/material.dart';
import 'auth_screens.dart';
import 'milkway_app.dart';

class CustomerDashboard extends StatefulWidget {
  const CustomerDashboard({super.key, required this.c, required this.onModify, required this.onPause, required this.onResume});
  final Customer c;
  final VoidCallback onModify, onPause, onResume;
  @override
  State<CustomerDashboard> createState() => _CustomerDashboardState();
}

class _CustomerDashboardState extends State<CustomerDashboard> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  Customer get c => widget.c;

  Widget card(String title, List<Widget> children) => Card(
      color: Colors.white,
      child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            ...children,
          ])));

  Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text('$label: ${value.isEmpty ? 'Not given' : value}'));

  Widget cell(int day) {
    final date = DateTime(month.year, month.month, day);
    final d = key(date);
    final now = DateTime.now();
    final past = date.isBefore(DateTime(now.year, now.month, now.day));
    final color = c.delivered.contains(d)
        ? const Color(0xFFDFF0DA)
        : c.skipped.contains(d)
            ? const Color(0xFFFDEBC4)
            : past ? const Color(0xFFF4F4F2) : const Color(0xFFE3F0FB);
    return Container(
      margin: const EdgeInsets.all(2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
          border: d == key(now) ? Border.all(color: green, width: 2) : null),
      child: Text(c.skipped.contains(d) ? '$day ⏸' : past ? '$day' : '$day • ${c.packets(d)}'),
    );
  }

  Widget calendar() {
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final blanks = month.weekday % 7; // week starts on Sunday
    return card('Delivery calendar', [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => month = DateTime(month.year, month.month - 1))),
        Text(MaterialLocalizations.of(context).formatMonthYear(month)),
        IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => month = DateTime(month.year, month.month + 1))),
      ]),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        childAspectRatio: 1.4,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final w in ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']) Center(child: Text(w)),
          for (var i = 0; i < blanks; i++) const SizedBox(),
          for (var day = 1; day <= days; day++) cell(day),
        ],
      ),
      const Text('Green: delivered • Blue: scheduled (packets) • Amber: paused'),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final plan = card('Current plan', [
      ListTile(
        leading: CircleAvatar(
            backgroundColor: store.products.firstWhere((p) => p.name == c.product, orElse: () => store.products[1]).color),
        title: Text('${c.product} • ${c.ml} ml'),
        subtitle: Text(c.planText),
        trailing: const Icon(Icons.check_circle, color: green),
      ),
      Wrap(spacing: 10, runSpacing: 8, children: [
        OutlinedButton.icon(onPressed: widget.onModify, icon: const Icon(Icons.edit_outlined), label: const Text('Modify plan')),
        OutlinedButton.icon(onPressed: widget.onPause, icon: const Icon(Icons.pause), label: const Text('Pause / Vacation')),
        FilledButton.icon(onPressed: widget.onResume, icon: const Icon(Icons.play_arrow), label: const Text('Resume delivery')),
      ]),
    ]);
    final place = card('Delivery location and route', [
      line('Route', c.route),
      line('Address', c.address),
      line('City', c.city),
      line('Map pin', '${c.lat}, ${c.lng}'),
      const Text('Live map and arrival time are not available yet.', style: TextStyle(color: Colors.black54)),
    ]);
    final profile = card('Profile', [
      line('Name', c.name),
      line('Customer ID', custId(c.id)),
      line('Phone', c.phone),
      line('Email', c.email),
      line('Status', c.approved ? 'Approved' : 'Pending'),
    ]);
    final left = [plan, place];
    final right = [calendar(), profile];
    return LayoutBuilder(
      builder: (context, size) => size.maxWidth >= 900
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...left, ...right]),
    );
  }
}
