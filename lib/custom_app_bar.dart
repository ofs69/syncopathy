import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/app_fonts.dart';
import 'package:syncopathy/connection_button.dart';
import 'package:syncopathy/helper/constants.dart';
import 'package:syncopathy/home_button.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/manual_controls.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/platform/library/library.dart' as media_library;
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/playlist_controls.dart';
import 'package:syncopathy/simple/file_status.dart';
import 'package:syncopathy/simple/simple_mode/simple_mode.dart';
import 'package:window_manager/window_manager.dart';

class CustomAppBar extends StatefulWidget implements PreferredSizeWidget {
  const CustomAppBar({super.key, required this.widgetTitle});

  final String widgetTitle;

  @override
  CustomAppBarState createState() => CustomAppBarState();

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

class CustomAppBarState extends State<CustomAppBar> {
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SignalBuilder(
      builder: (context) => _appBar(
        context,
        compact:
            syncopathySimpleMode && constraints.maxWidth < (kIsWeb ? 680 : 760),
        tiny: constraints.maxWidth < 360,
      ),
    ),
  );

  Widget _appBar(
    BuildContext context, {
    required bool compact,
    required bool tiny,
  }) {
    final player = context.read<VideoPlayer>();
    final batteryModel = context.read<BatteryModel>();
    final playerModel = context.read<PlayerModel>();

    final power = batteryModel.power.value;
    final currentPlaylist = player.currentPlaylist.value;
    final currentlyOpen = playerModel.currentlyOpen.value;

    return AppBar(
      titleSpacing: compact ? 8 : null,
      titleTextStyle: compact ? Theme.of(context).textTheme.titleMedium : null,
      backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      flexibleSpace: !kIsWeb
          // Only a mouse drags the window; to a screen reader it is an empty,
          // unnamed element.
          ? ExcludeSemantics(
              child: DragToMoveArea(
                child: Container(color: Colors.transparent),
              ),
            )
          : null,
      title: _buildTitle(
        syncopathySimpleMode
            ? player.currentMedia.value?.name
            : currentlyOpen?.media.name,
      ),
      actions: [
        const ManualChip(),
        HomeButton(),
        // The smallest phones have no room for this beside the chip.
        if (kIsWeb && !(tiny && playerModel.manual.active.value))
          IconButton(
            icon: const Icon(Icons.fullscreen),
            tooltip: "Browser fullscreen",
            onPressed: () async {
              SimpleMode.toggleFullscreen();
            },
          ),
        if (syncopathySimpleMode) ...[
          SizedBox(width: compact ? 4 : 8),
          SimpleFileMenu(compact: compact),
          SizedBox(width: compact ? 4 : 8),
        ] else ...[
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (Widget child, Animation<double> animation) {
              return FadeTransition(opacity: animation, child: child);
            },
            child: currentlyOpen == null
                ? const SizedBox.shrink()
                : media_library.mediaActions(
                    context,
                    currentlyOpen.media,
                    currentPlaylist.entries.length > 1,
                  ),
          ),
          if (currentlyOpen?.media != null) const SizedBox(width: 4),
          const PlaylistControls(),
          const SizedBox(width: 4),
        ],
        if (power != null) _buildPowerIndicator(context, power, compact),
        if (!syncopathySimpleMode) ...media_library.externalPlayerStatus(),
        if (!syncopathySimpleMode || power != null) const SizedBox(width: 4),
        ConnectionButton(compact: compact),
        if (!compact) const SizedBox(width: 4),

        _buildNotificationButton(),
        const SizedBox(width: 4),

        ..._buildWindowButtons(context),
      ],
    );
  }

  Widget _buildTitle(String? name) {
    final title = name ?? widget.widgetTitle;
    return IgnorePointer(
      ignoring: true,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (Widget child, Animation<double> animation) {
          return FadeTransition(opacity: animation, child: child);
        },
        child: Align(
          key: ValueKey<String>(title),
          alignment: Alignment.centerLeft,
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            softWrap: false,
          ),
        ),
      ),
    );
  }

  Widget _buildPowerIndicator(
    BuildContext context,
    PowerStatus power,
    bool compact,
  ) {
    final level = power.level;
    final error = Theme.of(context).colorScheme.error;
    return Tooltip(
      message: power.details,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (level != null && !compact) ...[
            Text(
              "${level.toString().padLeft(3, ' ')}%",
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontFamily: AppFonts.mono,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 4),
          ],
          Icon(
            power.warning
                ? Icons.warning_amber_rounded
                : level == null
                ? Icons.power
                : power.charging
                ? Icons.battery_charging_full
                : Icons.battery_full,
            color: power.warning
                ? error
                : power.charging
                ? successColor
                : level != null && level < lowBatteryThreshold
                ? error
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationButton() {
    return SignalBuilder(
      builder: (context) {
        final unreadCount = context.read<AlertManager>().unreadCount.value;
        return Badge(
          label: Text('$unreadCount'),
          isLabelVisible: unreadCount > 0,
          child: IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none),
            onPressed: () {
              Scaffold.of(context).openEndDrawer();
            },
          ),
        );
      },
    );
  }

  List<Widget> _buildWindowButtons(BuildContext context) {
    if (kIsWeb) return const [];
    final brightness = Theme.of(context).brightness;
    return [
      _captionButton(
        'Minimize',
        WindowCaptionButton.minimize(
          brightness: brightness,
          onPressed: () => windowManager.minimize(),
        ),
      ),
      _captionButton(
        'Maximize',
        WindowCaptionButton.maximize(
          brightness: brightness,
          onPressed: () async => await windowManager.isMaximized()
              ? windowManager.restore()
              : windowManager.maximize(),
        ),
      ),
      _captionButton(
        'Close',
        WindowCaptionButton.close(
          brightness: brightness,
          onPressed: () => windowManager.close(),
        ),
      ),
    ];
  }

  /// The caption buttons are bare gesture detectors: tappable, but nameless
  /// and not marked as buttons.
  Widget _captionButton(String label, Widget button) => MergeSemantics(
    child: Semantics(button: true, label: label, child: button),
  );
}
