// Table sounds (lib/sound.ts): the tile clack is synthesised here (the same recipe as
// the web version: two band-passed noise clicks and two short decaying sines) into a
// few WAV variants; the call / riichi / win voices are the VOICEVOX clips in
// frontend/src/assets/voice/<player>/<name>.wav. Played through a small pool of players
// so sounds can overlap.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

import 'app_state.dart';
import 'backend.dart';

class Sound {
  static final _pool = <AudioPlayer>[];
  static var _next = 0;
  static List<String>? _clacks, _softClacks;
  static final _rnd = math.Random();
  static bool _broken = false;

  static AudioPlayer? _player() {
    if (_broken) return null;
    try {
      if (_pool.length < 8) {
        final p = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
        _pool.add(p);
        return p;
      }
      return _pool[_next++ % _pool.length];
    } catch (_) {
      _broken = true; // no audio device: stay silent
      return null;
    }
  }

  static Future<void> _play(String path, double volume) async {
    if (volume <= 0) return;
    final p = _player();
    if (p == null) return;
    try {
      await p.stop();
      await p.setVolume(volume.clamp(0, 1));
      await p.play(DeviceFileSource(path));
    } catch (_) {}
  }

  /// A tile put on the table; `soft`: the quieter deal sound.
  static void clack(double volume, {bool soft = false}) {
    _clacks ??= _makeClacks();
    final list = soft ? _softClacks! : _clacks!;
    if (list.isEmpty) return;
    _play(list[_rnd.nextInt(list.length)], volume);
  }

  /// `player`: 'human' | 'ai1' | 'ai2' | 'ai3'; `name`: chi pon kan riichi ron tsumo.
  static void voice(String player, String name, double volume) {
    final path = _voicePath(player, name);
    if (path != null) _play(path, volume);
  }

  static String? _voicePath(String player, String name) {
    final root = App.backend.root ?? findRoot();
    if (root == null) return null;
    for (final dir in ['assets/voice', 'frontend/src/assets/voice']) {
      final f = File('$root/$dir/$player/$name.wav');
      if (f.existsSync()) return f.path;
    }
    return null;
  }

  /// The voice line for an event, if it has one.
  static String? voiceFor(Map<String, dynamic> ev) => switch (ev['type']) {
        'chi' => 'chi',
        'pon' => 'pon',
        'daiminkan' || 'ankan' || 'kakan' => 'kan',
        'reach' => 'riichi',
        'hora' => ev['actor'] == ev['target'] ? 'tsumo' : 'ron',
        _ => null,
      };

  // -- synthesis ------------------------------------------------------------------------------

  static List<String> _makeClacks() {
    final dir = Directory('${Directory.systemTemp.path}/hibari-sfx')..createSync(recursive: true);
    final out = <String>[];
    _softClacks = [];
    for (var v = 0; v < 6; v++) {
      for (final soft in [false, true]) {
        final f = File('${dir.path}/clack-$v${soft ? '-soft' : ''}.wav');
        if (!f.existsSync()) f.writeAsBytesSync(_wav(_clack(math.Random(v * 2 + (soft ? 1 : 0)), soft ? 0.35 : 1)));
        (soft ? _softClacks! : out).add(f.path);
      }
    }
    return out;
  }

  static const _rate = 44100;

  static Float64List _clack(math.Random rnd, double gain) {
    final n = (_rate * 0.09).round();
    final buf = Float64List(n);
    double jitter(double x, double r) => x * (1 + (rnd.nextDouble() * 2 - 1) * r);
    _click(buf, rnd, 0, jitter(3800, 0.08), 0.004, 1);
    _click(buf, rnd, 0.02, jitter(3000, 0.08), 0.004, 0.5);
    _ring(buf, 0, jitter(2650, 0.03), 0.04, 0.1);
    _ring(buf, 0, jitter(3950, 0.03), 0.03, 0.05);
    for (var i = 0; i < n; i++) {
      buf[i] *= gain;
    }
    return buf;
  }

  /// A band-passed noise burst with an exponential decay, at `t` seconds.
  static void _click(Float64List out, math.Random rnd, double t, double freq, double decay, double gain) {
    final start = (t * _rate).round();
    final len = (_rate * 0.04).round();
    // a biquad band-pass, Q = 2 (as the Web Audio BiquadFilter)
    final w0 = 2 * math.pi * freq / _rate;
    final alpha = math.sin(w0) / (2 * 2);
    final a0 = 1 + alpha;
    final b0 = alpha / a0, b2 = -alpha / a0, a1 = -2 * math.cos(w0) / a0, a2 = (1 - alpha) / a0;
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
    for (var i = 0; i < len && start + i < out.length; i++) {
      final x = (rnd.nextDouble() * 2 - 1) * math.exp(-i / (_rate * decay));
      final y = b0 * x + b2 * x2 - a1 * y1 - a2 * y2;
      x2 = x1;
      x1 = x;
      y2 = y1;
      y1 = y;
      out[start + i] += y * gain;
    }
  }

  /// A decaying sine: the tile's short "ding".
  static void _ring(Float64List out, double t, double freq, double decay, double gain) {
    final start = (t * _rate).round();
    final len = ((decay + 0.02) * _rate).round();
    for (var i = 0; i < len && start + i < out.length; i++) {
      final s = i / _rate;
      final env = gain * math.pow(0.0001 / gain, (s / decay).clamp(0.0, 1.0));
      out[start + i] += math.sin(2 * math.pi * freq * s) * env;
    }
  }

  static Uint8List _wav(Float64List samples) {
    final data = ByteData(44 + samples.length * 2);
    void str(int at, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + samples.length * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // mono
    data.setUint32(24, _rate, Endian.little);
    data.setUint32(28, _rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, samples.length * 2, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      data.setInt16(44 + i * 2, (samples[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }
}
