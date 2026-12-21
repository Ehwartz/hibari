// Reads a Hibari game log: mjai events as JSON lines, gzipped (.json.gz) or plain.
import 'dart:convert';
import 'dart:io';

List<Map<String, dynamic>> loadEvents(String path) {
  List<int> bytes = File(path).readAsBytesSync();
  if (bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) bytes = gzip.decode(bytes);
  final out = <Map<String, dynamic>>[];
  for (final line in const LineSplitter().convert(utf8.decode(bytes))) {
    if (line.trim().isEmpty) continue;
    final ev = jsonDecode(line);
    if (ev is Map<String, dynamic> && ev.containsKey('type')) out.add(ev);
  }
  return out;
}
