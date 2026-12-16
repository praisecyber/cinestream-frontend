import 'dart:convert';
import 'dart:async';
import 'package:chewie/chewie.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

// Override with --dart-define=API_BASE_URL=http://<host>:3000 for a physical device
// or a deployed API. Android emulators reach the host machine through 10.0.2.2.
const String _configuredApiBaseUrl = String.fromEnvironment('API_BASE_URL');
String get baseUrl => _configuredApiBaseUrl.isNotEmpty
  ? _configuredApiBaseUrl
  : defaultTargetPlatform == TargetPlatform.android && !kIsWeb
    ? 'http://10.0.2.2:3000'
    : 'http://localhost:3000';
const red = Color(0xFFE50914);

class Api {
  static String? token;
  static Future<dynamic> call(String m, String p, [Object? body]) async {
    final rq = http.Request(m, Uri.parse('$baseUrl$p'))
      ..headers['Content-Type'] = 'application/json';
    if (token != null) rq.headers['Authorization'] = 'Bearer $token';
    if (body != null) rq.body = jsonEncode(body);
    late http.Response r;
    try {
      r = await http.Response.fromStream(await rq.send())
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw Exception('The API at $baseUrl timed out. Check that the backend is running.');
    } on http.ClientException catch (e) {
      throw Exception('Could not connect to the API at $baseUrl: ${e.message}');
    }
    final j = r.body.isEmpty ? null : jsonDecode(r.body);
    if (r.statusCode >= 400) throw Exception(j?['error'] ?? 'Error ${r.statusCode}');
    return j;
  }
}

Color hex(String s) {
  final value = s.startsWith('#') ? s.substring(1) : s;
  return value.length == 6 ? Color(int.parse('FF$value', radix: 16)) : const Color(0xFF333333);
}
BoxDecoration poster(Map m, {double r = 10}) {
  final colors = m['colors'] is List && (m['colors'] as List).length >= 2
      ? [hex(m['colors'][0].toString()), hex(m['colors'][1].toString())]
      : [const Color(0xFF333333), const Color(0xFF777777)];
  return BoxDecoration(
      borderRadius: BorderRadius.circular(r),
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors));
}

void main() => runApp(const CineApp());

class CineApp extends StatelessWidget {
  const CineApp({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
        title: 'CineStream',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true).copyWith(
            scaffoldBackgroundColor: const Color(0xFF0B0B10),
            colorScheme: const ColorScheme.dark(primary: red)),
        home: const Splash(),
      );
}

class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> {
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      Api.token = p.getString('token');
      Navigator.pushReplacement(context, MaterialPageRoute(
          builder: (_) => Api.token == null ? const Login() : const Home()));
    });
  }
  @override
  Widget build(BuildContext c) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(), pass = TextEditingController();
  bool register = false, busy = false;
  String? err;
  Future<void> submit() async {
    setState(() { busy = true; err = null; });
    try {
      final r = await Api.call('POST', register ? '/auth/register' : '/auth/login',
          {'email': email.text.trim(), 'password': pass.text});
      Api.token = r['token'];
      (await SharedPreferences.getInstance()).setString('token', Api.token!);
      if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const Home()));
    } catch (e) {
      setState(() => err = e.toString().replaceFirst('Exception: ', ''));
    }
    if (mounted) setState(() => busy = false);
  }
  @override
  Widget build(BuildContext c) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(children: [
                const Text('CINESTREAM', style: TextStyle(color: red, fontSize: 30, fontWeight: FontWeight.w800)),
                const SizedBox(height: 24),
                TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder())),
                if (err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err!, style: const TextStyle(color: Colors.redAccent))),
                const SizedBox(height: 16),
                SizedBox(width: double.infinity, child: FilledButton(onPressed: busy ? null : submit, child: Text(register ? 'Create account' : 'Log in'))),
                TextButton(onPressed: () => setState(() => register = !register), child: Text(register ? 'Have an account? Log in' : 'New here? Create account')),
              ]),
            ),
          ),
        ),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List movies = [], list = [];
  Map progress = {};
  String genre = 'All', q = '';
  bool loading = true;
  String? err;

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    try {
      final m = await Api.call('GET', '/movies');
      final me = await Api.call('GET', '/me');
      setState(() { movies = m; list = me['list']; progress = me['progress']; loading = false; err = null; });
    } catch (e) {
      setState(() { err = e.toString().replaceFirst('Exception: ', ''); loading = false; });
      if (err == 'Please log in') logout();
    }
  }

  Future<void> logout() async {
    (await SharedPreferences.getInstance()).remove('token');
    Api.token = null;
    if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const Login()));
  }

  Future<void> open(Map m) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => Detail(movie: m, inList: list.contains(m['id']), progress: progress[m['id'].toString()])));
    load();
  }

  Widget rowOf(String title, List items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      SizedBox(
        height: 240,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final m = items[i];
            final p = progress[m['id'].toString()];
            final pc = (p != null && p['d'] > 0) ? (p['t'] / p['d']).clamp(0.0, 1.0) : 0.0;
            return GestureDetector(
              onTap: () => open(m),
              child: SizedBox(
                width: 140,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(height: 200, decoration: poster(m), alignment: Alignment.bottomLeft, padding: const EdgeInsets.all(10),
                      child: Stack(children: [Align(alignment: Alignment.bottomLeft, child: Text(m['title'], style: const TextStyle(fontWeight: FontWeight.bold)))])),
                  if (pc > 0) LinearProgressIndicator(value: pc, color: red, minHeight: 3),
                  Padding(padding: const EdgeInsets.only(top: 6), child: Text('${m['year']} · ${m['mins']} min', style: const TextStyle(color: Colors.grey, fontSize: 12))),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext c) {
    final genres = ['All', ...{...movies.expand((m) => m['genre'] as List)}];
    final shown = movies.where((m) => m['title'].toString().toLowerCase().contains(q) && (genre == 'All' || (m['genre'] as List).contains(genre))).toList();
    final searching = q.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('CINESTREAM', style: TextStyle(color: red, fontWeight: FontWeight.w800)),
        backgroundColor: Colors.transparent,
        actions: [IconButton(icon: const Icon(Icons.logout), onPressed: logout)],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err != null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(err!), TextButton(onPressed: load, child: const Text('Retry'))]))
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(children: [
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: TextField(
                      onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
                      decoration: InputDecoration(hintText: 'Search movies…', prefixIcon: const Icon(Icons.search), filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none)),
                    )),
                    SizedBox(height: 52, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                      for (final g in genres) Padding(padding: const EdgeInsets.all(6), child: ChoiceChip(label: Text(g), selected: g == genre, onSelected: (_) => setState(() => genre = g))),
                    ])),
                    if (!searching) rowOf('Continue watching', movies.where((m) => (progress[m['id'].toString()]?['t'] ?? 0) > 5).toList()),
                    if (!searching) rowOf('My List', movies.where((m) => list.contains(m['id'])).toList()),
                    rowOf(searching ? 'Results' : 'All titles', shown),
                    if (!searching && genre == 'All') rowOf('Trending', movies.where((m) => m['hot'] == true).toList()),
                    const SizedBox(height: 32),
                  ]),
                ),
    );
  }
}

class Detail extends StatefulWidget {
  final Map movie;
  final bool inList;
  final Map? progress;
  const Detail({super.key, required this.movie, required this.inList, this.progress});
  @override
  State<Detail> createState() => _DetailState();
}

class _DetailState extends State<Detail> {
  late bool inList = widget.inList;
  @override
  Widget build(BuildContext c) {
    final m = widget.movie;
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(height: 180, decoration: poster(m, r: 16)),
        const SizedBox(height: 16),
        Text(m['title'], style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        Text('${m['year']} · ${m['mins']} min · ${(m['genre'] as List).join(', ')}', style: const TextStyle(color: Colors.grey)),
        const SizedBox(height: 12),
        Text(m['desc'] ?? ''),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(child: FilledButton.icon(icon: const Icon(Icons.play_arrow), label: const Text('Play'),
              onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => Player(movie: m, startAt: (widget.progress?['t'] ?? 0).toDouble()))))),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            icon: Icon(inList ? Icons.check : Icons.add), label: const Text('My List'),
            onPressed: () async {
              final r = await Api.call('POST', '/list/${m['id']}');
              setState(() => inList = (r['list'] as List).contains(m['id']));
            }),
        ]),
      ]),
    );
  }
}

class Player extends StatefulWidget {
  final Map movie;
  final double startAt;
  const Player({super.key, required this.movie, this.startAt = 0});
  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> {
  late VideoPlayerController v;
  ChewieController? ch;
  String? err;
  int lastSave = 0;

  @override
  void initState() {
    super.initState();
    // VideoPlayer plays .mp4 and HLS (.m3u8) natively on Android and iOS.
    v = VideoPlayerController.networkUrl(Uri.parse(widget.movie['src']));
    v.initialize().then((_) {
      if (widget.startAt > 5) v.seekTo(Duration(seconds: widget.startAt.toInt()));
      v.addListener(save);
      setState(() => ch = ChewieController(videoPlayerController: v, autoPlay: true, aspectRatio: v.value.aspectRatio));
    }).catchError((_) => setState(() => err = 'Couldn’t load this video.'));
  }

  void save() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - lastSave < 5000 || !v.value.isInitialized) return;
    lastSave = now;
    Api.call('PUT', '/progress/${widget.movie['id']}', {'t': v.value.position.inSeconds, 'd': v.value.duration.inSeconds}).catchError((_) {});
  }

  @override
  void dispose() { save(); v.removeListener(save); ch?.dispose(); v.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext c) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: Text(widget.movie['title']), backgroundColor: Colors.black),
        body: Center(child: err != null ? Text(err!) : ch == null ? const CircularProgressIndicator() : Chewie(controller: ch!)),
      );
}
