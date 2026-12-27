// Delivery calendar: each date can have its own packets per delivery time.
import 'package:flutter/material.dart';
import 'auth_screens.dart';
import 'milkway_app.dart';
import 'staff_home.dart';
import 'subscription_plan.dart';

/// Saves one date to Firebase and to the loaded customer.
Future<void> saveDay(Customer c, DateTime date, {required bool leave, Map<String, int>? mix}) async {
  final d = key(date);
  await users.doc(c.id).collection('days').doc(dayId(date)).set({
    'extra': mix != null ? 0 : c.extra[d] ?? 0,
    'slots': mix != null ? <String>[] : (c.moreSlots[d] ?? const <String>{}).toList(),
    'baseOff': mix == null && c.baseOff.contains(d),
    'skipped': leave,
    if (mix != null) 'mix': mix,
  });
  store.change(() {
    if (mix != null) {
      c.dayMix[d] = mix;
      c.extra.remove(d);
      c.moreSlots.remove(d);
      c.baseOff.remove(d);
    } else {
      c.dayMix.remove(d);
    }
    leave ? c.skipped.add(d) : c.skipped.remove(d);
  });
}

/// Full-page editor for the packets of one date.
class DayPlanPage extends StatefulWidget {
  const DayPlanPage({super.key, required this.c, required this.date});
  final Customer c;
  final DateTime date;
  @override
  State<DayPlanPage> createState() => _DayPlanPageState();
}

class _DayPlanPageState extends State<DayPlanPage> {
  late final draft = Customer(widget.c.id)
    ..city = widget.c.city
    ..productStatus = widget.c.productStatus
    ..mix = widget.c.mixOn(key(widget.date));
  Map<String, int> chosen = {};
  bool busy = false;

  Future<void> save(Map<String, int>? mix) async {
    if (mix != null && mix.isEmpty) return toast(context, 'Choose a packet, or mark the day as leave instead');
    setState(() => busy = true);
    try {
      await saveDay(widget.c, widget.date, leave: false, mix: mix);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        toast(context, 'Not saved: $e');
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFFBF8F0),
        appBar: AppBar(title: Text('${widget.c.name} • ${MaterialLocalizations.of(context).formatFullDate(widget.date)}')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('These packets apply to this date only.'),
          SubscriptionPlan(c: draft, onChanged: (m) => chosen = m),
          const SizedBox(height: 8),
          FilledButton(onPressed: busy ? null : () => save(chosen), child: Text(busy ? 'Saving...' : 'Save this date')),
          TextButton(onPressed: busy ? null : () => save(null), child: const Text('Use the usual plan on this date')),
        ]),
      );
}

class CustomerCalendar extends StatefulWidget {
  const CustomerCalendar({super.key, required this.c, this.onVacation, this.onResume, this.isAdmin = false});
  final Customer c;
  final Future<void> Function()? onVacation, onResume;
  final bool isAdmin;
  @override
  State<CustomerCalendar> createState() => _CustomerCalendarState();
}

class _CustomerCalendarState extends State<CustomerCalendar> {
  Customer get c => widget.c;
  late DateTime selected, month;

  @override
  void initState() {
    super.initState();
    final t = DateTime.now().add(const Duration(days: 1));
    selected = DateTime(t.year, t.month, t.day);
    month = DateTime(t.year, t.month);
  }

  // The admin can change today and later; customers follow the 8 PM cut-off.
  bool get can {
    final now = DateTime.now();
    return widget.isAdmin ? !selected.isBefore(DateTime(now.year, now.month, now.day)) : open(selected);
  }

  String summary(String d) {
    final lines = <String, List<String>>{};
    c.mixOn(d).forEach((k, n) {
      final p = k.split('|');
      lines.putIfAbsent(p[0], () => []).add('$n ${p[1]}${p[2] == '1000' ? ' 1L' : ''}');
    });
    return [
      for (final e in lines.entries) '${e.key}: ${e.value.join(', ')}',
      if (c.dayMix[d] == null && (c.extra[d] ?? 0) > 0) '+${c.extra[d]} extra',
    ].join('\n');
  }

  Widget cell(DateTime date) {
    final d = key(date);
    final today = d == key(DateTime.now());
    final past = date.isBefore(DateTime.now()) && !today;
    final skipped = c.skipped.contains(d);
    final delivered = c.delivered.contains(d);
    final text = delivered ? 'Delivered ✓' : past ? '' : skipped ? 'On leave' : '${summary(d)}${today && !widget.isAdmin ? '\nOTP ${c.otp(d)}' : ''}';
    return InkWell(
      onTap: () => setState(() => selected = date),
      child: Container(
        margin: const EdgeInsets.all(2),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: delivered
              ? const Color(0xFFE5F4E0)
              : skipped ? const Color(0xFFFFF4D6) : past ? const Color(0xFFF4F4F2) : c.dayMix[d] != null ? const Color(0xFFE3F0FB) : Colors.white,
          border: Border.all(color: d == key(selected) ? green : const Color(0xFFDADDD8), width: d == key(selected) ? 2 : 1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.topLeft, child: Text('${date.day}\n$text')),
      ),
    );
  }

  Widget card(List<Widget> children) => Card(
      color: Colors.white,
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)));

  Future<void> run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) toast(context, 'Not saved: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = key(selected);
    final leave = c.skipped.contains(d);
    final grid = card([
      Row(children: [
        IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => month = DateTime(month.year, month.month - 1))),
        Expanded(child: Text(MaterialLocalizations.of(context).formatMonthYear(month), textAlign: TextAlign.center)),
        IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => month = DateTime(month.year, month.month + 1))),
      ]),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        childAspectRatio: .75,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final w in ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']) Center(child: Text(w)),
          for (var i = 0; i < month.weekday % 7; i++) const SizedBox(),
          for (var i = 1; i <= DateUtils.getDaysInMonth(month.year, month.month); i++) cell(DateTime(month.year, month.month, i)),
        ],
      ),
    ]);
    final side = card([
      Text(MaterialLocalizations.of(context).formatFullDate(selected), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Text(leave ? 'On leave' : summary(d)),
      Text('${c.packets(d)} packets'),
      if (!can) const Text('This date is locked.', style: TextStyle(color: Colors.deepOrange)),
      const SizedBox(height: 12),
      FilledButton.icon(
          icon: const Icon(Icons.edit_calendar),
          label: const Text('Change packets for this date'),
          onPressed: !can
              ? null
              : () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => DayPlanPage(c: c, date: selected)));
                  if (mounted) setState(() {});
                }),
      SwitchListTile(
          title: const Text('Leave / skip this date'),
          value: leave,
          onChanged: can ? (v) => run(() => saveDay(c, selected, leave: v, mix: c.dayMix[d])) : null),
      if (widget.onVacation != null)
        OutlinedButton(onPressed: () => run(widget.onVacation!), child: const Text('Leave for multiple dates')),
      if (widget.onResume != null) ...[
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => run(widget.onResume!), child: const Text('Resume normal delivery')),
      ],
    ]);
    return LayoutBuilder(
      builder: (context, size) => size.maxWidth >= 900
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: grid),
              const SizedBox(width: 12),
              Expanded(child: side),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [side, grid]),
    );
  }
}
