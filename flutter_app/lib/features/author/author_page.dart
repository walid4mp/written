import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthorPage extends StatefulWidget {
  const AuthorPage({super.key});
  @override
  State<AuthorPage> createState() => _AuthorPageState();
}

class _AuthorPageState extends State<AuthorPage> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _chapterTitle = TextEditingController();
  final _content = TextEditingController();
  late Future<List<Map<String, dynamic>>> _works;
  bool _saving = false;

  SupabaseClient get db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _works = _load();
  }

  Future<List<Map<String, dynamic>>> _load() => db.from('books')
      .select('id,title,status,created_at')
      .eq('author_id', db.auth.currentUser!.id)
      .order('created_at', ascending: false);

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _works = next);
    await next;
  }

  Future<void> _enableWriter() async {
    try {
      await db.rpc('register_as_writer');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تفعيل مساحة الكاتب.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تفعيل وضع الكاتب: $e')),
      );
    }
  }

  Future<void> _create() async {
    if (_saving) return;
    if (_title.text.trim().isEmpty || _content.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل عنوان الكتاب ومحتوى الفصل الأول.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final book = await db.from('books').insert({
        'author_id': db.auth.currentUser!.id,
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'language': 'ar',
      }).select('id').single();
      await db.from('chapters').insert({
        'book_id': book['id'],
        'position': 1,
        'title': _chapterTitle.text.trim().isEmpty ? 'الفصل الأول' : _chapterTitle.text.trim(),
        'content': _content.text.trim(),
      });
      _title.clear();
      _description.clear();
      _chapterTitle.clear();
      _content.clear();
      if (mounted) {
        Navigator.pop(context);
        await _refresh();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ الكتاب كمسودة.')),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حفظ العمل: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _submit(String bookId) async {
    try {
      await db.rpc('submit_book_for_review', params: {
        'p_book_id': bookId,
        'p_note': null,
      });
      await _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال الكتاب إلى لجنة المراجعة.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر إرسال الكتاب: $e')),
      );
    }
  }

  Future<void> _publish(String bookId) async {
    try {
      await db.rpc('publish_approved_book', params: {'p_book_id': bookId});
      await _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم نشر الكتاب.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر نشر الكتاب: $e')),
      );
    }
  }

  void _openEditor() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        left: 18, right: 18, top: 20,
      ),
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('عمل جديد', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        TextField(controller: _title, decoration: const InputDecoration(labelText: 'عنوان الكتاب')),
        const SizedBox(height: 8),
        TextField(controller: _description, decoration: const InputDecoration(labelText: 'وصف العمل')),
        const SizedBox(height: 8),
        TextField(controller: _chapterTitle, decoration: const InputDecoration(labelText: 'عنوان الفصل الأول')),
        const SizedBox(height: 8),
        TextField(controller: _content, minLines: 6, maxLines: 14, decoration: const InputDecoration(labelText: 'محتوى الفصل الأول')),
        const SizedBox(height: 12),
        FilledButton(onPressed: _saving ? null : _create, child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ المسودة والفصل')),
      ])),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        const Expanded(child: Text('مساحة الكاتب', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
        OutlinedButton(onPressed: _enableWriter, child: const Text('تفعيل الكاتب')),
        const SizedBox(width: 6),
        FilledButton.icon(onPressed: _openEditor, icon: const Icon(Icons.add), label: const Text('عمل جديد')),
      ]),
    ),
    Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _works,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Text('تعذر تحميل أعمالك: ${snapshot.error}'));
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return RefreshIndicator(onRefresh: _refresh, child: ListView(children: const [
          SizedBox(height: 130), Center(child: Text('ابدأ بإنشاء كتابك الأول.')),
        ]));
        return RefreshIndicator(onRefresh: _refresh, child: ListView(children: [
          for (final book in rows) Card(child: ExpansionTile(
            leading: const Icon(Icons.menu_book),
            title: Text(book['title'] as String? ?? 'بلا عنوان'),
            subtitle: Text('الحالة: ${book['status']}'),
            children: [Wrap(spacing: 8, children: [
              if (['draft', 'revision_required'].contains(book['status']))
                TextButton(onPressed: () => _submit(book['id'] as String), child: const Text('إرسال للمراجعة')),
              if (book['status'] == 'approved')
                TextButton(onPressed: () => _publish(book['id'] as String), child: const Text('نشر الكتاب')),
            ])],
          )),
        ]));
      },
    )),
  ]);

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _chapterTitle.dispose();
    _content.dispose();
    super.dispose();
  }
}
