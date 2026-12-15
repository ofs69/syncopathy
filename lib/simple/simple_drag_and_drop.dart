import 'package:desktop_drop/desktop_drop.dart';
import 'package:syncopathy/simple/simple_mode/simple_file_loader.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/extensions.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/simple/simple_mode/simple_mode.dart';

class SimpleModeDragAndDrop extends SignalStatefulWidget {
  final Widget child;
  const SimpleModeDragAndDrop({super.key, required this.child});
  @override
  State<SimpleModeDragAndDrop> createState() => _SimpleModeDragAndDropState();
}

class _SimpleModeDragAndDropState extends State<SimpleModeDragAndDrop>
    with EffectDispose {
  final Signal<bool> _isDragging = signal(false);
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _feedback;

  @override
  void initState() {
    super.initState();
    if (!syncopathySimpleMode) return;
    final model = context.read<PlayerModel>();
    final player = context.read<VideoPlayer>();
    effectAdd([
      effect(() {
        final error = model.simpleError.value;
        final message = error ?? model.simpleNotice.value;
        if (message == null && _feedback == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              message !=
                  (model.simpleError.value ?? model.simpleNotice.value)) {
            return;
          }
          final messenger = ScaffoldMessenger.of(context);
          if (_feedback != null) {
            // A previous file message may still be queued behind a tip.
            messenger.clearSnackBars();
            _feedback = null;
          }
          // The empty player already explains errors and staged scripts.
          if (message == null ||
              (player.currentMedia.value == null &&
                  activePageIndex.value == 0)) {
            return;
          }
          final feedback = messenger.showSnackBar(
            SnackBar(
              content: Text(message),
              duration: Duration(seconds: error == null ? 2 : 4),
              action: error == null
                  ? null
                  : SnackBarAction(
                      label: 'View details',
                      onPressed: () => Scaffold.of(context).openEndDrawer(),
                    ),
            ),
          );
          _feedback = feedback;
          feedback.closed.then((_) {
            if (identical(_feedback, feedback)) _feedback = null;
          });
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      }),
    ]);
  }

  @override
  void dispose() {
    effectDispose();
    _isDragging.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!syncopathySimpleMode) return widget.child;

    final isDragging = _isDragging.value;

    return DropTarget(
      onDragEntered: (details) => _isDragging.value = true,
      onDragExited: (details) => _isDragging.value = false,
      onDragDone: (details) {
        _isDragging.value = false;
        _handleFiles(details.files);
      },
      child: Stack(children: [widget.child, if (isDragging) _buildOverlay()]),
    );
  }

  Widget _buildOverlay() {
    return Container(
      color: Colors.black.withAlphaF(0.2), // Dim the background
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.secondary,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Theme.of(context).colorScheme.primary,
              width: 3,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.play_arrow,
                size: 64,
                color: Theme.of(context).colorScheme.onSecondary,
              ),
              SizedBox(height: 16),
              Text(
                "Drop media or a .funscript here",
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSecondary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleFiles(List<DropItem> files) =>
      SimpleMode.loader.openFiles(context.read<PlayerModel>(), [
        for (final file in files)
          SimpleFile(
            file.name,
            file.path,
            file.mimeType,
            () => file.readAsString(),
          ),
      ]);
}
