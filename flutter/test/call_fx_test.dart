import 'package:flutter_test/flutter_test.dart';
import 'package:hibari/pages/play_hud.dart';
import 'package:hibari/table/state.dart';
import 'package:hibari/table/table_view.dart' show Callout;
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a call effect plays once, whatever comes and goes around it', (tester) async {
    var done = 0;
    Widget page({required bool buttons}) => MaterialApp(
          home: LayoutBuilder(builder: (context, box) {
            final hud = FrontHud(box.biggest);
            return Stack(children: [
              if (buttons) hud.buttons(const Text('buttons')),
              hud.fx(TableState(), const Callout(2, '立直', 1), onDone: () => done++),
            ]);
          }),
        );
    double opacity() => tester.widget<Opacity>(find.descendant(of: find.byType(CallFx), matching: find.byType(Opacity)).first).opacity;

    await tester.pumpWidget(page(buttons: true));
    await tester.pump(const Duration(milliseconds: 800));
    expect(opacity(), 1);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(opacity(), closeTo(0, 0.001));
    expect(done, 1);
    // your discard: the buttons go, the effect stays over
    await tester.pumpWidget(page(buttons: false));
    await tester.pump(const Duration(milliseconds: 300));
    expect(opacity(), closeTo(0, 0.001));
    await tester.pumpWidget(page(buttons: true));
    await tester.pump(const Duration(seconds: 2));
    expect(opacity(), closeTo(0, 0.001));
    expect(done, 1);
  });
}
