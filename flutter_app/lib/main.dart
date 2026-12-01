import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  var supabaseConfigured = false;
  String? startupError;
  final url = supabaseUrl.trim();
  final anonKey = supabaseAnonKey.trim();

  if (url.isEmpty || anonKey.isEmpty) {
    startupError = 'missing_config';
  } else {
    try {
      await Supabase.initialize(url: url, anonKey: anonKey);
      supabaseConfigured = true;
    } catch (error, stackTrace) {
      debugPrint('KAWN Supabase initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      startupError = 'initialization_failed';
    }
  }

  runApp(KawnApp(
    supabaseConfigured: supabaseConfigured,
    startupError: startupError,
  ));
}
