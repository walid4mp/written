import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _inviteEmail = TextEditingController();
  final _announcementTitle = TextEditingController();
  final _announcementBody = TextEditingController();
  bool _busy = false;

  SupabaseClient get db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 8, vsync: this);
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success)));
        setState(() {});
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشلت العملية: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<int> _count(String table) async {
    final rows = await db.from(table).select('id');
    return rows.length;
  }

  Future<void> _setRole(String userId, String role, bool grant) => _run(
    () async { await db.rpc('admin_set_role', params: {
      'p_user': userId, 'p_role': role, 'p_grant': grant,
    }); },
    grant ? 'تم منح الدور.' : 'تم سحب الدور.',
  );

  Future<void> _setAccountStatus(String userId, String status) => _run(
    () async { await db.rpc('admin_set_account_status', params: {
      'p_user': userId, 'p_status': status,
    }); },
    'تم تحديث حالة الحساب.',
  );

  Future<void> _setBookStatus(String bookId, String status) => _run(
    () async { await db.from('books').update({'status': status}).eq('id', bookId); },
    'تم تحديث حالة الكتاب.',
  );

  Future<void> _setReportStatus(String reportId, String status) => _run(
    () async { await db.from('reports').update({
      'status': status,
      'handled_by': db.auth.currentUser!.id,
    }).eq('id', reportId); },
    'تم تحديث البلاغ.',
  );

  Future<void> _inviteCommittee() async {
    final email = _inviteEmail.text.trim();
    if (!email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل بريداً إلكترونياً صحيحاً.')),
      );
      return;
    }
    await _run(() async {
      final token = await db.rpc('admin_create_committee_invite', params: {'p_email': email});
      _inviteEmail.clear();
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
        title: const Text('رمز دعوة اللجنة'),
        content: SelectableText('$token'),
        actions: [TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إغلاق'),
        )],
      ));
    }, 'تم إنشاء الدعوة. انسخ الرمز وأرسله للعضو.');
  }

  Future<void> _editSetting(Map<String, dynamic> setting) async {
    final controller = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(setting['value']));
    final value = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: Text('تعديل ${setting['key']}'),
      content: TextField(controller: controller, minLines: 4, maxLines: 12, decoration: const InputDecoration(hintText: 'قيمة JSON صحيحة')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('حفظ')),
      ],
    ));
    if (value == null) return;
    await _run(() async {
      final decoded = jsonDecode(value);
      await db.from('app_settings').update({'value': decoded, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('key', setting['key']);
    }, 'تم حفظ الإعداد.');
  }

  Widget _dashboard() => FutureBuilder<List<int>>(
    future: Future.wait([_count('profiles'), _count('books'), _count('posts'), _count('reports')]),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Text('تعذر تحميل الإحصاءات: ${snapshot.error}'));
      final values = snapshot.data ?? [0, 0, 0, 0];
      const labels = ['المستخدمون', 'الكتب', 'المنشورات', 'البلاغات'];
      const icons = [Icons.people, Icons.menu_book, Icons.forum, Icons.flag];
      return RefreshIndicator(onRefresh: () async => setState(() {}), child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('نظرة عامة على المنصة', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            childAspectRatio: 1.55,
            children: [for (var i = 0; i < labels.length; i++) Card(child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icons[i]), const Spacer(),
                Text('${values[i]}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                Text(labels[i]),
              ]),
            ))],
          ),
          const Card(child: ListTile(
            leading: Icon(Icons.verified_user),
            title: Text('التحكم محمي من قاعدة البيانات'),
            subtitle: Text('تُنفّذ صلاحيات الإدارة عبر سياسات RLS ودوال RPC المعرّفة في migrations.'),
          )),
        ],
      ));
    },
  );

  Widget _users() => FutureBuilder<List<Map<String, dynamic>>>(
    future: db.from('profiles').select('id,username,display_name,status,created_at').order('created_at', ascending: false).limit(200),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Text('تعذر تحميل المستخدمين: ${snapshot.error}'));
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return const Center(child: Text('لا يوجد مستخدمون.'));
      return ListView.builder(itemCount: rows.length, itemBuilder: (context, index) {
        final user = rows[index];
        final id = user['id'] as String;
        final status = user['status'] as String? ?? 'active';
        return Card(child: ExpansionTile(
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text(user['display_name'] as String? ?? user['username'] as String? ?? 'مستخدم'),
          subtitle: Text('@${user['username'] ?? '—'} • $status'),
          children: [
            Wrap(spacing: 8, children: [
              for (final role in ['writer', 'committee']) OutlinedButton(
                onPressed: _busy ? null : () => _setRole(id, role, true),
                child: Text('منح $role'),
              ),
              for (final role in ['writer', 'committee']) OutlinedButton(
                onPressed: _busy ? null : () => _setRole(id, role, false),
                child: Text('سحب $role'),
              ),
            ]),
            Wrap(spacing: 8, children: [
              for (final value in ['active', 'suspended', 'banned']) TextButton(
                onPressed: _busy ? null : () => _setAccountStatus(id, value),
                child: Text(value),
              ),
            ]),
          ],
        ));
      });
    },
  );

  Widget _books() => FutureBuilder<List<Map<String, dynamic>>>(
    future: db.from('books').select('id,title,status,author_id,created_at').order('created_at', ascending: false).limit(200),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Text('تعذر تحميل الكتب: ${snapshot.error}'));
      final rows = snapshot.data ?? [];
      return ListView(children: [for (final book in rows) Card(child: ExpansionTile(
        leading: const Icon(Icons.menu_book),
        title: Text(book['title'] as String? ?? 'بلا عنوان'),
        subtitle: Text('الحالة: ${book['status']}'),
        children: [Wrap(spacing: 6, children: [
          for (final status in ['draft', 'submitted', 'under_review', 'revision_required', 'approved', 'published', 'rejected'])
            TextButton(onPressed: _busy ? null : () => _setBookStatus(book['id'] as String, status), child: Text(status)),
        ])],
      ))]);
    },
  );

  Widget _reports() => FutureBuilder<List<Map<String, dynamic>>>(
    future: db.from('reports').select('id,target_type,target_id,reason,status,created_at').order('created_at', ascending: false).limit(200),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Text('تعذر تحميل البلاغات: ${snapshot.error}'));
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return const Center(child: Text('لا توجد بلاغات.'));
      return ListView(children: [for (final report in rows) Card(child: ListTile(
        title: Text('${report['target_type']} • ${report['status']}'),
        subtitle: Text('${report['reason']}\nالمعرّف: ${report['target_id']}'),
        isThreeLine: true,
        trailing: PopupMenuButton<String>(
          onSelected: (value) => _setReportStatus(report['id'] as String, value),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'reviewing', child: Text('قيد المراجعة')),
            PopupMenuItem(value: 'resolved', child: Text('تم الحل')),
            PopupMenuItem(value: 'dismissed', child: Text('رفض البلاغ')),
          ],
        ),
      ))]);
    },
  );

  Widget _settings() => FutureBuilder<List<Map<String, dynamic>>>(
    future: db.from('app_settings').select('key,value,updated_at').order('key'),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Text('تعذر تحميل الإعدادات: ${snapshot.error}'));
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return const Center(child: Text('لم تتم إضافة إعدادات بعد.'));
      return ListView(children: [for (final setting in rows) ListTile(
        leading: const Icon(Icons.tune),
        title: Text(setting['key'] as String),
        subtitle: Text(const JsonEncoder().convert(setting['value']), maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: IconButton(icon: const Icon(Icons.edit), onPressed: () => _editSetting(setting)),
      )]);
    },
  );

  Widget _announcements() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('إرسال إشعار عام لجميع المستخدمين', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    const SizedBox(height: 12),
    TextField(controller: _announcementTitle, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الإشعار')),
    const SizedBox(height: 8),
    TextField(controller: _announcementBody, minLines: 3, maxLines: 6, maxLength: 1000, decoration: const InputDecoration(labelText: 'نص الإشعار')),
    const SizedBox(height: 10),
    FilledButton(onPressed: _busy ? null : () => _run(() async {
      if (_announcementTitle.text.trim().isEmpty) throw Exception('عنوان الإشعار مطلوب');
      await db.from('notifications').insert({
        'user_id': null,
        'type': 'announcement',
        'title': _announcementTitle.text.trim(),
        'body': _announcementBody.text.trim(),
        'data': <String, dynamic>{},
      });
      _announcementTitle.clear();
      _announcementBody.clear();
    }, 'تم إنشاء الإشعار العام.'), child: const Text('إرسال الإشعار')),
  ]);

  Widget _auditLog() => FutureBuilder<List<Map<String, dynamic>>>(
    future: db.from('admin_audit_log').select('id,action,target_type,target_id,details,created_at').order('created_at', ascending: false).limit(150),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Text('تعذر تحميل سجل التدقيق: ${snapshot.error}'));
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return const Center(child: Text('سجل التدقيق فارغ.'));
      return ListView(children: [for (final row in rows) ListTile(
        leading: const Icon(Icons.history),
        title: Text(row['action'] as String? ?? ''),
        subtitle: Text('${row['target_type'] ?? ''} ${row['target_id'] ?? ''}\n${const JsonEncoder().convert(row['details'])}'),
        isThreeLine: true,
      )]);
    },
  );

  Widget _committee() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('دعوة عضو إلى لجنة المراجعة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    const SizedBox(height: 12),
    TextField(controller: _inviteEmail, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني')),
    const SizedBox(height: 10),
    FilledButton(onPressed: _busy ? null : _inviteCommittee, child: const Text('إنشاء دعوة')),
    const SizedBox(height: 12),
    const Text('يعرض النظام رمز الدعوة مرة واحدة فقط؛ أرسله للعضو ليقبله من حسابه. لا يتم تخزين الرمز الخام في قاعدة البيانات.'),
  ]);

  @override
  Widget build(BuildContext context) => Column(children: [
    Material(
      color: Theme.of(context).colorScheme.surface,
      child: TabBar(
        controller: _tabs,
        isScrollable: true,
        tabs: const [
          Tab(text: 'الرئيسية'), Tab(text: 'المستخدمون'), Tab(text: 'الكتب'),
          Tab(text: 'البلاغات'), Tab(text: 'الإعدادات'), Tab(text: 'اللجنة'),
          Tab(text: 'إشعار عام'), Tab(text: 'سجل الإدارة'),
        ],
      ),
    ),
    Expanded(child: TabBarView(controller: _tabs, children: [
      _dashboard(), _users(), _books(), _reports(), _settings(), _committee(),
      _announcements(), _auditLog(),
    ])),
  ]);

  @override
  void dispose() {
    _tabs.dispose();
    _inviteEmail.dispose();
    _announcementTitle.dispose();
    _announcementBody.dispose();
    super.dispose();
  }
}
