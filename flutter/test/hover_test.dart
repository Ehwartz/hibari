import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:hibari/table/state.dart';
import 'package:hibari/table/table_view.dart';
import 'package:hibari/table/table_widget.dart';
import 'package:material_ui/material_ui.dart';

const _hand = ['1m', '2m', '3m', '4m', '5m', '6m', '7m', '8m', '9m', '1p', '2p', '3p', 'C'];

void main() {
  testWidgets('a tile discarded under a still mouse is no longer pointed at', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadFaces);

    final st = TableState()
      ..apply({'type': 'start_game', 'names': ['a', 'b', 'c', 'd'], 'human': 0})
      ..apply({
        'type': 'start_kyoku', 'bakaze': 'E', 'kyoku': 1, 'honba': 0, 'kyotaku': 0, 'oya': 0,
        'scores': [25000, 25000, 25000, 25000], 'dora_marker': '1s',
        'tehais': [_hand, for (var i = 0; i < 3; i++) List.filled(13, '?')],
      })
      ..apply({'type': 'tsumo', 'actor': 0, 'pai': 'E'});
    final drawn = st.seats[0].drawn;
    int? hover;
    var step = 0;
    const decor = TableDecor(wideFelt: true, doraPanel: true, front: true);
    Future<void> show() async {
      await tester.pumpWidget(MaterialApp(
        home: TableView(state: st, step: step++, openHands: false, decor: decor, onHover: (id) => hover = id, onTileTap: (_) {}),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    TablePainter painter() => tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((p) => p.painter).whereType<TablePainter>().single;

    await show();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); // the faces arrive
    await show();
    final g = tableGeometry(const Size(1600, 1000), decor);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(g.origin + painter().sprites[drawn]!.to.p * g.px);
    await show();
    expect(hover, drawn);
    expect(painter().raise[drawn], 1);

    st.apply({'type': 'dahai', 'actor': 0, 'pai': 'E', 'tsumogiri': true});
    await show();
    expect(st.seats[0].river.single.id, drawn);
    expect(hover, isNull);
    expect(painter().hover, isNull);
    expect(painter().raise, isEmpty);
  });
}
