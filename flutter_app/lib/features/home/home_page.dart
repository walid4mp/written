import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../library/library_page.dart';
import '../community/community_page.dart';
import '../messages/messages_page.dart';
import '../notifications/notifications_page.dart';
import '../author/author_page.dart';
import '../admin/admin_page.dart';
import '../committee/committee_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  int index = 0;
  List<String> roles = [];
  bool loading = true;
  final pages = const [LibraryPage(), CommunityPage(), MessagesPage(), NotificationsPage(), AuthorPage(), AdminPage(), CommitteePage()];
  final labels = const ['المكتبة','المجتمع','الرسائل','الإشعارات','الكتابة','الإدارة','اللجنة'];
  final icons = const [Icons.auto_stories,Icons.groups,Icons.chat_bubble_outline,Icons.notifications_none,Icons.edit_note,Icons.admin_panel_settings,Icons.fact_check];
  @override
  void initState() { super.initState(); loadRoles(); }
  Future<void> loadRoles() async {
    try {
      final rows = await Supabase.instance.client.from('user_roles').select('role').eq('user_id', Supabase.instance.client.auth.currentUser!.id);
      roles = rows.map<String>((e) => e['role'] as String).toList();
    } catch (_) { roles = ['reader']; }
    if (mounted) setState(() => loading = false);
  }
  @override
  Widget build(BuildContext context) {
    final visible = [0,1,2,3,4, ...(roles.contains('admin') ? [5] : <int>[]), ...(roles.contains('committee') ? [6] : <int>[])];
    final actual = visible[index.clamp(0, visible.length-1).toInt()];
    return Scaffold(
      appBar: AppBar(title: Text('KAWN • ${labels[actual]}'), actions: [
        IconButton(tooltip: 'الملف الشخصي', icon: const Icon(Icons.account_circle_outlined), onPressed: () => showModalBottomSheet(context: context, builder: (_) => SafeArea(child: ListTile(title: Text(Supabase.instance.client.auth.currentUser?.email ?? ''), subtitle: const Text('الحساب الحالي'), trailing: TextButton(onPressed: () async { await Supabase.instance.client.auth.signOut(); if (context.mounted) Navigator.pop(context); }, child: const Text('خروج')))))),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) : IndexedStack(index: actual, children: pages),
      bottomNavigationBar: NavigationBar(selectedIndex: index, onDestinationSelected: (v) => setState(() => index = v),
        destinations: [for (final i in visible) NavigationDestination(icon: Icon(icons[i]), label: labels[i])]),
    );
  }
}
