// Mix and match subscription plan: packets for each delivery time.
import 'package:flutter/material.dart';
import 'auth_screens.dart';
import 'customer_calendar.dart';
import 'milkway_app.dart';
import 'rate_card.dart';

const planSlots = ['Morning', 'Afternoon', 'Evening', 'Night'];

class SubscriptionPlan extends StatefulWidget {
  const SubscriptionPlan({super.key, required this.c, this.onChanged});
  final Customer c;
  /// Set when the parent saves the plan itself (new customer form).
  final ValueChanged<Map<String, int>>? onChanged;
  @override
  State<SubscriptionPlan> createState() => _SubscriptionPlanState();
}

class _SubscriptionPlanState extends State<SubscriptionPlan> {
  Customer get c => widget.c;
  final sizes = <String, int>{}, counts = <String, int>{}; // key: slot|product
  final active = <String>{};
  Map? card;
  bool loading = true, failed = false;

  @override
  void initState() {
    super.initState();
    reset();
    load();
  }

  void reset() {
    sizes.clear();
    counts.clear();
    active.clear();
    final saved = c.mix.isEmpty ? {'${c.slot}|${c.product}|${c.ml}': c.qty} : c.mix;
    saved.forEach((k, n) {
      final p = k.split('|');
      if (p.length != 3) return;
      final id = '${p[0]}|${p[1]}';
      sizes[id] = int.tryParse(p[2]) == 1000 ? 1000 : 500;
      counts[id] = n;
      active.add(p[0]);
    });
  }

  Future<void> load() async {
    try {
      card = (await users.doc(c.id).get()).data()?['rateCard'] as Map?;
    } catch (e) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  double price(String name, int size) {
    final from = DateTime.tryParse('${card?['from']}');
    final custom = card?['custom'] == true && from != null && !from.isAfter(DateTime.now());
    final rates = custom ? card!['rates'] as Map? : null;
    return (rates?['$name-$size'] as num?)?.toDouble() ?? globalRates['$name-$size']!;
  }

  String money(double v) => '₹${v.toStringAsFixed(2)}';
  bool available(Product p) => c.canBuy(p);
  int size(String slot, String name) => sizes['$slot|$name'] ?? 500;

  /// The chosen packets as {'slot|product|ml': count}.
  Map<String, int> get chosen => {
        for (final s in planSlots)
          if (active.contains(s))
            for (final p in store.products)
              if (available(p) && (counts['$s|${p.name}'] ?? 0) > 0) '$s|${p.name}|${size(s, p.name)}': counts['$s|${p.name}']!,
      };

  double cost(Iterable<MapEntry<String, int>> items) => items.fold(0.0, (sum, e) {
        final p = e.key.split('|');
        return sum + price(p[1], int.parse(p[2])) * e.value;
      });

  String describe(Iterable<MapEntry<String, int>> items) => items.map((e) {
        final p = e.key.split('|');
        return '${e.value} × ${p[1]} ${p[2]} ml';
      }).join(' + ');

  Widget box(List<Widget> children, [Color color = Colors.white]) => Card(
      color: color,
      child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)));

  Widget slotCard(String slot) {
    final on = active.contains(slot);
    final items = chosen.entries.where((e) => e.key.startsWith('$slot|')).toList();
    return box([
      SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('$slot delivery', style: const TextStyle(fontWeight: FontWeight.bold)),
          value: on,
          onChanged: (v) => setState(() => v ? active.add(slot) : active.remove(slot))),
      for (final p in store.products)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            CircleAvatar(radius: 9, backgroundColor: p.color),
            SizedBox(width: 55, child: Text(p.name)),
            if (!available(p))
              const Text('Not available in your city', style: TextStyle(color: Colors.black45))
            else ...[
              DropdownButton<int>(
                  value: size(slot, p.name),
                  items: const [DropdownMenuItem(value: 500, child: Text('500 ml')), DropdownMenuItem(value: 1000, child: Text('1 L'))],
                  onChanged: on ? (v) => setState(() => sizes['$slot|${p.name}'] = v!) : null),
              Text(money(price(p.name, size(slot, p.name)))),
              Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: on && (counts['$slot|${p.name}'] ?? 0) > 0 ? () => setState(() => counts['$slot|${p.name}'] = counts['$slot|${p.name}']! - 1) : null),
                Text('${counts['$slot|${p.name}'] ?? 0}'),
                IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: on && (counts['$slot|${p.name}'] ?? 0) < 10 ? () => setState(() => counts['$slot|${p.name}'] = (counts['$slot|${p.name}'] ?? 0) + 1) : null),
              ]),
            ],
          ]),
        ),
      const Divider(),
      Text(items.isEmpty ? 'No packets' : '${describe(items)} • ${money(cost(items))} / day', textAlign: TextAlign.right),
    ]);
  }

  /// Saves the chosen packets for one date, leaving the every-day plan alone.
  Future<void> saveForDate() async {
    final mix = chosen;
    if (mix.isEmpty) return toast(context, 'Choose at least one packet');
    var first = DateTime.now().add(const Duration(days: 1));
    if (!open(first)) first = first.add(const Duration(days: 1));
    first = DateTime(first.year, first.month, first.day);
    final date = await showDatePicker(
        context: context,
        helpText: 'These packets apply to this date only',
        initialDate: first,
        firstDate: first,
        lastDate: first.add(const Duration(days: 365)));
    if (date == null || !mounted) return;
    try {
      await saveDay(c, date, leave: false, mix: mix);
      if (!mounted) return;
      setState(reset); // back to the every-day plan
      toast(context, 'Saved for ${key(date)} only');
    } catch (e) {
      if (mounted) toast(context, 'Not saved: $e');
    }
  }

  void save() {
    final mix = chosen;
    if (mix.isEmpty) return toast(context, 'Choose at least one packet');
    final first = mix.keys.first.split('|');
    store.change(() {
      c.mix = mix;
      // The rest of the app uses these for the daily total and main packet.
      c.qty = mix.values.fold(0, (a, b) => a + b);
      c.slot = first[0];
      c.product = first[1];
      c.ml = int.parse(first[2]);
    });
    toast(context, 'Subscription plan saved');
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const LinearProgressIndicator();
    if (failed) return box([const Text('Could not load your prices. Please log in again.')]);
    final mix = chosen;
    widget.onChanged?.call(mix);
    final total = mix.values.fold(0, (a, b) => a + b);
    final daily = cost(mix.entries);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      box([Text('Daily summary: $total packets • ${money(daily)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))], const Color(0xFFEFF7EC)),
      LayoutBuilder(builder: (context, c) {
        final width = c.maxWidth >= 900 ? c.maxWidth / 2 : c.maxWidth;
        return Wrap(children: [for (final s in planSlots) SizedBox(width: width, child: slotCard(s))]);
      }),
      box([
        const Text('Summary and projected cost', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        for (final s in planSlots)
          if (mix.keys.any((k) => k.startsWith('$s|'))) Text('$s: ${describe(mix.entries.where((e) => e.key.startsWith('$s|')))}'),
        const SizedBox(height: 8),
        Text('Daily cost: ${money(daily)}'),
        Text('30-day estimate: ${money(daily * 30)}', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        if (widget.onChanged == null)
        Wrap(alignment: WrapAlignment.end, spacing: 10, children: [
          OutlinedButton(onPressed: () => setState(reset), child: const Text('Reset plan')),
          FilledButton.icon(onPressed: saveForDate, icon: const Icon(Icons.event), label: const Text('Save for one date only')),
          OutlinedButton(onPressed: save, child: const Text('Save as every-day plan')),
        ]),
      ]),
    ]);
  }
}
