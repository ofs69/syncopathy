import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/app_fonts.dart';
import 'package:syncopathy/connection_button.dart';
import 'package:syncopathy/helper/constants.dart';
import 'package:syncopathy/helper/extensions.dart';
import 'package:syncopathy/home_button.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/platform/library/library.dart' as media_library;
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/playlist_controls.dart';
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
      builder: (context) =>
          _appBar(context, compact: kIsWeb && constraints.maxWidth < 680),
    ),
  );

  Widget _appBar(BuildContext context, {required bool compact}) {
    final player = context.read<VideoPlayer>();
    final batteryModel = context.read<BatteryModel>();
    final playerModel = context.read<PlayerModel>();

    final hasBattery = batteryModel.hasBattery.value;
    final chargerConnected = batteryModel.chargerConnected.value;
    final currentPlaylist = player.currentPlaylist.value;
    final currentlyOpen = playerModel.currentlyOpen.value;

    return AppBar(
      backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      flexibleSpace: !kIsWeb
          ? DragToMoveArea(child: Container(color: Colors.transparent))
          : null,
      title: _buildTitle(
        syncopathySimpleMode
            ? player.currentMedia.value?.name
            : currentlyOpen?.media.name,
      ),
      actions: [
        HomeButton(),
        if (kIsWeb) SizedBox(width: 4),
        if (kIsWeb)
          IconButton(
            icon: const Icon(Icons.fullscreen),
            tooltip: "Fullscreen",
            onPressed: () async {
              SimpleMode.toggleFullscreen();
            },
          ),
        if (syncopathySimpleMode) SizedBox(width: 4),
        if (syncopathySimpleMode && compact)
          IconButton(
            tooltip: 'Open files',
            icon: const Icon(Icons.open_in_browser),
            onPressed: () => SimpleMode.pickAndLoadFiles(playerModel),
          )
        else if (syncopathySimpleMode)
          TextButton.icon(
            label: Text("Open files..."),
            onPressed: () =>
                SimpleMode.pickAndLoadFiles(context.read<PlayerModel>()),
            icon: Icon(Icons.open_in_browser),
            style: TextButton.styleFrom(
              side: BorderSide(
                color: Theme.of(context).colorScheme.outline.withAlphaF(0.5),
                width: 1.0,
              ),
            ),
          ),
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

        if (hasBattery && compact)
          Tooltip(
            message: '${batteryModel.batteryLevel.value}%',
            child: Icon(
              chargerConnected
                  ? Icons.battery_charging_full
                  : Icons.battery_full,
            ),
          )
        else if (hasBattery)
          _buildBatteryIndicator(context, batteryModel, chargerConnected),
        media_library.hereSphereStatus(),
        const SizedBox(width: 4.0),
        ConnectionButton(compact: compact),
        const SizedBox(width: 4.0),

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

  Widget _buildBatteryIndicator(
    BuildContext context,
    BatteryModel batteryModel,
    bool chargerConnected,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          child: Text(
            '${batteryModel.batteryLevel.value.toString().padLeft(3, ' ')}%',
            textAlign: TextAlign.end, // Aligns text against the icon
            style: const TextStyle(
              fontFamily: AppFonts.mono,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(width: 4), // Small gap between text and icon
        Icon(
          chargerConnected ? Icons.battery_charging_full : Icons.battery_full,
          color: chargerConnected
              ? successColor
              : (batteryModel.batteryLevel.value < lowBatteryThreshold
                    ? Theme.of(context).colorScheme.error
                    : null),
        ),
      ],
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
      WindowCaptionButton.minimize(
        brightness: brightness,
        onPressed: () => windowManager.minimize(),
      ),
      WindowCaptionButton.maximize(
        brightness: brightness,
        onPressed: () async => await windowManager.isMaximized()
            ? windowManager.restore()
            : windowManager.maximize(),
      ),
      WindowCaptionButton.close(
        brightness: brightness,
        onPressed: () => windowManager.close(),
      ),
    ];
  }
}
