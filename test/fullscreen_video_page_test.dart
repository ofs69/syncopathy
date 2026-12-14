import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/fullscreen_video_page.dart';

void main() {
  testWidgets('Escape and Back share one exit even if the native call fails', (
    tester,
  ) async {
    final exit = Completer<void>();
    var attempts = 0;
    await tester.pumpWidget(const MaterialApp(home: Text('home')));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => FullscreenExitScope(
            exitWindow: () {
              attempts++;
              return exit.future;
            },
            child: const Text('fullscreen'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(attempts, 1);
    await navigator.maybePop();
    expect(attempts, 1);
    expect(find.text('fullscreen'), findsOneWidget);
    exit.completeError(PlatformException(code: 'window_error'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(navigator.canPop(), isFalse);
    expect(tester.takeException(), isNull);
  });
}
