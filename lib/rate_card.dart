// Per-customer rate card, saved on the customer's record as "rateCard".
import 'package:flutter/material.dart';
import 'auth_screens.dart';
import 'milkway_app.dart';
import 'staff_home.dart';

/// Default price per packet in rupees. Change these to your real prices.
const globalRates = {
  'Violet-500': 28.0, 'Violet-1000': 54.0,
  'Blue-500': 26.0, 'Blue-1000': 50.0,
  'Orange-500': 30.0, 'Orange-1000': 58.0,
  'Green-500': 27.0, 'Green-1000': 52.0,
};

class RateCardPage extends StatefulWidget {
  const RateCardPage(this.c, {super.key});
  final Customer c;
  @override
  State<RateCardPage> createState() => _RateCardPageState();
}

class _RateCardPageState extends State<RateCardPage> {
  Customer get c => widget.c;
  bool custom = false, loading = true, busy = false;
  String? error;
  DateTime from = DateTime.now().add(const Duration(days: 1));
  final rates = {for (final e in globalRates.entries) e.key: e.value.toStringAsFixed(2)};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final card = (await users.doc(c.id).get()).data()?['rateCard'] as Map?;
      if (card != null) {
        custom = card['custom'] == true;
        from = DateTime.tryParse('${card['from']}') ?? from;
        (card['rates'] as Map? ?? {}).forEach((k, v) => rates['$k'] = (v as num).toStringAsFixed(2));
      }
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  late final status = Map<String, bool>.of(c.productStatus);
  bool available(Product p) => status[p.name] ?? (p.active && p.areas.contains(c.city));

  Future<void> save() async {
    final values = <String, double>{};
    if (custom) {
      for (final p in store.products.where(available)) {
        for (final ml in [500, 1000]) {
          final price = double.tryParse(rates['${p.name}-$ml']!.trim());
          if (price == null || price <= 0 || price > 10000) return toast(context, 'Check the price for ${p.name} $ml ml');
          values['${p.name}-$ml'] = price;
        }
      }
    }
    setState(() => busy = true);
    try {
      await users.doc(c.id).update({
        'rateCard': {'custom': custom, 'from': dayId(from), 'rates': values, 'status': status},
      });
      c.productStatus = Map.of(status);
      if (mounted) toast(context, 'Rate card saved for ${c.name}');
    } catch (e) {
      if (mounted) toast(context, 'Not saved: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  DataRow row(Product p, int ml) {
    final id = '${p.name}-$ml';
    final ok = available(p);
    return DataRow(cells: [
      DataCell(Row(children: [CircleAvatar(radius: 7, backgroundColor: p.color), const SizedBox(width: 8), Text(p.name)])),
      DataCell(Text(ml == 500 ? '500 ml' : '1 L')),
      DataCell(Text('₹${globalRates[id]!.toStringAsFixed(2)}')),
      DataCell(!ok
          ? const Text('—')
          : SizedBox(
              width: 120,
              child: TextFormField(
                key: ValueKey('$id$custom'),
                initialValue: custom ? rates[id] : globalRates[id]!.toStringAsFixed(2),
                enabled: custom,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(prefixText: '₹ ', isDense: true),
                onChanged: (v) => rates[id] = v,
              ))),
      DataCell(p.name == 'Green'
          ? DropdownButton<bool>(
              value: ok,
              items: const [
                DropdownMenuItem(value: true, child: Text('Available', style: TextStyle(color: green))),
                DropdownMenuItem(value: false, child: Text('Not available', style: TextStyle(color: Colors.red))),
              ],
              onChanged: (v) => setState(() => status[p.name] = v!))
          : Text(
              !ok ? 'Not available in this city' : c.product == p.name && c.ml == ml ? 'Active (current plan)' : 'Active',
              style: TextStyle(color: ok ? green : Colors.red))),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFFBF8F0),
        appBar: AppBar(backgroundColor: Colors.white, title: Text('Customers / ${c.name} (${custId(c.id)}) / Rate Card')),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? Center(child: Text('Could not load the rate card: $error'))
                : ListView(padding: const EdgeInsets.all(20), children: [
                    const Text('Customer Profile & Rate Card Settings', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    Card(
                        color: Colors.white,
                        child: ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                          title: Text(c.name),
                          subtitle: Text('${custId(c.id)} • ${c.phone} • ${c.route} • ${c.approved ? 'Approved' : 'Pending'}\n'
                              '${c.product} ${c.ml} ml • ${c.city}'),
                        )),
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      style: SegmentedButton.styleFrom(selectedBackgroundColor: green, selectedForegroundColor: Colors.white),
                      segments: const [
                        ButtonSegment(value: false, label: Text('Default global rate card')),
                        ButtonSegment(value: true, label: Text('Custom rate card')),
                      ],
                      selected: {custom},
                      onSelectionChanged: (s) => setState(() => custom = s.first),
                    ),
                    ListTile(
                        leading: const Icon(Icons.calendar_today_outlined),
                        title: Text('Effective date: ${key(from)}'),
                        onTap: () async {
                          final picked = await showDatePicker(context: context, initialDate: from, firstDate: DateTime(2026), lastDate: DateTime(2030));
                          if (picked != null && mounted) setState(() => from = picked);
                        }),
                    Card(
                        color: Colors.white,
                        child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              columns: const [
                                DataColumn(label: Text('Milk variety')),
                                DataColumn(label: Text('Size')),
                                DataColumn(label: Text('Global rate')),
                                DataColumn(label: Text('Custom rate (₹)')),
                                DataColumn(label: Text('Status')),
                              ],
                              rows: [for (final p in store.products) for (final ml in [500, 1000]) row(p, ml)],
                            ))),
                    const SizedBox(height: 12),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      OutlinedButton.icon(
                          icon: const Icon(Icons.add_card),
                          label: const Text('Record payment'),
                          onPressed: () async {
                            final text = await ask(context, 'Amount received from ${c.name} (₹)');
                            if (text == null) return;
                            final amount = double.tryParse(text);
                            if (amount == null || amount <= 0 || amount > 100000) {
                              if (context.mounted) toast(context, 'Enter a valid amount');
                              return;
                            }
                            try {
                              await users.doc(c.id).collection('payments').add({'amount': amount, 'date': dayId(DateTime.now())});
                              if (context.mounted) toast(context, 'Payment of ₹$amount recorded');
                            } catch (e) {
                              if (context.mounted) toast(context, 'Not saved: $e');
                            }
                          }),
                      const Spacer(),
                      OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                      const SizedBox(width: 10),
                      FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'Saving...' : 'Save rate card')),
                    ]),
                  ]),
      );
}
