import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const api = String.fromEnvironment('API_URL', defaultValue: '');
const worlds = ['Wakanda', 'Stark', 'Sanctuary', 'Nexus', 'Asgard'];
void main() => runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: const Color(0xff101222),
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.deepPurple,
            brightness: Brightness.dark,
          ),
        ),
        home: Relay(),
      ),
    );

class Relay extends StatefulWidget {
  const Relay({super.key});
  @override
  State<Relay> createState() => _RelayState();
}

class _RelayState extends State<Relay> {
  final text = TextEditingController();
  String source = 'Wakanda',
      destination = 'Sanctuary',
      inbox = 'Sanctuary',
      priority = 'critical',
      notice = '';
  bool busy = false;
  List<dynamic> messages = [];
  @override
  void initState() {
    super.initState();
    text.text = "Medical supplies needed at Sanctuary";
    refresh();
    timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!busy) refresh();
    });
  }

  @override
  void dispose() {
    timer.cancel();
    text.dispose();
    super.dispose();
  }

  Future<dynamic> request(
    String method,
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    final uri = Uri.parse('$api$path');
    final response = method == 'POST'
        ? await http
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: data == null ? null : jsonEncode(data),
            )
            .timeout(const Duration(seconds: 8))
        : await http.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode >= 400)
      throw Exception(
        'Server returned ${response.statusCode}: ${response.body}',
      );
    return jsonDecode(response.body);
  }

  late Timer timer;
  List links = [], history = [];
  String mode = '', error = '';
  int generation = 0;
  Future<void> refresh([String? change]) async {
    final id = ++generation;
    try {
      if (change != null) await request('POST', '/network/$change');
      final data = await request('GET', '/network');
      if (mounted && generation == id)
        setState(() {
          history = data['messages'];
          links = data['links'];
          mode = data['mode'];
          error = '';
          messages = history
              .where(
                (m) => m['destination'] == inbox && m['status'] != 'queued',
              )
              .toList();
        });
    } catch (e) {
      if (mounted) setState(() => error = 'Connection interrupted. Retrying…');
    }
  }

  Widget overview() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'RELAY NETWORK    /    SIMULATION',
            style: TextStyle(
              letterSpacing: 2,
              color: Colors.tealAccent,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${history.length} sent   ·   ${history.where((m) => m["status"] == "queued").length} queued   ·   ${history.where((m) => m["status"] == "delivered").length} confirmed',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            children: [
              for (final v in [
                'Normal',
                'Interference',
                'Link down',
                'Blackout'
              ])
                ChoiceChip(
                  label: Text(v),
                  selected: mode == v,
                  onSelected: (_) => refresh(v),
                ),
            ],
          ),
          if (error.isNotEmpty)
            Text(error, style: const TextStyle(color: Colors.orangeAccent)),
          if (links.isNotEmpty)
            SizedBox(
                height: 148,
                width: double.infinity,
                child: CustomPaint(painter: Mesh(links))),
          for (final l in links)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    l['online'] ? Icons.sensors : Icons.sensors_off,
                    size: 18,
                    color: !l['online'] || l['bad']
                        ? Colors.orangeAccent
                        : Colors.tealAccent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text('${worlds[l["a"]]} ↔ ${worlds[l["b"]]}')),
                  Text(
                    !l['online']
                        ? 'Offline'
                        : '${l["bad"] ? "ML alert · " : ""}${l["ms"]} ms · ${l["loss"]}% loss',
                  ),
                ],
              ),
            ),
          if (mode == 'Interference')
            const Text(
              'Isolation Forest flagged this link. Its routing cost increased by 100.',
              style: TextStyle(color: Colors.orangeAccent),
            ),
          if (history.isNotEmpty)
            Card(
              child: ListTile(
                title: Text('Latest transmission · ${history.first["status"]}'),
                subtitle: Text(path(history.first)),
              ),
            ),
        ],
      );
  String path(dynamic m) =>
      '${m["route"].isEmpty ? "Awaiting a route" : m["route"].join(" → ")}  ·  ${m["attempts"]} attempt(s)';
  Future<void> send() async {
    if (source == destination || text.text.trim().isEmpty) {
      setState(
        () => notice = 'Choose different universes and enter a message.',
      );
      return;
    }
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      await request('POST', '/messages', {
        'source': source,
        'destination': destination,
        'priority': priority,
        'body': text.text.trim(),
      });
      text.clear();
      if (!mounted) return;
      setState(() => inbox = destination);
      await refresh();
    } catch (e) {
      if (mounted) setState(() => notice = 'Send failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> acknowledge(String id) async {
    try {
      await request('POST', '/messages/$id/acknowledge');
      await refresh();
    } catch (e) {
      if (mounted) setState(() => notice = 'Acknowledgement failed: $e');
    }
  }

  Widget choice(
    String label,
    String value,
    List<String> values,
    ValueChanged<String> change,
  ) =>
      DropdownButtonFormField<String>(
        key: ValueKey(label + value),
        value: value,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: values
            .map((v) => DropdownMenuItem(value: v, child: Text(v)))
            .toList(),
        onChanged: busy
            ? null
            : (v) {
                if (v != null) change(v);
              },
      );
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: const Icon(Icons.hub_outlined, color: Colors.tealAccent),
          title: const Text('Wakanda Relay'),
          actions: const [
            Icon(Icons.lock_outline, size: 16),
            Text('  Operator    ')
          ],
          backgroundColor: const Color(0xff201d39),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        gradient: const LinearGradient(
                            colors: [Color(0xff28244b), Color(0xff132536)])),
                    child: overview()),
                const SizedBox(height: 12),
                const Text(
                  'Send an emergency message',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                choice(
                    'From', source, worlds, (v) => setState(() => source = v)),
                const SizedBox(height: 12),
                choice(
                  'To',
                  destination,
                  worlds,
                  (v) => setState(() => destination = v),
                ),
                const SizedBox(height: 12),
                choice(
                    'Priority',
                    priority,
                    [
                      'normal',
                      'high',
                      'critical',
                    ],
                    (v) => setState(() => priority = v)),
                const SizedBox(height: 12),
                TextField(
                  enabled: !busy,
                  controller: text,
                  maxLength: 1000,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Message',
                    border: OutlineInputBorder(),
                  ),
                ),
                FilledButton(
                  onPressed: busy ? null : send,
                  child: Text(busy ? 'Sending…' : 'Send message'),
                ),
                if (notice.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(notice),
                  ),
                const Divider(height: 36),
                const Text(
                  'Receiver inbox',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                choice('Viewing inbox for', inbox, worlds, (v) {
                  setState(() => inbox = v);
                  refresh();
                }),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => refresh(),
                    child: const Text('Refresh'),
                  ),
                ),
                if (messages.isEmpty)
                  const Text('No messages for this universe.'),
                for (final m in messages)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${m['priority'].toString().toUpperCase()} · ${m['status'].toString().toUpperCase()}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          Text('From ${m['source']} to ${m['destination']}'),
                          const SizedBox(height: 8),
                          Text(m['body'].toString()),
                          const SizedBox(height: 8),
                          Text(path(m)),
                          Text(
                            'ID: ${m['id']}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (m['status'] != 'delivered')
                            TextButton(
                              onPressed: () => acknowledge(m['id'].toString()),
                              child: const Text('Acknowledge receipt'),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

class Mesh extends CustomPainter {
  final List links;
  Mesh(this.links);
  @override
  bool shouldRepaint(Mesh old) => true;
  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final nodes = [
      Offset(30, 62),
      Offset(w * .42, 15),
      Offset(w - 38, 50),
      Offset(w * .37, 108),
      Offset(w * .76, 112)
    ];
    for (final l in links) {
      final color = !l['online']
          ? Colors.redAccent
          : l['bad']
              ? Colors.amber
              : Colors.tealAccent;
      c.drawLine(
          nodes[l['a']],
          nodes[l['b']],
          Paint()
            ..color = color.withOpacity(.65)
            ..strokeWidth = 2);
    }
    for (int i = 0; i < 5; i++) {
      final o = nodes[i];
      c.drawCircle(o, 11, Paint()..color = const Color(0xff514995));
      c.drawCircle(o, 5, Paint()..color = Colors.white);
      final t = TextPainter(
          text: TextSpan(
              text: worlds[i],
              style: const TextStyle(
                  fontSize: 12,
                  color: Colors.white,
                  backgroundColor: Color(0xff202340))),
          textDirection: TextDirection.ltr)
        ..layout();
      t.paint(c, o + Offset(-t.width / 2, 12));
    }
  }
}
