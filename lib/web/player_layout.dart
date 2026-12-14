import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

class TogglePlayerFullscreen extends Notification {
  const TogglePlayerFullscreen();
}

/// A web player owns one HTML video element. Pushing a second player route
/// moves that element out of the first view and leaves it black on return.
/// Expand the existing player in place while retaining Back and Escape.
class WebPlayerLayout extends SignalStatefulWidget {
  const WebPlayerLayout({super.key, required this.builder});

  final Widget Function(BuildContext, bool fullscreen) builder;

  @override
  State<WebPlayerLayout> createState() => _WebPlayerLayoutState();
}

class _WebPlayerLayoutState extends State<WebPlayerLayout> {
  LocalHistoryEntry? _entry;

  void _toggle() {
    if (_entry != null) {
      _entry!.remove();
      return;
    }
    final entry = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: () {
        if (mounted) setState(() => _entry = null);
      },
    );
    ModalRoute.of(context)!.addLocalHistoryEntry(entry);
    setState(() => _entry = entry);
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<TogglePlayerFullscreen>(
      onNotification: (_) {
        _toggle();
        return true;
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (_entry != null &&
              event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _toggle();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: widget.builder(context, _entry != null),
      ),
    );
  }
}
