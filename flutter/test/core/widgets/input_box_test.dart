import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/widgets/input_box.dart';

void main() {
  late FocusNode focusNode;

  setUp(() => focusNode = FocusNode());
  tearDown(() => focusNode.dispose());

  Future<void> pumpBox(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildVdaTheme(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: InputBox(
                key: const Key('box'),
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                focusNode: focusNode,
                child: TextField(
                  focusNode: focusNode,
                  decoration: inputBoxDecoration(hint: 'उदा. 45'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color borderColor(WidgetTester tester) {
    final container = tester.widget<AnimatedContainer>(
      find.descendant(of: find.byKey(const Key('box')), matching: find.byType(AnimatedContainer)),
    );
    return ((container.decoration! as BoxDecoration).border! as Border).top.color;
  }

  testWidgets('is exactly the PWA height it is given', (tester) async {
    await pumpBox(tester);
    expect(tester.getSize(find.byKey(const Key('box'))).height, 42);
    expect(find.text('उदा. 45'), findsOneWidget);
  });

  testWidgets('a tap on the empty edge of the box focuses the field and turns the border emerald', (tester) async {
    await pumpBox(tester);
    expect(borderColor(tester), VdaColors.slate800);

    final box = tester.getRect(find.byKey(const Key('box')));
    await tester.tapAt(box.topRight + const Offset(-4, 3)); // the padding corner, away from the text
    await tester.pumpAndSettle();

    expect(focusNode.hasFocus, isTrue);
    expect(borderColor(tester), VdaColors.emerald500);
  });
}
