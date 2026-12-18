import 'dart:convert';
import 'dart:async';
import 'package:chewie/chewie.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

// Override with --dart-define=API_BASE_URL=http://<host>:3000 for a physical device
// or a deployed API. Android emulators reach the host machine through 10.0.2.2.
const String _configuredApiBaseUrl = String.fromEnvironment('API_BASE_URL');
String get baseUrl => _configuredApiBaseUrl.isNotEmpty
    ? _configuredApiBaseUrl
    : kIsWeb
        ? 'https://cinestream-backend-1-u604.onrender.com'
        : defaultTargetPlatform == TargetPlatform.android
            ? 'http://10.0.2.2:3000'
            : 'http://localhost:3000';
const red = Color(0xFFE50914);
const String _androidDownloadUrl = String.fromEnvironment(
  'ANDROID_DOWNLOAD_URL',
  defaultValue:
      'https://github.com/praisecyber/cinestream-frontend/releases/latest/download/cinestream.apk',
);
const String _doomsdayTrailerUrl = 'https://www.youtube.com/watch?v=irVNGjRFZGk';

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
      throw Exception(
          'The API at $baseUrl timed out. Check that the backend is running.');
    } on http.ClientException catch (e) {
      throw Exception('Could not connect to the API at $baseUrl: ${e.message}');
    }
    final j = r.body.isEmpty ? null : jsonDecode(r.body);
    if (r.statusCode >= 400)
      throw Exception(j?['error'] ?? 'Error ${r.statusCode}');
    return j;
  }
}

Color hex(String s) {
  final value = s.startsWith('#') ? s.substring(1) : s;
  return value.length == 6
      ? Color(int.parse('FF$value', radix: 16))
      : const Color(0xFF333333);
}

BoxDecoration poster(Map m, {double r = 10}) {
  final image = m['image']?.toString().trim() ?? '';
  if (image.isNotEmpty) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(r),
      image: DecorationImage(
        image: NetworkImage(image),
        fit: BoxFit.cover,
      ),
    );
  }
  final colors = m['colors'] is List && (m['colors'] as List).length >= 2
      ? [hex(m['colors'][0].toString()), hex(m['colors'][1].toString())]
      : [const Color(0xFF333333), const Color(0xFF777777)];
  return BoxDecoration(
      borderRadius: BorderRadius.circular(r),
      gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors));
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
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (_) =>
                Api.token == null ? const LandingPage() : const Home()));
    });
  }

  @override
  Widget build(BuildContext c) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class LandingPage extends StatefulWidget {
  const LandingPage({super.key});

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  final _downloadKey = GlobalKey();
  final _trailerKey = GlobalKey();
  final _featuresKey = GlobalKey();
  late final YoutubePlayerController _trailer =
      YoutubePlayerController.fromVideoId(
    videoId: 'irVNGjRFZGk',
    autoPlay: false,
    params: const YoutubePlayerParams(showFullscreenButton: true),
  );

  @override
  void dispose() {
    _trailer.close();
    super.dispose();
  }

  Future<void> _download() async {
    final uri = Uri.parse(_androidDownloadUrl);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('The Android download could not be opened.'),
      ));
    }
  }

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 550),
        curve: Curves.easeInOut,
      );
    }
  }

  Widget _brand() => const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.play_circle_fill_rounded, color: red, size: 34),
        SizedBox(width: 8),
        Text('CINESTREAM',
            style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.4)),
      ]);

  Widget _downloadButton({bool compact = false}) => FilledButton.icon(
        onPressed: _download,
        icon: const Icon(Icons.download_rounded, size: 19),
        label: Text(compact ? 'Get the app' : 'Download for Android'),
        style: FilledButton.styleFrom(
          backgroundColor: red,
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(
              horizontal: compact ? 14 : 22, vertical: compact ? 13 : 17),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      );

  Widget _trailerCard() => Container(
        key: _trailerKey,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF111116),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          boxShadow: const [
            BoxShadow(color: Colors.black54, blurRadius: 35, offset: Offset(0, 18))
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 15, 17, 13),
            child: Row(children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: red.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: red.withValues(alpha: 0.4)),
                ),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.circle, color: red, size: 8),
                  SizedBox(width: 7),
                  Text('OFFICIAL TRAILER 01',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8)),
                ]),
              ),
              const Spacer(),
              const Text('MARVEL ENTERTAINMENT',
                  style: TextStyle(
                      color: Colors.white54,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1)),
            ]),
          ),
          YoutubePlayer(controller: _trailer, aspectRatio: 16 / 9),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 15, 18, 17),
            child: Row(children: [
              const Icon(Icons.movie_creation_outlined, color: red, size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('AVENGERS: DOOMSDAY',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                      SizedBox(height: 3),
                        Text('Play here or open the official YouTube video',
                          style: TextStyle(color: Colors.white60, fontSize: 12)),
                    ]),
              ),
              IconButton(
                tooltip: 'Open official trailer on YouTube',
                onPressed: () => launchUrl(Uri.parse(_doomsdayTrailerUrl),
                    mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new, color: Colors.white70),
              ),
            ]),
          ),
        ]),
      );

  Widget _feature(IconData icon, String title, String subtitle) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF121218),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: red, size: 25),
          const SizedBox(height: 14),
          Text(title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 7),
          Text(subtitle,
              style: const TextStyle(
                  color: Colors.white60, height: 1.45, fontSize: 13)),
        ]),
      );

  Widget _featureGrid(bool compact) => GridView.count(
        crossAxisCount: compact ? 1 : 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: compact ? 3.3 : 1.5,
        children: [
          _feature(Icons.explore_outlined, 'Find your next favorite',
              'Browse a handpicked library and discover a new story.'),
          _feature(Icons.bookmark_border_rounded, 'Keep your list close',
              'Save movies for later and make your own watchlist.'),
          _feature(Icons.play_circle_outline_rounded, 'Pick up where you left off',
              'Your viewing progress stays ready for next time.'),
        ],
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF08090C),
        body: LayoutBuilder(builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          final contentWidth = constraints.maxWidth.clamp(0, 1180).toDouble();
          return Stack(children: [
            Positioned.fill(
              child: Image.network(
                'https://images.unsplash.com/photo-1489599849927-2ee91cede3ba?auto=format&fit=crop&w=2400&q=85',
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xD908090C),
                      Color(0xF208090C),
                      Color(0xFF08090C),
                    ],
                    stops: [0, 0.34, 0.72],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SizedBox(
                  width: contentWidth,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                        horizontal: compact ? 20 : 36, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          _brand(),
                          const Spacer(),
                          if (!compact) ...[
                            TextButton(
                              onPressed: () => _scrollTo(_featuresKey),
                              child: const Text('FEATURES',
                                  style: TextStyle(
                                      color: Colors.white70,
                                      letterSpacing: 1)),
                            ),
                            TextButton(
                              onPressed: () => _scrollTo(_trailerKey),
                              child: const Text('TRAILER',
                                  style: TextStyle(
                                      color: Colors.white70,
                                      letterSpacing: 1)),
                            ),
                            const SizedBox(width: 12),
                          ],
                          _downloadButton(compact: compact),
                        ]),
                        SizedBox(height: compact ? 50 : 86),
                        if (compact) ...[
                          _heroCopy(compact),
                          const SizedBox(height: 30),
                          _trailerCard(),
                        ] else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(child: _heroCopy(compact)),
                              const SizedBox(width: 48),
                              Expanded(child: _trailerCard()),
                            ],
                          ),
                        SizedBox(height: compact ? 76 : 110),
                        Text(
                          'MADE FOR MOVIE NIGHTS',
                          key: _featuresKey,
                            style: TextStyle(
                                color: red,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2,
                                fontSize: 12)),
                        const SizedBox(height: 12),
                        Text('Everything you love about the movies.',
                            style: TextStyle(
                                fontSize: compact ? 27 : 36,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.8)),
                        const SizedBox(height: 25),
                        _featureGrid(compact),
                        const SizedBox(height: 56),
                        Container(
                          key: _downloadKey,
                          width: double.infinity,
                          padding: EdgeInsets.all(compact ? 24 : 38),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            gradient: const LinearGradient(
                              colors: [Color(0xFF311015), Color(0xFF171116)],
                            ),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.1)),
                          ),
                          child: Flex(
                            direction: compact ? Axis.vertical : Axis.horizontal,
                            crossAxisAlignment: compact
                                ? CrossAxisAlignment.start
                                : CrossAxisAlignment.center,
                            children: [
                              if (compact)
                                _downloadCopy(compact)
                              else
                                Expanded(child: _downloadCopy(compact)),
                              SizedBox(
                                  width: compact ? 0 : 24,
                                  height: compact ? 22 : 0),
                              Wrap(spacing: 10, runSpacing: 10, children: [
                                _downloadButton(),
                                OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) => const Login())),
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('Open CineStream'),
                                  style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      side: const BorderSide(color: Colors.white38),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 18, vertical: 17)),
                                ),
                              ]),
                            ],
                          ),
                        ),
                        const SizedBox(height: 36),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 24),
                            child: Text(
                              'CineStream is an independent app. The Avengers: Doomsday trailer is embedded from Marvel Entertainment via YouTube. CineStream is not affiliated with Marvel or Disney.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.42),
                                  fontSize: 11,
                                  height: 1.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ]);
        }),
      );

  Widget _downloadCopy(bool compact) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('YOUR NEXT MOVIE NIGHT STARTS HERE',
              style: TextStyle(
                  color: Colors.white60,
                  letterSpacing: 1.5,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Text('Take CineStream with you.',
              style: TextStyle(
                  fontSize: compact ? 25 : 31, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text('Get the Android app, or start watching in your browser.',
              style: TextStyle(color: Colors.white70, height: 1.5)),
        ],
      );

  Widget _heroCopy(bool compact) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: red.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: red.withValues(alpha: 0.35)),
            ),
            child: const Text('DISCOVER YOUR NEXT FAVORITE',
                style: TextStyle(
                    color: Color(0xFFFF8B91),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5)),
          ),
          const SizedBox(height: 21),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Your cinema.\n'),
              TextSpan(
                  text: 'Everywhere.',
                  style: TextStyle(color: red.withValues(alpha: 0.95))),
            ]),
            style: TextStyle(
                fontSize: compact ? 44 : 60,
                height: 1.02,
                fontWeight: FontWeight.w900,
                letterSpacing: -2),
          ),
          const SizedBox(height: 18),
          const Text(
            'Discover movies, build your watchlist, and pick up right where you left off. Great stories are always within reach.',
            style: TextStyle(color: Colors.white70, fontSize: 16, height: 1.6),
          ),
          const SizedBox(height: 25),
          Wrap(spacing: 11, runSpacing: 10, children: [
            _downloadButton(),
            OutlinedButton.icon(
              onPressed: () => _scrollTo(_trailerKey),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Watch trailer 01'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
              ),
            ),
          ]),
          const SizedBox(height: 13),
          const Text('Android app · Free to download',
              style: TextStyle(color: Colors.white54, fontSize: 12)),
        ],
      );
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(), pass = TextEditingController();
  static const backgrounds = [
    'https://images.unsplash.com/photo-1489599849927-2ee91cede3ba?auto=format&fit=crop&w=2400&q=85',
    'https://images.unsplash.com/photo-1517604931442-7e0c8ed2963c?auto=format&fit=crop&w=2400&q=85',
    'https://images.unsplash.com/photo-1440404653325-ab127d49abc1?auto=format&fit=crop&w=2400&q=85',
    'https://images.unsplash.com/photo-1485846234645-a62644f84728?auto=format&fit=crop&w=2400&q=85',
    'https://images.unsplash.com/photo-1478720568477-152d9b164e26?auto=format&fit=crop&w=2400&q=85',
  ];
  bool register = false, busy = false;
  String? err;
  Timer? _slideshowTimer;

  @override
  void initState() {
    super.initState();
    _slideshowTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (mounted)
        setState(() =>
            _backgroundIndex = (_backgroundIndex + 1) % backgrounds.length);
    });
  }

  int _backgroundIndex = 0;

  @override
  void dispose() {
    _slideshowTimer?.cancel();
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      err = null;
    });
    try {
      final r = await Api.call(
          'POST',
          register ? '/auth/register' : '/auth/login',
          {'email': email.text.trim(), 'password': pass.text});
      Api.token = r['token'];
      (await SharedPreferences.getInstance()).setString('token', Api.token!);
      if (mounted) {
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => const Home()));
      }
    } catch (e) {
      if (mounted) {
        setState(() => err = e.toString().replaceFirst('Exception: ', ''));
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _loginCard() => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(42, 42, 42, 34),
        decoration: BoxDecoration(
          color: const Color(0xF20B0B0F),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 40,
                offset: const Offset(0, 20)),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(register ? 'Create your account' : 'Sign in',
              style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5)),
          const SizedBox(height: 8),
          Text(
              register
                  ? 'Your next favorite story starts here.'
                  : 'Welcome back. Your stories are waiting.',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.65), fontSize: 14)),
          const SizedBox(height: 30),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDecoration('Email address', Icons.mail_outline),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: pass,
            obscureText: true,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDecoration('Password', Icons.lock_outline),
            onSubmitted: (_) => busy ? null : submit(),
          ),
          if (err != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: red.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8)),
              child: Text(err!,
                  style:
                      const TextStyle(color: Color(0xFFFF8A8A), fontSize: 13)),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: red,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
              onPressed: busy ? null : submit,
              child: busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Text(register ? 'Create account' : 'Sign in',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 22),
          Row(children: [
            Text(register ? 'Already a member?' : 'New to CineStream?',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.62))),
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                        register = !register;
                        err = null;
                      }),
              style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8)),
              child: Text(register ? 'Sign in' : 'Create an account',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 4),
          Text('Your membership opens a world of stories.',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45), fontSize: 12)),
        ]),
      );

  InputDecoration _inputDecoration(String label, IconData icon) =>
      InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
        prefixIcon: Icon(icon, color: Colors.white54, size: 20),
        filled: true,
        fillColor: const Color(0xFF25252B),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide:
                BorderSide(color: Colors.white.withValues(alpha: 0.12))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Colors.white70)),
      );

  @override
  Widget build(BuildContext c) => Scaffold(
        body: LayoutBuilder(builder: (context, constraints) {
          final compact = constraints.maxWidth < 720;
          return Stack(fit: StackFit.expand, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 1400),
              child: Image.network(
                backgrounds[_backgroundIndex],
                key: ValueKey(_backgroundIndex),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF24242D), Color(0xFF09090D)],
                    ),
                  ),
                  child: const Center(
                    child: Icon(Icons.local_movies_outlined,
                        size: 96, color: Colors.white10),
                  ),
                ),
              ),
            ),
            const DecoratedBox(
                decoration: BoxDecoration(
                    gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x99000000), Color(0x66000000), Color(0xCC000000)],
              stops: [0, 0.48, 1],
            ))),
            SafeArea(
                child: Column(children: [
              Padding(
                padding: EdgeInsets.symmetric(
                    horizontal:
                        compact ? 22 : 6.5 * (constraints.maxWidth / 100),
                    vertical: 22),
                child: Row(children: [
                  const Icon(Icons.play_circle_fill_rounded,
                      color: red, size: 38),
                  const SizedBox(width: 8),
                  const Text('CINESTREAM',
                      style: TextStyle(
                          color: red,
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2)),
                  const Spacer(),
                  if (!compact)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: Colors.white24)),
                      child: const Row(children: [
                        Icon(Icons.language, size: 16),
                        SizedBox(width: 6),
                        Text('Premium stories')
                      ]),
                    ),
                ]),
              ),
              Expanded(
                  child: Center(
                      child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                    horizontal: compact ? 18 : 32, vertical: 24),
                child: compact
                    ? Center(
                        child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 430),
                        child: _loginCard(),
                      ))
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Row(children: [
                          const Expanded(
                              child: Padding(
                            padding: EdgeInsets.only(right: 48),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                      'A universe of stories.\nOne place to watch.',
                                      style: TextStyle(
                                          fontSize: 54,
                                          height: 1.08,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -1.5)),
                                  SizedBox(height: 20),
                                  Text(
                                      'Find your next favorite film, pick up where you left off, and make every night a premiere.',
                                      style: TextStyle(
                                          fontSize: 18,
                                          height: 1.5,
                                          color: Colors.white70)),
                                  SizedBox(height: 24),
                                  Row(children: [
                                    Icon(Icons.movie_filter_outlined,
                                        color: red, size: 20),
                                    SizedBox(width: 9),
                                    Text('Discover. Stream. Repeat.',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600)),
                                  ]),
                                ]),
                          )),
                          SizedBox(width: 430, child: _loginCard()),
                        ]),
                      ),
              ))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(backgrounds.length, (index) {
                      final selected = index == _backgroundIndex;
                      return Semantics(
                        button: true,
                        selected: selected,
                        label: 'Show cinematic background ${index + 1}',
                        child: InkWell(
                          onTap: () => setState(() => _backgroundIndex = index),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 8),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              width: selected ? 24 : 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: selected
                                    ? red
                                    : Colors.white.withValues(alpha: 0.52),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 3),
                  Text('A new cinematic backdrop every five minutes',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.58),
                          letterSpacing: 0.2)),
                ]),
              ),
            ])),
          ]);
        }),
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
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final m = await Api.call('GET', '/movies');
      final me = await Api.call('GET', '/me');
      setState(() {
        movies = m;
        list = me['list'];
        progress = me['progress'];
        loading = false;
        err = null;
      });
    } catch (e) {
      setState(() {
        err = e.toString().replaceFirst('Exception: ', '');
        loading = false;
      });
      if (err == 'Please log in') logout();
    }
  }

  Future<void> logout() async {
    (await SharedPreferences.getInstance()).remove('token');
    Api.token = null;
    if (mounted)
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => const Login()));
  }

  Future<void> open(Map m) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => Detail(
                movie: m,
                inList: list.contains(m['id']),
                progress: progress[m['id'].toString()])));
    load();
  }

  Widget rowOf(String title, List items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(title,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      SizedBox(
        height: 240,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final m = items[i];
            final p = progress[m['id'].toString()];
            final pc = (p != null && p['d'] > 0)
                ? (p['t'] / p['d']).clamp(0.0, 1.0)
                : 0.0;
            return GestureDetector(
              onTap: () => open(m),
              child: SizedBox(
                width: 140,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                          height: 200,
                          decoration: poster(m),
                          alignment: Alignment.bottomLeft,
                          padding: const EdgeInsets.all(10),
                          child: Stack(children: [
                            Align(
                                alignment: Alignment.bottomLeft,
                                child: Text(m['title'],
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)))
                          ])),
                      if (pc > 0)
                        LinearProgressIndicator(
                            value: pc, color: red, minHeight: 3),
                      Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('${m['year']} · ${m['mins']} min',
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 12))),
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
    final genres = [
      'All',
      ...{...movies.expand((m) => m['genre'] as List)}
    ];
    final shown = movies
        .where((m) =>
            m['title'].toString().toLowerCase().contains(q) &&
            (genre == 'All' || (m['genre'] as List).contains(genre)))
        .toList();
    final searching = q.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('CINESTREAM',
            style: TextStyle(color: red, fontWeight: FontWeight.w800)),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: logout)
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(err!),
                  TextButton(onPressed: load, child: const Text('Retry'))
                ]))
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(children: [
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TextField(
                          onChanged: (v) =>
                              setState(() => q = v.trim().toLowerCase()),
                          decoration: InputDecoration(
                              hintText: 'Search movies…',
                              prefixIcon: const Icon(Icons.search),
                              filled: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(30),
                                  borderSide: BorderSide.none)),
                        )),
                    SizedBox(
                        height: 52,
                        child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            children: [
                              for (final g in genres)
                                Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: ChoiceChip(
                                        label: Text(g),
                                        selected: g == genre,
                                        onSelected: (_) =>
                                            setState(() => genre = g))),
                            ])),
                    if (!searching)
                      rowOf(
                          'Continue watching',
                          movies
                              .where((m) =>
                                  (progress[m['id'].toString()]?['t'] ?? 0) > 5)
                              .toList()),
                    if (!searching)
                      rowOf('My List',
                          movies.where((m) => list.contains(m['id'])).toList()),
                    rowOf(searching ? 'Results' : 'All titles', shown),
                    if (!searching && genre == 'All')
                      rowOf('Trending',
                          movies.where((m) => m['hot'] == true).toList()),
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
  const Detail(
      {super.key, required this.movie, required this.inList, this.progress});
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
        Text(m['title'],
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        Text(
            '${m['year']} · ${m['mins']} min · ${(m['genre'] as List).join(', ')}',
            style: const TextStyle(color: Colors.grey)),
        const SizedBox(height: 12),
        Text(m['desc'] ?? ''),
        if ((m['rights'] ?? '').toString().isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.withOpacity(.35)),
            ),
            child: Text(m['rights'],
                style: const TextStyle(fontSize: 12, color: Colors.amber)),
          ),
        ],
        const SizedBox(height: 20),
        Row(children: [
          Expanded(
              child: FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Play'),
                  onPressed: () => Navigator.push(
                      c,
                      MaterialPageRoute(
                          builder: (_) => Player(
                              movie: m,
                              startAt:
                                  (widget.progress?['t'] ?? 0).toDouble()))))),
          const SizedBox(width: 12),
          OutlinedButton.icon(
              icon: Icon(inList ? Icons.check : Icons.add),
              label: const Text('My List'),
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
      if (widget.startAt > 5)
        v.seekTo(Duration(seconds: widget.startAt.toInt()));
      v.addListener(save);
      setState(() => ch = ChewieController(
          videoPlayerController: v,
          autoPlay: true,
          aspectRatio: v.value.aspectRatio));
    }).catchError((_) => setState(() => err = 'Couldn’t load this video.'));
  }

  void save() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - lastSave < 5000 || !v.value.isInitialized) return;
    lastSave = now;
    Api.call('PUT', '/progress/${widget.movie['id']}', {
      't': v.value.position.inSeconds,
      'd': v.value.duration.inSeconds
    }).catchError((_) {});
  }

  @override
  void dispose() {
    save();
    v.removeListener(save);
    ch?.dispose();
    v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
            title: Text(widget.movie['title']), backgroundColor: Colors.black),
        body: Center(
            child: err != null
                ? Text(err!)
                : ch == null
                    ? const CircularProgressIndicator()
                    : Chewie(controller: ch!)),
      );
}
