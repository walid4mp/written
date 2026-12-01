import 'package:flutter_test/flutter_test.dart';
import 'package:kawn_library/app.dart';

void main() {
  testWidgets('shows setup guidance when Supabase is not configured', (tester) async {
    await tester.pumpWidget(const KawnApp(supabaseConfigured: false));

    expect(find.text('مرحباً بك في مكتبة الكون'), findsOneWidget);
    expect(
      find.textContaining('SUPABASE_URL و SUPABASE_ANON_KEY'),
      findsOneWidget,
    );
  });
}
