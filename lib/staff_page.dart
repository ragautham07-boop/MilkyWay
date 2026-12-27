// Staff list, adding staff, and licence review.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'auth_screens.dart';
import 'milkway_app.dart';

class StaffPage extends StatefulWidget {
  const StaffPage({super.key, required this.search, required this.onChanged});
  final String search;
  final VoidCallback onChanged;
  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends State<StaffPage> {
  var list = users.where('role', isEqualTo: 'staff').get();

  void reload() {
    if (!mounted) return;
    setState(() {
      list = users.where('role', isEqualTo: 'staff').get();
    });
    widget.onChanged();
  }

  Future<void> save(String id, Map<String, Object> data) async {
    try {
      await users.doc(id).update(data);
      reload();
    } catch (e) {
      if (mounted) toast(context, 'Not saved: $e');
    }
  }

  Future<void> add() async {
    final data = <String, String>{};
    Widget field(String k, String label) => TextField(
        obscureText: k == 'password',
        decoration: InputDecoration(labelText: label),
        onChanged: (v) => data[k] = v.trim());
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add delivery staff'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            field('name', 'Name'),
            field('phone', 'Phone'),
            field('email', 'Login email'),
            field('password', 'Password (6+ characters)'),
            field('vehicle', 'Vehicle class (e.g. LMV)'),
            field('expiry', 'Licence expiry (dd-mm-yyyy)'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (['name', 'phone', 'email', 'password'].any((k) => (data[k] ?? '').isEmpty)) {
      return toast(context, 'Name, phone, email and password are required');
    }
    try {
      // A second Firebase app creates the login without signing the admin out.
      final app = Firebase.apps.any((a) => a.name == 'staffCreator')
          ? Firebase.app('staffCreator')
          : await Firebase.initializeApp(name: 'staffCreator', options: Firebase.app().options);
      final auth = FirebaseAuth.instanceFor(app: app);
      final result = await auth.createUserWithEmailAndPassword(email: data['email']!, password: data['password']!);
      data.remove('password');
      await users.doc(result.user!.uid).set({...data, 'role': 'staff', 'approved': false, 'route': routes.first});
      await auth.signOut();
      reload();
    } catch (e) {
      if (mounted) toast(context, 'Could not add staff: $e');
    }
  }

  Widget document(String label) => Expanded(
        child: Container(
          height: 80,
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: const Color(0xFFF1F1EE), borderRadius: BorderRadius.circular(8)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.image_outlined), Text(label)]),
        ),
      );

  Widget card(String id, int number, Map<String, dynamic> m) {
    final approved = m['approved'] == true;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_outline, color: green),
            title: Text('STF-${'$number'.padLeft(3, '0')}  ${m['name'] ?? ''}'),
            subtitle: Text('${m['phone'] ?? ''} • ${m['email'] ?? ''}'),
            trailing: Chip(
                backgroundColor: approved ? const Color(0xFFDFF0DA) : const Color(0xFFFDEBC4),
                label: Text(approved ? 'Approved' : 'Pending review')),
          ),
          Text('Licence number: ${m['licence'] ?? 'not given'}'),
          Text('Vehicle class: ${m['vehicle'] ?? 'not given'}'),
          Text('Expiry: ${m['expiry'] ?? 'not given'}'),
          Row(children: [document('Front document'), document('Back document')]),
          if (m['correction'] != null) Text('Correction asked: ${m['correction']}'),
          if (!approved)
            const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('🔒 Route locked until staff and licence are approved.')),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 8, children: [
            if (!approved)
              FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: const Text('Approve'),
                  onPressed: () => save(id, {'approved': true})),
            OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Request correction'),
                onPressed: () async {
                  final note = await ask(context, 'What should be corrected?');
                  if (note != null && note.isNotEmpty) await save(id, {'correction': note, 'approved': false});
                }),
            if (approved)
              DropdownButton<String>(
                  value: routes.contains(m['route']) ? m['route'] as String : routes.first,
                  items: [for (final r in routes) DropdownMenuItem(value: r, child: Text(r))],
                  onChanged: (r) => save(id, {'route': r!})),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(onPressed: add, icon: const Icon(Icons.person_add), label: const Text('Add staff'))),
        const SizedBox(height: 12),
        FutureBuilder(
          future: list,
          builder: (_, s) {
            if (s.hasError) return Text('Could not load staff: ${s.error}');
            if (!s.hasData) return const LinearProgressIndicator();
            final docs = s.data!.docs;
            final q = widget.search.toLowerCase();
            return Column(children: [
              for (var i = 0; i < docs.length; i++)
                if ('${docs[i].data()['name']} ${docs[i].data()['phone']}'.toLowerCase().contains(q))
                  card(docs[i].id, i + 1, docs[i].data()),
            ]);
          },
        ),
      ]);
}
