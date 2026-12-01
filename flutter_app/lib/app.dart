import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'features/auth/auth_page.dart';
import 'features/home/home_page.dart';

class KawnApp extends StatelessWidget {
  /// Set to true only after Supabase.initialize has completed successfully.
  /// Keeping this explicit also makes the unconfigured state testable without
  /// touching Supabase.instance before it has been initialized.
  final bool supabaseConfigured;

  const KawnApp({super.key, this.supabaseConfigured = false});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'مكتبة الكون | KAWN',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6554C0)),
      scaffoldBackgroundColor: const Color(0xFFF8F7FC),
      appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      ),
    ),
    home: supabaseConfigured
      ? StreamBuilder<AuthState>(
          stream: Supabase.instance.client.auth.onAuthStateChange,
          builder: (context, snapshot) {
            final session = Supabase.instance.client.auth.currentSession;
            return session == null ? const AuthPage() : const HomePage();
          },
        )
      : const SetupRequiredPage(),
  );
}

class SetupRequiredPage extends StatelessWidget {
  const SetupRequiredPage({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: Padding(
      padding: EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.auto_stories_rounded, size: 64, color: Color(0xFF6554C0)),
        SizedBox(height: 16),
        Text('مرحباً بك في مكتبة الكون', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        SizedBox(height: 8),
        Text('يلزم إعداد SUPABASE_URL و SUPABASE_ANON_KEY لتفعيل تسجيل الدخول والبيانات.', textAlign: TextAlign.center),
      ]),
    )),
  );
}
