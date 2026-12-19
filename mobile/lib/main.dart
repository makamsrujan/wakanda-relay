import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const api = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:8000');
const worlds = ['Wakanda', 'Stark', 'Sanctuary', 'Nexus', 'Asgard'];
void main() => runApp(const MaterialApp(home: Relay()));

class Relay extends StatefulWidget {
  const Relay({super.key});
  @override
  State<Relay> createState() => _RelayState();
}
class _RelayState extends State<Relay> {
  final text = TextEditingController();
  String source = 'Wakanda', destination = 'Sanctuary', inbox = 'Sanctuary', priority = 'critical', notice = '';
  bool busy = false;
  List<dynamic> messages = [];
  @override
  void initState() { super.initState(); refresh(); }
  @override
  void dispose() { text.dispose(); super.dispose(); }
  Future<dynamic> request(String method, String path, [Map<String, dynamic>? data]) async {
    final uri = Uri.parse('$api$path');
    final response = method == 'POST'
      ? await http.post(uri, headers: {'Content-Type': 'application/json'}, body: data == null ? null : jsonEncode(data)).timeout(const Duration(seconds: 8))
      : await http.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode >= 400) throw Exception('Server returned ${response.statusCode}: ${response.body}');
    return jsonDecode(response.body);
  }
  Future<void> refresh() async {
    try {
      final rows = await request('GET', '/messages?destination=${Uri.encodeQueryComponent(inbox)}');
      if (mounted) setState(() { messages = rows as List<dynamic>; notice = ''; });
    } catch (e) { if (mounted) setState(() => notice = 'Could not load inbox. Check API at $api. $e'); }
  }
  Future<void> send() async {
    if (source == destination || text.text.trim().isEmpty) { setState(() => notice = 'Choose different universes and enter a message.'); return; }
    setState(() { busy = true; notice = ''; });
    try {
      await request('POST', '/messages', {'source': source, 'destination': destination, 'priority': priority, 'body': text.text.trim()});
      text.clear();
      if (!mounted) return;
      setState(() => inbox = destination);
      await refresh();
      if (mounted && notice.isEmpty) setState(() => notice = 'Message arrived in the simulated inbox. Acknowledge it below.');
    } catch (e) { if (mounted) setState(() => notice = 'Send failed: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> acknowledge(String id) async {
    try { await request('POST', '/messages/$id/acknowledge'); await refresh(); }
    catch (e) { if (mounted) setState(() => notice = 'Acknowledgement failed: $e'); }
  }
  Widget choice(String label, String value, List<String> values, ValueChanged<String> change) => DropdownButtonFormField<String>(
    value: value, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
    items: values.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
    onChanged: busy ? null : (v) { if (v != null) change(v); },
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Wakanda Relay'), backgroundColor: Colors.deepPurple.shade100),
    body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: ListView(padding: const EdgeInsets.all(20), children: [
      const Text('EMERGENCY COMMUNICATION · SIMULATION', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 12), const Text('Send an emergency message', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
      const SizedBox(height: 16), choice('From', source, worlds, (v) => setState(() => source = v)), const SizedBox(height: 12),
      choice('To', destination, worlds, (v) => setState(() => destination = v)), const SizedBox(height: 12),
      choice('Priority', priority, ['normal', 'high', 'critical'], (v) => setState(() => priority = v)), const SizedBox(height: 12),
      TextField(controller: text, maxLength: 1000, maxLines: 3, decoration: const InputDecoration(labelText: 'Message', border: OutlineInputBorder())),
      FilledButton(onPressed: busy ? null : send, child: Text(busy ? 'Sending…' : 'Send message')),
      if (notice.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(notice)),
      const Divider(height: 36), const Text('Receiver inbox', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)), const SizedBox(height: 12),
      choice('Viewing inbox for', inbox, worlds, (v) { setState(() => inbox = v); refresh(); }),
      Align(alignment: Alignment.centerRight, child: TextButton(onPressed: refresh, child: const Text('Refresh'))),
      if (messages.isEmpty) const Text('No messages for this universe.'),
      for (final m in messages) Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${m['priority'].toString().toUpperCase()} · ${m['status'].toString().toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6), Text('From ${m['source']} to ${m['destination']}'), const SizedBox(height: 8), Text(m['body'].toString()),
        const SizedBox(height: 8), Text('ID: ${m['id']}', style: Theme.of(context).textTheme.bodySmall),
        if (m['status'] != 'delivered') TextButton(onPressed: () => acknowledge(m['id'].toString()), child: const Text('Acknowledge receipt')),
      ]))),
    ]))),
  );
}
