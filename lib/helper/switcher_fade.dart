import 'package:flutter/widgets.dart';

/// Keep keys on the content so [AnimatedSwitcher] detects state changes.
/// Leaving the fade unkeyed gives each transition its own identity, even if
/// two copies of the same state are fading out at once.
Widget switcherFade(Widget child, Animation<double> animation) {
  return FadeTransition(opacity: animation, child: child);
}
