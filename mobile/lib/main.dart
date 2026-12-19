import 'transport.dart' if (dart.library.io) 'native.dart';

import 'package:flutter/foundation.dart';

import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';

const api = String.fromEnvironment(
  'API_URL',
  defaultValue: kIsWeb ? '' : 'https://wakanda-relay.onrender.com',
);
const worlds = ['Wakanda', 'Stark', 'Sanctuary', 'Nexus', 'Asgard'];
void main() => runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: const Color(0xff090b12),
          appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xff11111a),
              foregroundColor: Color(0xffffe5a3)),
          filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xffa9242d),
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(vertical: 18, horizontal: 22),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)))),
          chipTheme: ChipThemeData(
              backgroundColor: const Color(0xff27232b),
              selectedColor: const Color(0xff71352e),
              side: const BorderSide(color: Color(0xff886b43)),
              labelStyle: const TextStyle(
                  color: Color(0xffffe9bd), fontWeight: FontWeight.w700),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8))),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xffd5a34d),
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

class _RelayState extends State<Relay> with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  late final client = makeClient();
  final samples = <dynamic>[];
  int tab = 0;
  int section = 0;
  String last = '';
  Map<String, String> get headers => {'Content-Type': 'application/json'};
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
    pulse.dispose();
    client.close();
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
        ? await client
            .post(
              uri,
              headers: headers,
              body: data == null ? null : jsonEncode(data),
            )
            .timeout(const Duration(seconds: 8))
        : await client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 8));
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
          samples.add(links.first);
          if (samples.length > 30) samples.removeAt(0);
          if (history.isNotEmpty &&
              last !=
                  history.first['id'] + history.first['attempts'].toString()) {
            last = history.first['id'] + history.first['attempts'].toString();
            if (history.first['route'].isNotEmpty) pulse.forward(from: 0);
          }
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
  Widget graph(String label, String key, Color color) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: color)),
            Text(
              samples.isEmpty || !samples.last['online']
                  ? 'Offline'
                  : '${samples.last[key]}${key == "ms" ? " ms" : "%"}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            SizedBox(
              height: 44,
              width: double.infinity,
              child: CustomPaint(painter: Trend(samples, key, color)),
            ),
          ],
        ),
      );
  Widget panel(List<Widget> children) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xf21a1922),
          border: Border.all(color: const Color(0xff947444), width: 1.2),
          boxShadow: const [
            BoxShadow(
                color: Color(0x88000000), blurRadius: 22, offset: Offset(0, 8))
          ],
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
  Widget monitor() => panel([
        const Text(
          'WAKANDA COMMAND  /  MULTIVERSE DEFENSE NETWORK',
          style: TextStyle(
            color: Colors.tealAccent,
            letterSpacing: 2,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          children: [
            for (final v in ['Normal', 'Interference', 'Link down', 'Blackout'])
              ChoiceChip(
                label: Text(v),
                selected: mode == v,
                onSelected: (_) => refresh(v),
              ),
          ],
        ),
        SizedBox(
          height: 190,
          child: AnimatedBuilder(
            animation: pulse,
            builder: (_, child) => CustomPaint(
              painter: Mesh(
                links,
                history.isEmpty ? [] : history.first['route'],
                pulse.value,
              ),
            ),
          ),
        ),
        Text(
          '${links.where((l) => l["online"]).length}/6 online    •    ${history.where((m) => m["status"] == "queued").length} queued    •    ${history.where((m) => m["status"] == "delivered").length} confirmed',
        ),
        const Divider(height: 32),
        const Text('Wakanda ↔ Stark   /   Live telemetry'),
        const SizedBox(height: 10),
        Row(
          children: [
            graph('Latency', 'ms', Colors.tealAccent),
            const SizedBox(width: 20),
            graph('Packet loss', 'loss', Colors.amber),
          ],
        ),
        if (links.any((l) => l['bad']))
          const Text(
            'ML alert • Isolation Forest detected abnormal readings',
            style: TextStyle(color: Colors.amber),
          ),
        for (final l in links)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.sensors,
              color: !l['online']
                  ? Colors.redAccent
                  : l['bad']
                      ? Colors.amber
                      : Colors.tealAccent,
            ),
            title: Text('${worlds[l["a"]]} ↔ ${worlds[l["b"]]}'),
            trailing: Text(
              l['online'] ? '${l["ms"]} ms  ·  ${l["loss"]}%' : 'Offline',
            ),
          ),
      ]);
  Widget card(dynamic m) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${m["priority"].toUpperCase()}   /   ${m["status"].toUpperCase()}',
                style: TextStyle(
                  color: m['status'] == 'queued'
                      ? Colors.amber
                      : Colors.tealAccent,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                m['body'],
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Text(path(m)),
              const SizedBox(height: 6),
              Text(m['reason']),
              if (tab == 1 && m['valid'])
                Wrap(
                  children: [
                    if (m['status'] == 'received')
                      FilledButton(
                        onPressed: () => acknowledge(m['id']),
                        child: const Text('Acknowledge receipt'),
                      ),
                    TextButton.icon(
                      icon: const Icon(Icons.verified_user_outlined),
                      label: const Text('Test integrity'),
                      onPressed: () async {
                        try {
                          final r = await request('POST', '/verify/${m["id"]}');
                          if (mounted)
                            setState(
                              () => notice = r['blocked']
                                  ? 'Original verified. Altered copy rejected.'
                                  : 'Verification failed',
                            );
                        } catch (e) {
                          if (mounted)
                            setState(() => notice = 'Verification unavailable');
                        }
                      },
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
  Widget consolePane() => panel([
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Sender')),
            ButtonSegment(value: 1, label: Text('Receiver')),
          ],
          selected: {tab},
          onSelectionChanged: (v) => setState(() {
            tab = v.first;
            notice = '';
          }),
        ),
        const SizedBox(height: 16),
        if (tab == 0) ...[
          const Text(
            'AVENGERS EMERGENCY DISPATCH',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          choice('From', source, worlds, (v) => setState(() => source = v)),
          const SizedBox(height: 10),
          choice('To', destination, worlds,
              (v) => setState(() => destination = v)),
          const SizedBox(height: 10),
          choice(
              'Priority',
              priority,
              [
                'normal',
                'high',
                'critical',
              ],
              (v) => setState(() => priority = v)),
          const SizedBox(height: 10),
          TextField(
            controller: text,
            maxLines: 2,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'Message',
              border: OutlineInputBorder(),
            ),
          ),
          FilledButton.icon(
            onPressed: busy ? null : send,
            icon: const Icon(Icons.send),
            label: const Text('Send message'),
          ),
        ] else
          choice('Inbox', inbox, worlds, (v) {
            setState(() {
              inbox = v;
              messages = [];
            });
            refresh();
          }),
        if (notice.isNotEmpty)
          Text(notice, style: const TextStyle(color: Colors.amber)),
        const Divider(height: 30),
        Text(tab == 0 ? 'Transmission history' : 'Incoming messages'),
        if (tab == 1 && messages.isEmpty) const Text('No messages received'),
        for (final m in (tab == 0 ? history : messages)) card(m),
      ]);
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 930;
    return Scaffold(
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: section,
              onDestinationSelected: (i) {
                setState(() => section = i);
                if (i == 0 && history.isNotEmpty) pulse.forward(from: 0);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.hub_outlined),
                  label: 'Network',
                ),
                NavigationDestination(
                  icon: Icon(Icons.forum_outlined),
                  label: 'Messages',
                ),
              ],
            ),
      appBar: AppBar(
        leading: const Icon(Icons.shield_outlined, color: Color(0xffe5b65c)),
        title: const FittedBox(
          child: Text(
            'WAKANDA RELAY  •  DOOMSDAY PROTOCOL',
            style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2),
          ),
        ),
        actions: [
          Text(
            error.isEmpty
                ? '●  ${mode.toUpperCase()}     '
                : 'RECONNECTING    ',
            style: const TextStyle(color: Colors.tealAccent),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
              image: AssetImage('assets/doomsday.jpg'),
              fit: BoxFit.cover,
              alignment: Alignment.topCenter),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1250),
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Container(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 22),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('OPERATION: DOOMSDAY',
                              style: TextStyle(
                                  color: Color(0xffffd989),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 3)),
                          const SizedBox(height: 6),
                          Text('THE BROKEN SIGNAL',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: wide ? 34 : 25,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.3,
                                  shadows: const [
                                    Shadow(color: Colors.black, blurRadius: 12)
                                  ])),
                          const SizedBox(height: 4),
                          const Text(
                              'SHURI’S INTERDIMENSIONAL RELAY  •  AVENGERS EMERGENCY RESPONSE',
                              style: TextStyle(
                                  color: Color(0xffe6d2b1),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                  letterSpacing: 1.1)),
                        ])),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: monitor()),
                      const SizedBox(width: 18),
                      Expanded(child: consolePane()),
                    ],
                  )
                else if (section == 0)
                  monitor()
                else
                  consolePane(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Trend extends CustomPainter {
  final List data;
  final String metric;
  final Color color;
  Trend(this.data, this.metric, this.color);
  @override
  bool shouldRepaint(Trend old) => true;
  @override
  void paint(Canvas c, Size s) {
    Offset point(int i) => Offset(
          s.width * (29 - data.length + 1 + i) / 29,
          s.height * (1 - data[i][metric] / (metric == 'ms' ? 100 : 15)),
        );
    for (int i = 0; i < data.length; i++)
      if (data[i]['online']) {
        c.drawCircle(point(i), 2, Paint()..color = color);
        if (i > 0 && data[i - 1]['online'])
          c.drawLine(
            point(i - 1),
            point(i),
            Paint()
              ..color = color
              ..strokeWidth = 2,
          );
      }
  }
}

class Mesh extends CustomPainter {
  final List links;
  final List route;
  final double progress;
  Mesh(this.links, this.route, this.progress);
  @override
  bool shouldRepaint(Mesh old) => true;
  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final nodes = [
      Offset(30, 62),
      Offset(w * .42, 15),
      Offset(w - 38, 50),
      Offset(w * .37, 145),
      Offset(w * .76, 150),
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
          ..strokeWidth = 2,
      );
    }
    if (route.length > 1 && progress < 1) {
      final pos = progress * (route.length - 1);
      final j = pos.floor();
      final point = Offset.lerp(
        nodes[worlds.indexOf(route[j])],
        nodes[worlds.indexOf(route[j + 1])],
        pos - j,
      )!;
      c.drawCircle(point, 15, Paint()..color = Colors.white24);
      c.drawCircle(point, 6, Paint()..color = Colors.white);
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
            backgroundColor: Color(0xff202340),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(c, o + Offset(-t.width / 2, 12));
    }
  }
}
