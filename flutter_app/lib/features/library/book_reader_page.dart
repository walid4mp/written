import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BookReaderPage extends StatefulWidget {
  final Map<String, dynamic> book;
  const BookReaderPage({super.key, required this.book});
  @override
  State<BookReaderPage> createState() => _BookReaderPageState();
}

class _BookReaderPageState extends State<BookReaderPage> {
  List<Map<String, dynamic>> chapters = [];
  int current = 0;
  bool loading = true;
  String? loadError;
  SupabaseClient get db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await db.from('chapters')
          .select('id,title,content,position')
          .eq('book_id', widget.book['id'])
          .order('position');
      chapters = rows;
      if (rows.isNotEmpty && db.auth.currentUser != null) {
        try {
          final progress = await db.from('reading_progress')
              .select('chapter_id')
              .eq('user_id', db.auth.currentUser!.id)
              .eq('book_id', widget.book['id'])
              .maybeSingle();
          final savedIndex = rows.indexWhere((row) => row['id'] == progress?['chapter_id']);
          if (savedIndex >= 0) current = savedIndex;
        } catch (_) {}
        await db.rpc('increment_read_count', params: {'p_book_id': widget.book['id']});
      }
    } catch (e) {
      loadError = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _saveProgress() async {
    if (chapters.isEmpty || db.auth.currentUser == null) return;
    final percent = ((current + 1) / chapters.length) * 100;
    try {
      await db.from('reading_progress').upsert({
        'user_id': db.auth.currentUser!.id,
        'book_id': widget.book['id'],
        'chapter_id': chapters[current]['id'],
        'percent': percent,
      }, onConflict: 'user_id,book_id');
    } catch (_) {}
  }

  Future<void> _changeChapter(int next) async {
    if (next < 0 || next >= chapters.length) return;
    setState(() => current = next);
    await _saveProgress();
  }

  Future<void> _bookmark() async {
    if (chapters.isEmpty || db.auth.currentUser == null) return;
    try {
      await db.from('bookmarks').insert({
        'user_id': db.auth.currentUser!.id,
        'book_id': widget.book['id'],
        'chapter_id': chapters[current]['id'],
        'note': 'إشارة مرجعية أثناء القراءة',
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الإشارة المرجعية.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حفظ الإشارة: $e')),
      );
    }
  }

  Future<void> _rateBook() async {
    var rating = 5;
    final review = TextEditingController();
    final result = await showDialog<bool>(context: context, builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('تقييم الكتاب'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<int>(
            value: rating,
            decoration: const InputDecoration(labelText: 'التقييم'),
            items: [for (var i = 5; i >= 1; i--) DropdownMenuItem(value: i, child: Text('$i / 5'))],
            onChanged: (value) { if (value != null) setDialogState(() => rating = value); },
          ),
          TextField(controller: review, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'رأيك (اختياري)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ التقييم')),
        ],
      ),
    ));
    if (result != true) { review.dispose(); return; }
    try {
      await db.from('reviews').upsert({
        'book_id': widget.book['id'],
        'user_id': db.auth.currentUser!.id,
        'rating': rating,
        'body': review.text.trim(),
      }, onConflict: 'book_id,user_id');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ تقييمك.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حفظ التقييم: $e')),
      );
    } finally {
      review.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.book['title'] as String? ?? 'القراءة'),
      actions: [
        IconButton(tooltip: 'إشارة مرجعية', onPressed: _bookmark, icon: const Icon(Icons.bookmark_add_outlined)),
        IconButton(tooltip: 'تقييم الكتاب', onPressed: _rateBook, icon: const Icon(Icons.star_outline)),
      ],
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : loadError != null
            ? Center(child: Padding(padding: const EdgeInsets.all(20), child: Text('تعذر تحميل الكتاب: $loadError')))
            : chapters.isEmpty
                ? const Center(child: Text('لا توجد فصول متاحة لهذا الكتاب.'))
                : Column(children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(widget.book['title'] as String? ?? '', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    ),
                    Expanded(child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 8, 22, 30),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text(chapters[current]['title'] as String? ?? '', style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 20),
                        SelectableText(chapters[current]['content'] as String? ?? '', textAlign: TextAlign.start, style: const TextStyle(fontSize: 19, height: 1.9)),
                      ]),
                    )),
                    SafeArea(child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        Expanded(child: OutlinedButton(onPressed: current > 0 ? () => _changeChapter(current - 1) : null, child: const Text('الفصل السابق'))),
                        const SizedBox(width: 12),
                        Expanded(child: FilledButton(onPressed: current < chapters.length - 1 ? () => _changeChapter(current + 1) : null, child: const Text('الفصل التالي'))),
                      ]),
                    )),
                  ]),
  );
}
