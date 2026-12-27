// Welcome page with the sign-in card.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_screens.dart';
import 'contact.dart';
import 'milkway_app.dart';
import 'register_screen.dart';

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});
  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final email = TextEditingController(), password = TextEditingController();
  String role = 'customer';
  bool hidden = true, remember = false, busy = false;

  @override
  void initState() {
    super.initState();
    // Only the email is remembered. The browser can save the password safely.
    SharedPreferences.getInstance().then((p) {
      final saved = p.getString('email');
      if (saved != null && mounted) {
        setState(() {
          email.text = saved;
          remember = true;
        });
      }
    });
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> signIn() async {
    if (busy) return;
    final login = loginEmail(email.text);
    if (login.isEmpty || password.text.isEmpty) return toast(context, 'Enter your email or 10-digit mobile number, and password');
    setState(() => busy = true);
    final auth = FirebaseAuth.instance;
    try {
      final result = await auth.signInWithEmailAndPassword(email: login, password: password.text);
      final uid = result.user!.uid;
      final me = (await users.doc(uid).get()).data();
      if (me == null || me['role'] != role || me['rejected'] == true) throw 'This account cannot use this login. Check the tab you selected.';
      if (role == 'staff' && me['approved'] != true) throw 'Waiting for admin approval.';
      final prefs = await SharedPreferences.getInstance();
      remember ? await prefs.setString('email', email.text.trim()) : await prefs.remove('email');
      password.clear();
      if (!mounted) return;
      setState(() => busy = false);
      await openApp(context, uid, role, me);
    } catch (e) {
      await auth.signOut();
      if (mounted) toast(context, e is FirebaseAuthException ? e.message ?? e.code : '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> reset() async {
    if (!email.text.contains('@')) return toast(context, 'Type your email. For a mobile number login, ask your admin.');
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.text.trim());
      if (mounted) toast(context, 'If that email has an account, a reset link has been sent');
    } on FirebaseAuthException catch (e) {
      if (mounted) toast(context, e.message ?? e.code);
    }
  }

  Widget card() => Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AutofillGroup(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: logo()),
              const Text('Sign In to Your Account', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              SegmentedButton<String>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(selectedBackgroundColor: green, selectedForegroundColor: Colors.white),
                segments: const [
                  ButtonSegment(value: 'customer', label: Text('Customer')),
                  ButtonSegment(value: 'staff', label: Text('Delivery Staff')),
                  ButtonSegment(value: 'admin', label: Text('Admin')),
                ],
                selected: {role},
                onSelectionChanged: (s) => setState(() => role = s.first),
              ),
              const SizedBox(height: 18),
              TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  decoration: const InputDecoration(labelText: 'Email or mobile number', prefixIcon: Icon(Icons.person_outline), border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(
                  controller: password,
                  obscureText: hidden,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => signIn(),
                  decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                          icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => hidden = !hidden)))),
              Row(children: [
                Checkbox(value: remember, onChanged: (v) => setState(() => remember = v ?? false)),
                const Expanded(child: Text('Remember my login')),
                TextButton(onPressed: reset, child: const Text('Forgot Password?')),
              ]),
              const SizedBox(height: 8),
              FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: green, minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                  onPressed: busy ? null : signIn,
                  child: Text(busy ? 'Please wait...' : 'Sign In')),
              const Divider(height: 32),
              Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                const Text('New to Milkyway?'),
                TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                    child: const Text('Register Now')),
              ]),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const headline = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Fresh milk delivered\nto your home', style: TextStyle(fontSize: 44, height: 1.2, color: Colors.white, fontWeight: FontWeight.bold)),
      SizedBox(height: 12),
      Text('One platform for customers, delivery staff and administrators.', style: TextStyle(color: Colors.white)),
    ]);
    final form = Center(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: SizedBox(width: 420, child: card())));
    return Scaffold(
      backgroundColor: const Color(0xFF101C3D),
      body: Container(
        constraints: const BoxConstraints.expand(),
        decoration: const BoxDecoration(
            image: DecorationImage(image: AssetImage('assets/clear_bg.png'), fit: BoxFit.cover, alignment: Alignment.bottomLeft)),
        child: LayoutBuilder(
          builder: (context, size) => size.maxWidth < 900
              ? form
              : Row(children: [
                  const Expanded(flex: 3, child: Align(alignment: Alignment(0, -.75), child: headline)),
                  Expanded(flex: 2, child: form),
                ]),
        ),
      ),
    );
  }
}
