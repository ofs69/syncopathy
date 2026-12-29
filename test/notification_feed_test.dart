import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/notification_feed.dart';

void main() {
  late AlertManager manager;

  Future<void> show(WidgetTester tester) async {
    manager = AlertManager();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: manager,
        child: const MaterialApp(
          home: AlertPopups(
            child: Scaffold(endDrawer: AlertPanel(), body: SizedBox.expand()),
          ),
        ),
      ),
    );
  }

  void offer(void Function() onPressed, {bool offered = true}) =>
      manager.addAlert(
        'The headset has a video open',
        LogLevel.warning,
        null,
        AlertAction(
          label: 'Take over',
          onPressed: onPressed,
          offered: signal(offered),
        ),
      );

  Future<void> openPanel(WidgetTester tester) async {
    tester.state<ScaffoldState>(find.byType(Scaffold)).openEndDrawer();
    await tester.pumpAndSettle();
  }

  testWidgets('an alert with something to do pops up, and acting settles it', (
    tester,
  ) async {
    await show(tester);
    manager.addAlert('Nothing to do about this', LogLevel.error);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    var taken = 0;
    offer(() => taken++);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take over'));
    await tester.pumpAndSettle();

    expect(taken, 1);
    expect(find.byType(SnackBar), findsNothing);
    expect(manager.alerts, hasLength(1));
  });

  testWidgets('the panel keeps the offer after the pop-up has gone', (
    tester,
  ) async {
    await show(tester);
    var taken = 0;
    offer(() => taken++);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    await openPanel(tester);
    await tester.tap(find.text('Take over'));
    await tester.pumpAndSettle();
    expect(taken, 1);
    expect(find.text('No alerts'), findsOneWidget);
  });

  testWidgets('the same offer again replaces the last one', (tester) async {
    await show(tester);
    final taken = <String>[];
    offer(() => taken.add('first'));
    offer(() => taken.add('second'));
    await tester.pumpAndSettle();

    await openPanel(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertPanel),
        matching: find.text('Take over'),
      ),
    );
    expect(taken, ['second']);
    expect(manager.alerts, isEmpty);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
  });

  testWidgets('an offer that no longer stands has no button', (tester) async {
    await show(tester);
    offer(() {}, offered: false);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    await openPanel(tester);
    expect(find.text('The headset has a video open'), findsOneWidget);
    expect(find.text('Take over'), findsNothing);
  });
}
