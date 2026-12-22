import 'package:flutter_test/flutter_test.dart';
import 'package:hibari/pages/play_hud.dart';
import 'package:hibari/ui/tile_widget.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('several ways to chi open right above their button, and a click takes one', (t) async {
    Map<String, dynamic>? done;
    final hud = FrontHud(const Size(1584, 813));
    t.view.physicalSize = hud.size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final actions = <Map<String, dynamic>>[
      {'type': 'pon', 'pai': '3s', 'consumed': ['3s', '3s']},
      {'type': 'chi', 'pai': '3s', 'consumed': ['4s', '5s']},
      {'type': 'chi', 'pai': '3s', 'consumed': ['1s', '2s']},
      {'type': 'none'},
    ];
    await t.pumpWidget(MaterialApp(
      home: Material(child: Stack(children: [hud.buttons(CallButtons(actions: actions, onAction: (a) => done = a, scale: hud.callScale, room: hud.callRoom))])),
    ));
    final chi = find.byWidgetPredicate((w) => w is CallButton && w.label == '吃');
    final option = find.byWidgetPredicate((w) => w is TileWidget && w.width == 30);
    expect(option, findsNothing);
    await t.tap(chi);
    await t.pump();
    expect(done, isNull);
    expect(option, findsNWidgets(4));
    final button = t.getRect(chi), first = t.getRect(option.first);
    expect(first.bottom, lessThan(button.top));
    expect((first.left - button.left).abs(), lessThan(20));
    await t.tap(option.last);
    expect(done, actions[2]);
  });
}
