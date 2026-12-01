import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'book_reader_page.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  String query = '';
  late Future<List<Map<String, dynamic>>> _books;

  @override
  void initState() {
    super.initState();
    _books = load();
  }

  Future<List<Map<String, dynamic>>> load() async {
    final term = query.trim();
    final client = Supabase.instance.client;
    if (term.isEmpty) {
      return client.from('books')
          .select('id,title,description,cover_url,language,read_count,rating_avg,author_id')
          .eq('status', 'published')
          .order('created_at', ascending: false)
          .limit(60);
    }
    // Apply ilike while this is still a filter builder; do not append it
    // after order/limit, which changes the PostgREST builder type.
    return client.from('books')
        .select('id,title,description,cover_url,language,read_count,rating_avg,author_id')
        .eq('status', 'published')
        .ilike('title', '%$term%')
        .order('created_at', ascending: false)
        .limit(60);
  }

  void _search(String value) {
    query = value;
    setState(() => _books = load());
  }

  Future<void> _refresh() async {
    final next = load();
    setState(() => _books = next);
    await next;
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(
      padding: const EdgeInsets.all(16),
      child: TextField(
        decoration: const InputDecoration(
          hintText: 'ابحث عن كتاب أو رواية...',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: _search,
      ),
    ),
    Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _books,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text('تعذر تحميل الكتب.\n${snapshot.error}', textAlign: TextAlign.center),
          ));
        }
        final books = snapshot.data ?? [];
        if (books.isEmpty) return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(children: const [
            SizedBox(height: 120),
            _EmptyBooks(),
          ]),
        );
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: books.length,
            itemBuilder: (context, index) {
              final book = books[index];
              return Card(child: ListTile(
                leading: Container(
                  width: 52,
                  height: 68,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.menu_book),
                ),
                title: Text('${book['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${book['description'] ?? ''}\n⭐ ${book['rating_avg'] ?? 0}  •  ${book['read_count'] ?? 0} قراءة',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => BookReaderPage(book: book),
                )),
              ));
            },
          ),
        );
      },
    )),
  ]);
}

class _EmptyBooks extends StatelessWidget {
  const _EmptyBooks();
  @override
  Widget build(BuildContext context) => const Center(child: Padding(
    padding: EdgeInsets.all(30),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.menu_book_outlined, size: 60),
      SizedBox(height: 12),
      Text('لا توجد كتب منشورة بعد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      Text('ستظهر هنا الأعمال بعد اعتمادها ونشرها.'),
    ]),
  ));
}
