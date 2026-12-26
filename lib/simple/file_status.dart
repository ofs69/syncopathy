import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/simple/simple_mode/simple_mode.dart';

/// Kept separate from the video surface so a state change never remounts it.
class SimpleEmptyPlayer extends StatelessWidget {
  const SimpleEmptyPlayer({super.key});

  @override
  Widget build(BuildContext context) => SignalBuilder(builder: _build);

  Widget _build(BuildContext context) {
    final model = context.read<PlayerModel>();
    final script = model.simpleModeFunscript.value;
    final error = model.simpleError.value;
    final loading = model.simpleLoading.value;
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 380,
          child: Card(
            margin: EdgeInsets.zero,
            color: scheme.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (loading)
                    const CircularProgressIndicator()
                  else
                    Icon(
                      error != null
                          ? Icons.error_outline
                          : script != null
                          ? Icons.show_chart
                          : Icons.video_file_outlined,
                      size: 40,
                      color: error != null ? scheme.error : scheme.primary,
                    ),
                  const SizedBox(height: 12),
                  Text(
                    loading
                        ? 'Loading files…'
                        : error != null
                        ? 'Couldn’t load files'
                        : script == null
                        ? 'Open your media'
                        : 'Waiting for media',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  if (!loading) ...[
                    const SizedBox(height: 8),
                    if (script != null) ...[
                      Text(
                        script.fileName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (error != null) ...[
                      Text(error, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: () => Scaffold.of(context).openEndDrawer(),
                        child: const Text('View details'),
                      ),
                    ] else
                      Text(
                        script == null
                            ? 'Drop a video, audio file or .funscript here. You can open media and a script together or separately.'
                            : 'Open a video or audio file to use this script.',
                        textAlign: TextAlign.center,
                      ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => SimpleMode.pickAndLoadFiles(model),
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Open files'),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: model.takeManualControl,
                      icon: const Icon(Icons.swipe_vertical),
                      label: const Text('Control manually'),
                    ),
                    if (script != null) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: model.unloadSimpleScript,
                        child: const Text('Unload script'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SimpleFileMenu extends StatelessWidget {
  const SimpleFileMenu({super.key, this.compact = false});

  final bool compact;
  static const _menuWidth = 248.0;

  void _toggleMenu(BuildContext context, MenuController controller) {
    if (controller.isOpen) {
      controller.close();
      return;
    }
    // Keep an inset when the trailing edge of the split button is
    // too close to the left of the screen for the menu to fit.
    final anchor = context.findRenderObject()! as RenderBox;
    final left = anchor.localToGlobal(Offset.zero).dx;
    final width = MediaQuery.sizeOf(context).width;
    final x = width < _menuWidth + 24
        ? -left + 12
        : (anchor.size.width - _menuWidth).clamp(
            12 - left,
            width - _menuWidth - left - 12,
          );
    controller.open(position: Offset(x, anchor.size.height + 12));
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<VideoPlayer>();
    final model = context.read<PlayerModel>();
    final scheme = Theme.of(context).colorScheme;
    void openFiles() => SimpleMode.pickAndLoadFiles(model);
    return SignalBuilder(
      builder: (context) {
        final media = player.currentMedia.value;
        final script = model.simpleModeFunscript.value;
        final border = scheme.outline.withValues(alpha: 0.5);
        return MenuAnchor(
          crossAxisUnconstrained: false,
          style: const MenuStyle(
            fixedSize: WidgetStatePropertyAll(Size.fromWidth(_menuWidth)),
            padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
          ),
          builder: (context, controller, _) => Material(
            color: Colors.transparent,
            shape: StadiumBorder(side: BorderSide(color: border)),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: 40,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (compact)
                    IconButton(
                      tooltip: 'Open files',
                      icon: const Icon(Icons.open_in_browser),
                      onPressed: openFiles,
                    )
                  else
                    TextButton.icon(
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Open files'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: openFiles,
                    ),
                  if (media != null) ...[
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      indent: 8,
                      endIndent: 8,
                      color: border,
                    ),
                    IconButton(
                      tooltip: 'File actions',
                      icon: const Icon(Icons.arrow_drop_down),
                      onPressed: () => _toggleMenu(context, controller),
                    ),
                  ],
                ],
              ),
            ),
          ),
          menuChildren: [
            if (script != null)
              _action(
                context,
                Icons.playlist_remove,
                'Unload script',
                script.fileName,
                model.unloadSimpleScript,
              ),
            if (media != null)
              _action(
                context,
                Icons.close,
                'Close media',
                media.name,
                () => SimpleMode.loader.closeMedia(model),
              ),
          ],
        );
      },
    );
  }

  Widget _action(
    BuildContext context,
    IconData icon,
    String action,
    String filename,
    VoidCallback onPressed,
  ) {
    final theme = Theme.of(context);
    return MenuItemButton(
      style: MenuItemButton.styleFrom(
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      leadingIcon: Icon(icon, size: 20),
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(action),
          const SizedBox(height: 2),
          Tooltip(
            message: filename,
            child: Text(
              filename,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
