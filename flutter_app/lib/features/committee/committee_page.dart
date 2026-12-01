import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CommitteePage extends StatefulWidget {
  const CommitteePage({super.key});
  @override
  State<CommitteePage> createState() => _CommitteePageState();
}

class _CommitteePageState extends State<CommitteePage> {
  late Future<List<Map<String, dynamic>>> _submissions;
  bool _busy = false;
  SupabaseClient get db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _submissions = _load();
  }

  Future<List<Map<String, dynamic>>> _load() => db.from('book_submissions')
      .select('id,book_id,status,assigned_to,author_note,created_at,books(title,description)')
      .inFilter('status', ['submitted', 'under_review'])
      .order('created_at', ascending: true);

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _submissions = next);
    await next;
  }

  Future<void> _claim(Map<String, dynamic> submission) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await db.rpc('committee_claim_submission', params: {
        'p_submission_id': submission['id'],
      });
      // The decision RPC updates this review row; create it after assignment.
      await db.from('editorial_reviews').insert({
        'submission_id': submission['id'],
        'reviewer_id': db.auth.currentUser!.id,
      });
      await _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم استلام العمل للمراجعة.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر استلام العمل: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(String submissionId, String decision) async {
    final reportController = TextEditingController();
    final report = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: const Text('تقرير المراجعة'),
      content: TextField(controller: reportController, minLines: 3, maxLines: 8, decoration: const InputDecoration(hintText: 'اكتب الملاحظات والتوصيات للكاتب')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, reportController.text.trim()), child: const Text('إرسال القرار')),
      ],
    ));
    if (report == null || _busy) return;
    setState(() => _busy = true);
    try {
      await db.rpc('committee_decide', params: {
        'p_submission_id': submissionId,
        'p_decision': decision,
        'p_report': report,
      });
      await _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيل قرار اللجنة وإشعار الكاتب.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تسجيل القرار: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _submissions,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text('تعذر تحميل أعمال اللجنة. تأكد من دور committee وصلاحيات RLS.\n${snapshot.error}', textAlign: TextAlign.center),
      ));
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return RefreshIndicator(onRefresh: _refresh, child: ListView(children: const [
        SizedBox(height: 140), Center(child: Text('لا توجد أعمال بانتظار المراجعة.')),
      ]));
      final me = db.auth.currentUser!.id;
      return RefreshIndicator(onRefresh: _refresh, child: ListView(padding: const EdgeInsets.all(12), children: [
        for (final row in rows) ...[
          Card(child: ExpansionTile(
            leading: const Icon(Icons.rate_review_outlined),
            title: Text(row['books']?['title'] as String? ?? 'عمل بلا عنوان'),
            subtitle: Text('الحالة: ${row['status']}'),
            children: [
              Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(row['books']?['description'] as String? ?? ''),
                if ((row['author_note'] as String? ?? '').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('ملاحظة الكاتب: ${row['author_note']}'),
                ],
                const SizedBox(height: 10),
                if (row['status'] == 'submitted')
                  FilledButton(onPressed: _busy ? null : () => _claim(row), child: const Text('استلام للمراجعة')),
                if (row['status'] == 'under_review' && row['assigned_to'] == me)
                  Wrap(spacing: 8, children: [
                    FilledButton(onPressed: _busy ? null : () => _decide(row['id'] as String, 'approve'), child: const Text('موافقة')),
                    OutlinedButton(onPressed: _busy ? null : () => _decide(row['id'] as String, 'revision_required'), child: const Text('طلب تعديلات')),
                    TextButton(onPressed: _busy ? null : () => _decide(row['id'] as String, 'reject'), child: const Text('رفض')),
                  ]),
                if (row['status'] == 'under_review' && row['assigned_to'] != me)
                  const Text('هذا العمل مستلم من مراجع آخر.'),
              ])),
            ],
          )),
        ],
      ]));
    },
  );
}
