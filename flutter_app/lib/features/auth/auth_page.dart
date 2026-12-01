import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}
class _AuthPageState extends State<AuthPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  final username = TextEditingController();
  bool signup = false, busy = false, obscure = true;
  String? error, notice;
  SupabaseClient get db => Supabase.instance.client;

  Future<void> submit() async {
    setState(() { busy = true; error = null; notice = null; });
    try {
      if (email.text.trim().isEmpty || !email.text.trim().contains('@')) {
        throw Exception('أدخل بريداً إلكترونياً صحيحاً.');
      }
      if (password.text.length < 6) {
        throw Exception('كلمة المرور يجب أن تكون 6 أحرف على الأقل.');
      }
      if (signup && username.text.trim().length < 3) {
        throw Exception('اسم المستخدم يجب أن يكون 3 أحرف على الأقل.');
      }
      if (signup) {
        final result = await db.auth.signUp(
          email: email.text.trim(), password: password.text,
          data: {'username': username.text.trim()},
        );
        // The database auth trigger creates the profile and reader role.
        // Avoid a second client-side profile write that could violate the
        // username constraint or race the trigger.
        notice = result.session == null
            ? 'تم إنشاء الحساب. افتح رابط التأكيد المرسل إلى بريدك الإلكتروني.'
            : 'تم إنشاء الحساب بنجاح.';
      } else {
        await db.auth.signInWithPassword(email: email.text.trim(), password: password.text);
      }
    } on AuthException catch (e) { error = e.message; }
      catch (e) { error = 'تعذر إكمال العملية: $e'; }
    if (mounted) setState(() => busy = false);
  }

  Future<void> resetPassword() async {
    if (email.text.trim().isEmpty) { setState(() => error = 'أدخل بريدك الإلكتروني أولاً.'); return; }
    try {
      await db.auth.resetPasswordForEmail(email.text.trim());
      setState(() => notice = 'أرسلنا رابط استعادة كلمة المرور إذا كان البريد مسجلاً.');
    } catch (e) { setState(() => error = '$e'); }
  }

  Future<void> google() async {
    try {
      await db.auth.signInWithOAuth(OAuthProvider.google, redirectTo: 'com.kawn.library://login-callback/');
    } catch (e) { setState(() => error = 'تعذر بدء تسجيل Google: $e'); }
  }

  @override
  void dispose() { email.dispose(); password.dispose(); username.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.auto_stories_rounded, size: 68, color: Color(0xFF6554C0)),
          const SizedBox(height: 12),
          const Text('مكتبة الكون', textAlign: TextAlign.center, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
          const Text('اقرأ، اكتب، وانضم إلى مجتمع الأدب', textAlign: TextAlign.center),
          const SizedBox(height: 28),
          Text(signup ? 'إنشاء حساب جديد' : 'تسجيل الدخول', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          if (signup) ...[
            const SizedBox(height: 12),
            TextField(controller: username, decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixIcon: Icon(Icons.person_outline))),
          ],
          const SizedBox(height: 12),
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.email_outlined))),
          const SizedBox(height: 12),
          TextField(controller: password, obscureText: obscure, decoration: InputDecoration(labelText: 'كلمة المرور', prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(icon: Icon(obscure ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => obscure = !obscure)))),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.red))),
          if (notice != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(notice!, style: const TextStyle(color: Colors.green))),
          const SizedBox(height: 18),
          FilledButton(onPressed: busy ? null : submit, child: Padding(padding: const EdgeInsets.all(12), child: Text(busy ? 'يرجى الانتظار...' : signup ? 'إنشاء الحساب' : 'دخول'))),
          if (!signup) TextButton(onPressed: resetPassword, child: const Text('نسيت كلمة المرور؟')),
          OutlinedButton.icon(onPressed: google, icon: const Icon(Icons.g_mobiledata, size: 28), label: const Text('المتابعة باستخدام Google')),
          TextButton(onPressed: () => setState(() { signup = !signup; error = null; notice = null; }), child: Text(signup ? 'لديك حساب؟ سجّل الدخول' : 'ليس لديك حساب؟ أنشئ حساباً')),
        ],
      )),
    ))),
  );
}
