import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key});
  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  final _username = TextEditingController();
  final _body = TextEditingController();
  late Future<List<Map<String, dynamic>>> _messages;
  bool _sending = false;
  SupabaseClient get db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _messages = _load();
  }

  Future<List<Map<String, dynamic>>> _load() {
    final id = db.auth.currentUser!.id;
    return db.from('messages')
        .select('id,sender_id,recipient_id,body,created_at,read_at')
        .or('sender_id.eq.$id,recipient_id.eq.$id')
        .order('created_at', ascending: false)
        .limit(100);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _messages = next);
    await next;
  }

  Future<void> _send() async {
    if (_sending) return;
    final username = _username.text.trim().replaceFirst(RegExp(r'^@'), '');
    final body = _body.text.trim();
    if (username.isEmpty || body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل اسم المستخدم ونص الرسالة.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      final recipient = await db.from('profiles')
          .select('id,username')
          .eq('username', username)
          .maybeSingle();
      if (recipient == null) throw Exception('لم يتم العثور على هذا المستخدم.');
      if (recipient['id'] == db.auth.currentUser!.id) throw Exception('لا يمكنك مراسلة نفسك.');
      await db.from('messages').insert({
        'sender_id': db.auth.currentUser!.id,
        'recipient_id': recipient['id'],
        'body': body,
      });
      _body.clear();
      await _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إرسال الرسالة إلى @${recipient['username']}.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر إرسال الرسالة: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: const EdgeInsets.all(12), child: Card(child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(children: [
        TextField(controller: _username, decoration: const InputDecoration(labelText: 'اسم المستخدم للمستلم', prefixText: '@')),
        const SizedBox(height: 8),
        TextField(controller: _body, minLines: 2, maxLines: 4, maxLength: 4000, decoration: const InputDecoration(labelText: 'اكتب رسالتك')),
        Align(alignment: Alignment.centerLeft, child: FilledButton.icon(
          onPressed: _sending ? null : _send,
          icon: const Icon(Icons.send),
          label: Text(_sending ? 'جارٍ الإرسال...' : 'إرسال'),
        )),
      ]),
    ))),
    Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _messages,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Text('تعذر تحميل الرسائل: ${snapshot.error}'));
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return RefreshIndicator(onRefresh: _refresh, child: ListView(children: const [
          SizedBox(height: 120), Center(child: Text('لا توجد رسائل بعد. ابدأ محادثة جديدة.')),
        ]));
        final me = db.auth.currentUser!.id;
        return RefreshIndicator(onRefresh: _refresh, child: ListView.builder(
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final message = rows[index];
            final sent = message['sender_id'] == me;
            return Card(child: ListTile(
              leading: CircleAvatar(child: Icon(sent ? Icons.call_made : Icons.call_received)),
              title: Text(message['body'] as String? ?? ''),
              subtitle: Text(sent ? 'إلى: ${message['recipient_id']}' : 'من: ${message['sender_id']}'),
              trailing: sent ? const Icon(Icons.send, size: 16) : message['read_at'] == null ? const Icon(Icons.mark_email_unread, size: 18) : const Icon(Icons.done_all, size: 18),
            ));
          },
        ));
      },
    )),
  ]);

  @override
  void dispose() {
    _username.dispose();
    _body.dispose();
    super.dispose();
  }
}
