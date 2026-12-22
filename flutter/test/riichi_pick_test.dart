import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:hibari/app/api.dart';
import 'package:hibari/app/app_state.dart';
import 'package:hibari/pages/play_hud.dart';
import 'package:hibari/pages/play_page.dart';
import 'package:hibari/table/table_view.dart';
import 'package:hibari/table/table_widget.dart';
import 'package:material_ui/material_ui.dart';

const _hand = ['1m', '2m', '3m', '4m', '5m', '6m', '7m', '8m', '9m', '1p', '1p', '2p', '3p']; // waits on 1p 4p

/// 立直 asks for the tile first and can be taken back; the declaration and the discard go out together.
void main() {
  testWidgets('riichi can be cancelled until a tile is picked', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    HttpOverrides.global = null; // a real local server
    final sent = <Map<String, dynamic>>[];
    late HttpServer server;
    Map<String, dynamic> dahai(String t, bool drawn) => {'type': 'dahai', 'actor': 0, 'pai': t, 'tsumogiri': drawn};
    await tester.runAsync(() async {
      await loadFaces();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        if (!WebSocketTransformer.isUpgradeRequest(r)) {
          r.response.statusCode = 404;
          await r.response.close();
          return;
        }
        final ws = await WebSocketTransformer.upgrade(r);
        void event(Map<String, dynamic> ev, [Map<String, dynamic> more = const {}]) => ws.add(jsonEncode({'type': 'event', 'event': ev, ...more}));
        event({'type': 'start_game', 'names': ['a', 'b', 'c', 'd'], 'human': 0, 'id': 0}, {'replay': true});
        event({
          'type': 'start_kyoku', 'bakaze': 'E', 'kyoku': 1, 'honba': 0, 'kyotaku': 0, 'oya': 0,
          'scores': [25000, 25000, 25000, 25000], 'dora_marker': '1s',
          'tehais': [_hand, for (var i = 0; i < 3; i++) List.filled(13, '?')],
        }, {'replay': true});
        event({'type': 'tsumo', 'actor': 0, 'pai': 'E'}, {
          'replay': false,
          'riichi': ['E'],
          'actions': [{'type': 'reach', 'actor': 0}, for (final t in _hand.toSet()) dahai(t, false), dahai('E', true)],
        });
        ws.listen((m) {
          final a = (jsonDecode(m as String) as Map<String, dynamic>)['action'] as Map<String, dynamic>;
          sent.add(a);
          if (a['type'] == 'reach') event(a, {'actions': [dahai('E', true)]});
          if (a['type'] == 'dahai') event(a);
        });
      });
    });
    App.settings.value = Settings({'sound_tiles': 0, 'sound_voice': 0});
    App.api = Api(Uri.parse('http://127.0.0.1:${server.port}/'));
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    await tester.pumpWidget(const MaterialApp(home: Material(child: PlayPage(gameId: 'x'))));
    await settle();
    Finder button(String label) => find.byWidgetPredicate((w) => w is CallButton && w.label == label);
    TableView table() => tester.widget<TableView>(find.byType(TableView));
    Offset at(String tile) {
      final p = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((p) => p.painter).whereType<TablePainter>().single;
      final box = find.byType(TableView);
      final g = tableGeometry(tester.getSize(box), table().decor);
      final st = table().state, me = st.seats[0];
      final id = [me.drawn, ...me.hand].firstWhere((id) => st.tileName[id] == tile);
      return tester.getTopLeft(box) + g.origin + p.sprites[id]!.to.p * g.px;
    }

    // pick, cancel by button, pick, cancel by right click: nothing went out
    await tester.tap(button('立直'));
    await settle();
    expect(button('立直'), findsNothing);
    expect(table().decor.dim, hasLength(13)); // only E can go
    await tester.tapAt(at('5m')); // not a riichi tile
    await settle();
    await tester.tap(button('取消'));
    await settle();
    expect(button('立直'), findsOneWidget);
    expect(table().decor.dim, isEmpty);
    await tester.tap(button('立直'));
    await settle();
    await tester.tapAt(const Offset(800, 300), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await settle();
    expect(button('立直'), findsOneWidget);
    expect(sent, isEmpty);

    await tester.tap(button('立直'));
    await settle();
    await tester.tapAt(at('E'));
    await settle();
    expect(sent.map((a) => a['type']), ['reach', 'dahai']);
    expect(sent.last['pai'], 'E');
    expect(table().state.seats[0].river.single.riichi, isTrue);
    expect(find.byType(CallButton), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => server.close(force: true));
    await tester.pump(const Duration(seconds: 5));
  });
}
