import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CommunityPage extends StatefulWidget {
  const CommunityPage({super.key});
  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  final _text = TextEditingController();
  late Future<List<Map<String, dynamic>>> _posts;
  bool _publishing = false;

  @override
  void initState() {
    super.initState();
    _posts = _load();
  }

  Future<List<Map<String, dynamic>>> _load() => Supabase.instance.client
      .from('posts')
      .select('id,user_id,body,created_at')
      .eq('is_hidden', false)
      .order('created_at', ascending: false)
      .limit(60);

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _posts = next);
    await next;
  }

  Future<void> _publish() async {
    final body = _text.text.trim();
    if (body.isEmpty || _publishing) return;
    setState(() => _publishing = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('يجب تسجيل الدخول أولاً');
      await Supabase.instance.client.from('posts').insert({
        'user_id': user.id,
        'body': body,
      });
      _text.clear();
      await _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم نشر مشاركتك.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر النشر: $e')),
      );
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(
      padding: const EdgeInsets.all(12),
      child: Card(child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          TextField(
            controller: _text,
            maxLines: 3,
            maxLength: 2000,
            decoration: const InputDecoration(
              hintText: 'شارك فكرة أو اقتباساً أدبياً...',
              border: InputBorder.none,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _publishing ? null : _publish,
              icon: const Icon(Icons.send),
              label: Text(_publishing ? 'جارٍ النشر...' : 'نشر'),
            ),
          ),
        ]),
      )),
    ),
    Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _posts,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('تعذر تحميل المجتمع: ${snapshot.error}'));
        }
        final posts = snapshot.data ?? [];
        if (posts.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(children: const [
              SizedBox(height: 140),
              Center(child: Text('كن أول من يشارك في المجتمع.')),
            ]),
          );
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.builder(
            itemCount: posts.length,
            itemBuilder: (context, index) {
              final post = posts[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(post['body'] as String? ?? ''),
                  subtitle: const Text('عضو في مجتمع مكتبة الكون'),
                ),
              );
            },
          ),
        );
      },
    )),
  ]);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }
}
