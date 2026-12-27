// Customer wallet: payments recorded by admin minus delivered milk.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'auth_screens.dart';
import 'milkway_app.dart';
import 'rate_card.dart';

class WalletPage extends StatefulWidget {
  const WalletPage({super.key, required this.c});
  final Customer c;
  @override
  State<WalletPage> createState() => _WalletPageState();
}

typedef Entry = ({DateTime date, String text, double amount});

class _WalletPageState extends State<WalletPage> {
  Customer get c => widget.c;
  List<Entry> entries = [];
  Map? card;
  bool loading = true;
  String? error;
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  String search = '';

  double price(DateTime date) {
    final id = '${c.product}-${c.ml}';
    final from = DateTime.tryParse('${card?['from']}');
    final custom = card?['custom'] == true && from != null && !from.isAfter(date);
    return ((custom ? (card!['rates'] as Map? ?? const {})[id] : null) as num?)?.toDouble() ?? globalRates[id]!;
  }

  String money(double v) => '${v < 0 ? '-' : ''}₹${v.abs().toStringAsFixed(2)}';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final doc = users.doc(c.id);
      card = (await doc.get()).data()?['rateCard'] as Map?;
      final list = <Entry>[];
      for (final p in (await doc.collection('payments').get()).docs) {
        list.add((date: DateTime.parse('${p.data()['date']}'), text: 'Payment received', amount: (p.data()['amount'] as num).toDouble()));
      }
      for (final d in (await doc.collection('deliveries').get()).docs) {
        final date = DateTime.parse(d.id);
        final n = c.packets(key(date));
        var rest = n;
        var total = 0.0;
        final own = c.dayMix[key(date)] ?? c.mix;
        if (own.isNotEmpty && n > 0 && (c.dayMix[key(date)] != null || !c.baseOff.contains(key(date)))) {
          final from = DateTime.tryParse('${card?['from']}');
          final custom = card?['custom'] == true && from != null && !from.isAfter(date);
          final rates = custom ? card!['rates'] as Map? : null;
          for (final e in own.entries) {
            final p = e.key.split('|');
            final id = '${p[1]}-${p[2]}';
            total += ((rates?[id] as num?)?.toDouble() ?? globalRates[id]!) * e.value;
            rest -= e.value;
          }
        }
        total += rest * price(date);
        list.add((date: date, text: 'Delivery: $n packets (${c.planText})', amount: -total));
      }
      list.sort((a, b) => b.date.compareTo(a.date));
      entries = list;
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Widget box(List<Widget> children) => Card(
      color: Colors.white,
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)));

  Widget heading(String text) =>
      Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)));

  Widget stat(String label, String value, String note) => SizedBox(
      width: 250,
      child: box([Text(label), Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)), Text(note, style: const TextStyle(color: Colors.black54))]));

  @override
  Widget build(BuildContext context) {
    if (loading) return const LinearProgressIndicator();
    if (error != null) return box([Text('Could not load the wallet: $error')]);

    final balance = entries.fold(0.0, (sum, e) => sum + e.amount);
    final shown = entries
        .where((e) => e.date.year == month.year && e.date.month == month.month && e.text.toLowerCase().contains(search.toLowerCase()))
        .toList();
    final inMonth = entries.where((e) => e.date.year == month.year && e.date.month == month.month);
    final spent = -inMonth.where((e) => e.amount < 0).fold(0.0, (sum, e) => sum + e.amount);
    final paid = inMonth.where((e) => e.amount > 0).fold(0.0, (sum, e) => sum + e.amount);
    final deliveries = inMonth.where((e) => e.amount < 0).length;
    var daily = c.qty * price(DateTime.now());
    if (c.mix.isNotEmpty) {
      daily = c.mix.entries.fold(0.0, (sum, e) {
        final p = e.key.split('|');
        final id = '${p[1]}-${p[2]}';
        final rates = card?['custom'] == true ? card!['rates'] as Map? : null;
        return sum + ((rates?[id] as num?)?.toDouble() ?? globalRates[id]!) * e.value;
      });
    }
    final title = MaterialLocalizations.of(context).formatMonthYear(month);

    final statement = box([
      Row(children: [
        IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => month = DateTime(month.year, month.month - 1))),
        Expanded(child: heading('Statement • $title')),
        IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => month = DateTime(month.year, month.month + 1))),
      ]),
      TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search transactions'),
          onChanged: (v) => setState(() => search = v)),
      if (shown.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No transactions.')),
      for (final e in shown)
        ListTile(
          title: Text(e.text),
          subtitle: Text(key(e.date)),
          trailing: Text('${e.amount > 0 ? '+' : ''}${money(e.amount)}',
              style: TextStyle(color: e.amount > 0 ? green : Colors.red, fontWeight: FontWeight.bold)),
        ),
      OutlinedButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('Copy statement'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(
                text: 'Milkyway ${custId(c.id)} $title\n${shown.map((e) => '${key(e.date)}, ${e.text}, ${money(e.amount)}').join('\n')}'));
            if (context.mounted) toast(context, 'Statement copied');
          }),
    ]);

    final side = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      box([
        heading('Your prices'),
        for (final p in store.products)
          Text(c.canBuy(p)
              ? '${p.name} ${c.ml} ml: ${money(((card?['custom'] == true ? (card!['rates'] as Map? ?? const {})['${p.name}-${c.ml}'] : null) as num?)?.toDouble() ?? globalRates['${p.name}-${c.ml}']!)}'
              : '${p.name}: Not available'),
        if (card?['custom'] == true) Text('Custom card from ${card!['from']}', style: const TextStyle(color: green)),
      ]),
      box([
        heading('Month summary'),
        Text('Deliveries: $deliveries'),
        Text('Milk used: ${money(spent)}'),
        Text('Payments: ${money(paid)}'),
      ]),
      box([
        heading('Payment methods'),
        const Text('Online payment and auto-recharge are not available yet. Pay your admin, who records it here.'),
      ]),
    ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(children: [
        stat('Wallet balance', money(balance), balance < 0 ? 'Amount due' : 'Payments minus deliveries'),
        stat('Spent in $title', money(spent), '$deliveries deliveries'),
        stat('Daily rate', money(daily), '${c.qty} packets a day'),
        stat('Balance lasts', '${balance > 0 && daily > 0 ? (balance / daily).floor() : 0} days', 'At the usual daily plan'),
      ]),
      LayoutBuilder(
        builder: (context, size) => size.maxWidth >= 900
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 2, child: statement),
                const SizedBox(width: 12),
                Expanded(child: side),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [statement, side]),
      ),
    ]);
  }
}
