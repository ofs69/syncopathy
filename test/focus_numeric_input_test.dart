import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/focus_numeric_input.dart';

void main() {
  testWidgets('signed offsets accept a minus and show the clamped value', (
    tester,
  ) async {
    final changes = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusNumericInput(
            value: 40,
            min: -500,
            max: 500,
            onChanged: changes.add,
          ),
        ),
      ),
    );
    final field = find.byType(TextField);
    Future<void> commit(String text) async {
      await tester.enterText(field, text);
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pump();
    }

    await commit('-');
    expect(find.text('40'), findsOneWidget);
    await commit('-125');
    expect(changes.last, -125);
    await commit('-999');
    expect(changes.last, -500);
    expect(find.text('-500'), findsOneWidget);
    await commit('999');
    expect(changes.last, 500);
    expect(find.text('500'), findsOneWidget);
  });

  testWidgets('nonnegative fields still allow digits only', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusNumericInput(value: 0, min: 0, onChanged: (_) {}),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '-42');
    expect(find.text('42'), findsOneWidget);
  });
}
