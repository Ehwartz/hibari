// The Python backend, started by the app: a uvicorn child process on a free local
// port, stopped when the app exits. With HIBARI_PARENT_PID it also exits by itself if
// the app dies without stopping it (backend/server/parent.py).
//
// `--backend <url>` attaches to a backend that is already running instead (development:
// `uv run uvicorn backend.server.app:app --port 8000`).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// The app folder: the one holding backend/ (the repository, or the unpacked release).
String? findRoot() {
  final starts = [File(Platform.resolvedExecutable).parent, Directory.current];
  for (final start in starts) {
    Directory? d = start.absolute;
    while (d != null) {
      if (File('${d.path}/backend/server/app.py').existsSync()) return d.path;
      final p = d.parent;
      d = p.path == d.path ? null : p;
    }
  }
  return null;
}

/// The user's data folder (settings, logs, avatars): $HIBARI_DATA or `<root>/data`.
String dataDir(String root) {
  final env = Platform.environment['HIBARI_DATA'];
  return env != null && env.isNotEmpty ? env : '$root/data';
}

/// The interpreter: the release's bundled runtime, else the project's uv venv.
String? findPython(String root) {
  final candidates = Platform.isWindows
      ? ['$root/runtime/python/pythonw.exe', '$root/runtime/python/python.exe', '$root/.venv/Scripts/pythonw.exe', '$root/.venv/Scripts/python.exe']
      : ['$root/runtime/python/bin/python3', '$root/.venv/bin/python3', '$root/.venv/bin/python'];
  for (final c in candidates) {
    if (File(c).existsSync()) return c;
  }
  return null;
}

class BackendError implements Exception {
  BackendError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Backend {
  Backend._(this.base, this.root, this._proc, this._log);

  final Uri base;
  final String? root;
  final Process? _proc;
  final IOSink? _log;

  bool get owned => _proc != null;

  static Future<Backend> attach(String url) async {
    final base = Uri.parse(url.endsWith('/') ? url : '$url/');
    await _waitReady(base, null, const Duration(seconds: 10));
    return Backend._(base, findRoot(), null, null);
  }

  static Future<Backend> start() async {
    final root = findRoot();
    if (root == null) throw BackendError('找不到 Hibari 程序文件夹（含 backend/ 的目录）。');
    final python = findPython(root);
    if (python == null) throw BackendError('找不到 Python 运行环境。\n源码运行请先在 $root 里执行 uv sync。');
    final data = Directory(dataDir(root))..createSync(recursive: true);
    final log = File('${data.path}/server.log').openWrite(mode: FileMode.append);
    log.writeln('--- ${DateTime.now().toIso8601String()} started by the app ---');

    // a free port: bind to 0, read it, let go
    final sock = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = sock.port;
    await sock.close();

    final proc = await Process.start(
      python,
      ['-m', 'uvicorn', 'backend.server.app:app', '--host', '127.0.0.1', '--port', '$port'],
      workingDirectory: root,
      environment: {'HIBARI_PARENT_PID': '$pid', 'PYTHONIOENCODING': 'utf-8', 'PYTHONUNBUFFERED': '1'},
    );
    proc.stdout.listen(log.add);
    proc.stderr.listen(log.add);
    final base = Uri.parse('http://127.0.0.1:$port/');
    try {
      await _waitReady(base, proc, const Duration(seconds: 120));
    } catch (e) {
      proc.kill();
      await log.flush();
      throw BackendError('后端没有启动成功：$e\n\n详细信息见 ${data.path}${Platform.pathSeparator}server.log');
    }
    return Backend._(base, root, proc, log);
  }

  static Future<void> _waitReady(Uri base, Process? proc, Duration timeout) async {
    var exited = false;
    int? code;
    proc?.exitCode.then((c) {
      exited = true;
      code = c;
    });
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 1);
    final deadline = DateTime.now().add(timeout);
    try {
      while (DateTime.now().isBefore(deadline)) {
        if (exited) throw BackendError('进程已退出（代码 $code）');
        try {
          final req = await client.getUrl(base.resolve('api/health'));
          final res = await req.close();
          final body = await res.transform(utf8.decoder).join();
          if (res.statusCode == 200 && body.contains('ok')) return;
        } on SocketException {
          // not listening yet
        } on HttpException {
          // not ready yet
        }
        await Future.delayed(const Duration(milliseconds: 300));
      }
      throw BackendError('等待超时');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> stop() async {
    final p = _proc;
    if (p == null) return;
    p.kill();
    try {
      await p.exitCode.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      p.kill(ProcessSignal.sigkill);
    }
    await _log?.flush();
    await _log?.close();
  }
}
