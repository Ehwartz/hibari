// HTTP client for the backend's /api (backend/server/app.py) and the data it returns.
// Settings stay a JSON map so fields this client doesn't know about survive a save.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class ApiError implements Exception {
  ApiError(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

/// The settings (GET/PUT /api/settings): a JSON map with typed accessors.
class Settings {
  Settings(Map<String, dynamic> json) : json = Map.of(json);
  final Map<String, dynamic> json;

  Settings copy() => Settings(jsonDecode(jsonEncode(json)) as Map<String, dynamic>);

  String get playerName => json['player_name'] as String? ?? 'You';
  set playerName(String v) => json['player_name'] = v;
  String get logDir => json['log_dir'] as String? ?? '';
  set logDir(String v) => json['log_dir'] = v;
  String get logDirResolved => json['log_dir_resolved'] as String? ?? '';
  String get defaultLength => json['default_length'] as String? ?? 'hanchan';
  set defaultLength(String v) => json['default_length'] = v;
  double get thinkMin => (json['think_min'] as num?)?.toDouble() ?? 1;
  set thinkMin(double v) => json['think_min'] = v;
  double get thinkMax => (json['think_max'] as num?)?.toDouble() ?? 3;
  set thinkMax(double v) => json['think_max'] = v;
  List<double> get botTemps => [for (final v in (json['bot_temps'] as List? ?? [0, 0, 0])) (v as num).toDouble()];
  set botTemps(List<double> v) => json['bot_temps'] = v;
  List<String> get botNames => [for (final v in (json['bot_names'] as List? ?? defaultBotNames)) '$v'];
  set botNames(List<String> v) => json['bot_names'] = v;
  double get autoTemp => (json['auto_temp'] as num?)?.toDouble() ?? 0;
  set autoTemp(double v) => json['auto_temp'] = v;
  double get soundTiles => (json['sound_tiles'] as num?)?.toDouble() ?? 0.7;
  set soundTiles(double v) => json['sound_tiles'] = v;
  double get soundVoice => (json['sound_voice'] as num?)?.toDouble() ?? 0.8;
  set soundVoice(double v) => json['sound_voice'] = v;
  List<String> get avatarPresets => [for (final v in (json['avatar_presets'] as List? ?? const [])) '$v'];
  String get aiName => json['ai_name'] as String? ?? '';
  set aiName(String v) => json['ai_name'] = v;
  String get ptMode => json['pt_mode'] as String? ?? 'score';
  set ptMode(String v) => json['pt_mode'] = v;
  int get ptDan => (json['pt_dan'] as num?)?.toInt() ?? 7;
  set ptDan(int v) => json['pt_dan'] = v;
  String get botDir => json['bot_dir'] as String? ?? '';
  set botDir(String v) => json['bot_dir'] = v;
  String? get botDirResolved => json['bot_dir_resolved'] as String?;
  String? get botDirLoaded => json['bot_dir_loaded'] as String?;
  String get skin => json['skin'] as String? ?? 'sakura';
  set skin(String v) => json['skin'] = v;
  String get felt => json['felt'] as String? ?? 'theme';
  set felt(String v) => json['felt'] = v;
  String get background => json['background'] as String? ?? 'theme';
  set background(String v) => json['background'] = v;
  Map<String, int> get assets => {for (final e in (json['assets'] as Map? ?? const {}).entries) '${e.key}': (e.value as num).toInt()};
  String get assetDir => json['asset_dir'] as String? ?? '';

  static const defaultBotNames = ['AI-A', 'AI-B', 'AI-C'];
}

class ReviewSummary {
  ReviewSummary(Map<String, dynamic> j)
      : decisions = (j['decisions'] as num).toInt(),
        matches = (j['matches'] as num).toInt(),
        rate = (j['rate'] as num?)?.toDouble(),
        bad = (j['bad'] as num).toInt();
  final int decisions, matches, bad;
  final double? rate;
}

class GameMeta {
  GameMeta(Map<String, dynamic> j)
      : id = j['id'],
        startedAt = j['started_at'],
        length = j['length'] ?? 'hanchan',
        names = [for (final n in j['names']) '$n'],
        scores = [for (final s in j['scores']) (s as num).toInt()],
        human = (j['human'] as num).toInt(),
        rank = (j['rank'] as num).toInt(),
        point = (j['point'] as num).toDouble(),
        kyoku = (j['kyoku'] as num).toInt(),
        finished = j['finished'] == true,
        review = j['review'] == null ? null : ReviewSummary(j['review']),
        autoplay = j['autoplay'] ?? 'none';
  final String id, startedAt, length, autoplay;
  final List<String> names;
  final List<int> scores;
  final int human, rank, kyoku;
  final double point;
  final bool finished;
  final ReviewSummary? review;
  int get myScore => scores[human];
}

/// One decision of the human, as judged by Mortal (labels: tiles, reach, chi_low/mid/high,
/// pon, kan_select, hora, ryukyoku, none).
class ReviewDecision {
  ReviewDecision(Map<String, dynamic> j)
      : index = (j['index'] as num).toInt(),
        probs = {for (final e in (j['probs'] as Map).entries) '${e.key}': (e.value as num).toDouble()},
        q = {for (final e in (j['q'] as Map).entries) '${e.key}': (e.value as num).toDouble()},
        best = j['best'],
        actual = j['actual'],
        actualProb = (j['actual_prob'] as num).toDouble(),
        match = j['match'] == true,
        discard = j['discard'] == true;
  final int index; // the event the decision replied to
  final Map<String, double> probs, q;
  final String best, actual;
  final double actualProb;
  final bool match, discard;

  /// How much worse your choice was than the AI's, in Q (its value estimate).
  double get gap => (q[best] ?? 0) - (q[actual] ?? q[best] ?? 0);

  /// Q-gap of an option vs the AI's choice ("0" for the choice itself).
  String gapOf(String label) {
    final g = (q[best] ?? 0) - (q[label] ?? q[best] ?? 0);
    return g < 0.005 ? '0' : '−${g.toStringAsFixed(2)}';
  }

  /// A bad move: the AI gave your choice less than 5 % (as the backend counts them).
  bool get bad => actualProb < 0.05;
}

class Review {
  Review(Map<String, dynamic> j)
      : human = (j['human'] as num).toInt(),
        summary = ReviewSummary(j['summary']),
        decisions = [for (final d in j['decisions']) ReviewDecision(d)];
  final int human;
  final ReviewSummary summary;
  final List<ReviewDecision> decisions;
}

class Api {
  Api(this.base);
  final Uri base;
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 5);

  /// Absolute URL of a backend path ("/api/assets/felt?v=1").
  Uri url(String path) => base.resolve(path.startsWith('/') ? path.substring(1) : path);

  Future<dynamic> _send(String method, String path, {Object? body, Uint8List? bytes, String? contentType}) async {
    final HttpClientRequest req;
    try {
      req = await _http.openUrl(method, url(path));
    } on SocketException catch (e) {
      throw ApiError('无法连接后端：${e.message}');
    }
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
    } else if (bytes != null) {
      req.headers.set(HttpHeaders.contentTypeHeader, contentType ?? 'application/octet-stream');
      req.add(bytes);
    }
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    if (res.statusCode >= 400) {
      var detail = 'HTTP ${res.statusCode}';
      try {
        final d = jsonDecode(text)['detail'];
        detail = d is String ? d : jsonEncode(d);
      } catch (_) {}
      throw ApiError(detail, res.statusCode);
    }
    return text.isEmpty ? null : jsonDecode(text);
  }

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body ?? const {});
  Future<dynamic> put(String path, Object body) => _send('PUT', path, body: body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  /// Raw bytes of a backend file (a preset avatar).
  Future<Uint8List> fetchBytes(String path) async {
    final req = await _http.getUrl(url(path));
    final res = await req.close();
    if (res.statusCode >= 400) throw ApiError('HTTP ${res.statusCode}');
    final b = BytesBuilder(copy: false);
    await for (final chunk in res) {
      b.add(chunk);
    }
    return b.takeBytes();
  }

  // -- typed calls --------------------------------------------------------------------

  Future<Settings> settings() async => Settings(await get('/api/settings'));
  Future<Settings> saveSettings(Settings s) async => Settings(await put('/api/settings', s.json));
  Future<Settings> uploadAsset(String name, Uint8List png) async =>
      Settings(await _send('PUT', '/api/assets/$name', bytes: png, contentType: 'image/png'));
  Future<Settings> deleteAsset(String name) async => Settings(await delete('/api/assets/$name'));

  Future<({String folder, List<GameMeta> games})> logs() async {
    final r = await get('/api/logs');
    return (folder: r['folder'] as String, games: [for (final g in r['games']) GameMeta(g)]);
  }

  Future<List<Map<String, dynamic>>> log(String id) async =>
      [for (final e in (await get('/api/logs/$id'))['events']) e as Map<String, dynamic>];

  /// 何切练习: the question bank, your results, and the games not reviewed yet.
  Future<Map<String, dynamic>> drills() async => await get('/api/drills') as Map<String, dynamic>;
  Future<Map<String, dynamic>> answerDrill(String id, String choice) async =>
      await post('/api/drills/answer', {'id': id, 'choice': choice}) as Map<String, dynamic>;
  Future<void> resetDrills() => delete('/api/drills/results');

  /// 听牌练习 (mode mixed | chinitsu) and 点数计算: a generated question with its answer.
  Future<Map<String, dynamic>> waitQuiz(String mode) async => await get('/api/quiz/wait?mode=$mode') as Map<String, dynamic>;
  Future<Map<String, dynamic>> scoreQuiz() async => await get('/api/quiz/score') as Map<String, dynamic>;

  /// Stats of the given games: the numbers, the games, and the AI agreement per situation.
  Future<Map<String, dynamic>> statsFor(List<String> ids) async => await post('/api/stats', {'game_ids': ids}) as Map<String, dynamic>;

  /// The aggregate stats of your games (null fields where there is nothing to count).
  Future<Map<String, num?>?> stats() async {
    final r = await post('/api/stats', {'game_ids': null});
    final s = r['stat'];
    return s == null ? null : {for (final e in (s as Map).entries) '${e.key}': e.value as num?};
  }

  Future<void> deleteLog(String id) => delete('/api/logs/$id');

  /// The saved review of a log, or null if it has none yet.
  Future<Review?> review(String id) async {
    try {
      return Review(await get('/api/logs/$id/review'));
    } on ApiError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  /// Run (or re-run) the review: takes a while; see reviewProgress.
  Future<Review> runReview(String id) async => Review(await post('/api/logs/$id/review'));

  Future<({bool running, int done, int total})> reviewProgress(String id) async {
    final r = await get('/api/logs/$id/review/progress');
    return (running: r['running'] == true, done: (r['done'] as num).toInt(), total: (r['total'] as num).toInt());
  }

  Future<String> createGame({String? length}) async =>
      (await post('/api/games', {'length': length, 'hints': true}))['game_id'] as String;

  Future<Map<String, dynamic>> updateStatus() async => await get('/api/update') as Map<String, dynamic>;
  Future<Map<String, dynamic>> updateCheck() async => await post('/api/update/check') as Map<String, dynamic>;
  Future<Map<String, dynamic>> updateDownload() async => await post('/api/update/download') as Map<String, dynamic>;
  Future<Map<String, dynamic>> updateRestart() async => await post('/api/update/restart') as Map<String, dynamic>;
}
