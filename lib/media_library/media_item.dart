import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/helper/constants.dart';
import 'package:syncopathy/helper/extensions.dart';
import 'package:syncopathy/helper/platform_utils.dart';
import 'package:syncopathy/media_library/media_badge.dart';
import 'package:syncopathy/media_library/media_detail_page.dart';
import 'package:syncopathy/media_library/media_thumbnail.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';

class MediaItem extends SignalStatefulWidget {
  final MediaFile media;
  final bool isSelected;

  /// The badges to show, already resolved from settings, in render order.
  final List<BadgeSpec> badges;
  final bool showTitle;
  final Function() onLongPress;
  final Function() onTap;
  final Function() toggleFavorite;
  final Function() toggleDislike;
  final Function() onDelete;

  const MediaItem({
    super.key,
    required this.isSelected,
    required this.media,
    required this.badges,
    required this.showTitle,
    required this.onLongPress,
    required this.onTap,
    required this.toggleFavorite,
    required this.toggleDislike,
    required this.onDelete,
  });

  @override
  State<MediaItem> createState() => _MediaItemState();
}

class _MediaItemState extends State<MediaItem> {
  final Signal<bool> _isHovering = signal(false);
  final Signal<bool> _isTapped = signal(false);
  final MediaThumbnailController _thumbnailController =
      MediaThumbnailController();

  late final PlayerModel _playerModel = context.read<PlayerModel>();
  late final _headset = context.read<ExternalPlaybackSession?>();

  ExternalPlaybackSession? get _remoteTarget {
    final player = _headset;
    if (player == null ||
        !player.supports(PlaybackCapability.openMedia) ||
        widget.media.fileNotFound ||
        widget.media.type == MediaType.audio) {
      return null;
    }
    return player;
  }

  Future<void> _playIn(ExternalPlaybackSession player) async {
    try {
      await player.openSingleVideo(widget.media);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not send this video to ${player.sessionName}. '
            'Check the connection and control settings.',
          ),
        ),
      );
    }
  }

  // Whether this card's media is the one currently open. Watching this per-card
  // computed instead of `currentlyOpen` directly means opening/closing a video
  // only rebuilds the two affected cards, not every visible card.
  late final ReadonlySignal<bool> _isCurrentlyOpen = computed(
    () => _playerModel.currentlyOpen.value?.media.id == widget.media.id,
  );

  @override
  void dispose() {
    _thumbnailController.dispose();
    _isCurrentlyOpen.dispose();
    _isHovering.dispose();
    _isTapped.dispose();
    super.dispose();
  }

  // Thumbnail scale on hover.
  static const double _hoverScale = 1.10;
  // Action-button icon/padding as a fraction of card width.
  static const double _actionIconScale = 0.07;
  static const double _actionPaddingScale = 0.03;
  // Floor for the interactive hit area, so the action buttons stay clickable on
  // small cards. Kept below 48 so three stacked buttons don't overflow short
  // cards.
  static const double _actionMinTapTarget = 32.0;

  /// Border reflecting selection / currently-open / rating state, most
  /// specific first.
  BorderSide _borderSideFor(BuildContext context, bool isCurrentlyOpen) {
    final scheme = Theme.of(context).colorScheme;
    return switch ((widget.media.rating, widget.isSelected, isCurrentlyOpen)) {
      (_, true, _) => BorderSide(
        color: scheme.primary,
        width: 3.0,
        strokeAlign: 1,
      ),
      (_, _, true) => BorderSide(
        color: successColor,
        width: 3.0,
        strokeAlign: 1,
      ),
      (MediaRating.noRating, _, _) || (null, _, _) => BorderSide(
        color: scheme.onSecondary,
        width: 2.0,
        strokeAlign: 1,
      ),
      (MediaRating.like, _, _) => BorderSide(
        color: favoriteColor,
        width: 3.0,
        strokeAlign: 1,
      ),
      (MediaRating.dislike, _, _) => BorderSide(
        color: dislikeColor,
        width: 3.0,
        strokeAlign: 1,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isTapped = _isTapped.value;
    final isHovering = _isHovering.value;
    return MouseRegion(
      onEnter: (_) => _isHovering.value = true,
      onExit: (_) => _isHovering.value = false,
      child: LayoutBuilder(
        // The card is built from a LayoutBuilder callback, which runs during
        // layout rather than during this element's build, so a signal read in
        // _buildCard would escape implicit tracking. The SignalBuilder gives
        // those reads an element of their own — and keeps the rebuild per-card.
        builder: (context, constraints) => SignalBuilder(
          builder: (context) =>
              _buildCard(context, constraints, isHovering, isTapped),
        ),
      ),
    );
  }

  Card _buildCard(
    BuildContext context,
    BoxConstraints constraints,
    bool isHovering,
    bool isTapped,
  ) {
    final hasRating = widget.media.rating != MediaRating.noRating;
    final isFavorite = widget.media.isFavorite;
    final isDislike = widget.media.isDislike;
    final isCurrentlyOpen = _isCurrentlyOpen.value;
    final mainFunscript = widget.media.mainFunscript.target;

    final onSurface = Theme.of(context).colorScheme.onSurface;

    final borderSide = _borderSideFor(context, isCurrentlyOpen);

    return Card(
      clipBehavior: Clip.none,
      shape: RoundedRectangleBorder(
        side: borderSide,
        borderRadius: BorderRadiusGeometry.circular(4.0),
      ),
      child: Stack(
        fit: StackFit.expand,

        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _isTapped.value = true,
            onTapUp: (_) => _isTapped.value = false,
            onLongPress: () {
              _isTapped.value = false;
              widget.onLongPress();
            },
            onTap: widget.onTap,
            onSecondaryTapUp: _showContextMenu,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadiusGeometry.circular(4.0),
                  clipBehavior: Clip.hardEdge,
                  child: AnimatedScale(
                    scale: isTapped ? 1.0 : (isHovering ? _hoverScale : 1.00),
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                    child: MediaThumbnail(
                      media: widget.media,
                      controller: _thumbnailController,
                    ),
                  ),
                ),
                if (widget.isSelected)
                  Container(
                    color: Theme.of(context).primaryColor.withAlphaF(0.5),
                    child: Icon(
                      Icons.check_circle,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                if (widget.media.fileNotFound ||
                    (mainFunscript?.fileNotFound ?? false))
                  _buildStatusOverlay(
                    icon: Icons.file_open_outlined,
                    badgeColor: Colors.red,
                    label: "File not found",
                    tooltip:
                        "The media or its script file is missing from disk.",
                  )
                else if (mainFunscript == null)
                  _buildStatusOverlay(
                    icon: Icons.description_outlined,
                    badgeColor: Colors.orange,
                    label: "No script",
                    tooltip: "No funscript is linked to this media.",
                  )
                else if (mainFunscript.isScriptToken)
                  _buildStatusOverlay(
                    icon: Icons.generating_tokens,
                    badgeColor: Colors.blue,
                    label: "Script token",
                    tooltip:
                        "This funscript is an encrypted token and can't be played.",
                  ),
                MediaBadgeOverlay(
                  badges: widget.badges,
                  media: widget.media,
                  foreground: onSurface,
                ),
                _buildTitleGradient(isHovering, onSurface),
              ],
            ),
          ),
          _buildActionColumn(
            context,
            constraints,
            isHovering: isHovering,
            hasRating: hasRating,
            isFavorite: isFavorite,
            isDislike: isDislike,
            onSurface: onSurface,
          ),
        ],
      ),
    );
  }

  /// Bottom title bar over a transparent-to-black gradient; fades in on hover
  /// or when titles are pinned on.
  Widget _buildTitleGradient(bool isHovering, Color onSurface) {
    return AnimatedOpacity(
      opacity: widget.showTitle || isHovering ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 200),
      child: Align(
        alignment: AlignmentGeometry.bottomCenter,
        child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black],
            ),
          ),
          padding: const EdgeInsets.all(8.0),
          child: Tooltip(
            message: widget.media.name,
            child: Text(
              widget.media.name,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: onSurface),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }

  /// The headset action sits beside Details so it fits even on short cards.
  Widget _buildActionColumn(
    BuildContext context,
    BoxConstraints constraints, {
    required bool isHovering,
    required bool hasRating,
    required bool isFavorite,
    required bool isDislike,
    required Color onSurface,
  }) {
    return Positioned(
      top: 4,
      left: 4,
      child: AnimatedOpacity(
        opacity: isHovering || hasRating ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildActionButton(
                  constraints: constraints,
                  icon: Icons.more_vert,
                  tooltip: 'Details',
                  color: onSurface,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            MediaDetailPage(media: widget.media),
                      ),
                    );
                  },
                ),
                if (isHovering)
                  if (_remoteTarget case final player?)
                    _buildActionButton(
                      constraints: constraints,
                      icon: Icons.cast,
                      tooltip: 'Play in ${player.sessionName}',
                      color: onSurface,
                      onTap: () => _playIn(player),
                    ),
              ],
            ),
            if (!hasRating) const SizedBox(height: 4),
            if (isFavorite || !hasRating)
              _buildActionButton(
                constraints: constraints,
                icon: isFavorite ? Icons.star : Icons.star_border,
                tooltip: isFavorite ? 'Remove from favorites' : 'Favorite',
                color: isFavorite ? favoriteColor : onSurface,
                onTap: widget.toggleFavorite,
              ),
            if (!hasRating) const SizedBox(height: 4),
            if (isDislike || !hasRating)
              _buildActionButton(
                constraints: constraints,
                icon: isDislike ? Icons.thumb_down : Icons.thumb_down_outlined,
                tooltip: isDislike ? 'Remove dislike' : 'Dislike',
                color: isDislike ? dislikeColor : onSurface,
                onTap: widget.toggleDislike,
              ),
          ],
        ),
      ),
    );
  }

  /// Full-thumbnail dimmed overlay with a centered icon and a colored badge,
  /// used for the "file not found" / "no script" / "script token" states.
  Widget _buildStatusOverlay({
    required IconData icon,
    required Color badgeColor,
    required String label,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: Container(
        color: Colors.black45,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 32),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withAlphaF(0.8),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
    required BoxConstraints constraints,
  }) {
    // Calculate sizes based on the width of the card
    final double iconSize = constraints.maxWidth * _actionIconScale;
    final double paddingSize = constraints.maxWidth * _actionPaddingScale;

    return IconButton(
      onPressed: onTap,
      icon: Icon(icon),
      tooltip: tooltip,
      iconSize: iconSize.clamp(14.0, 24.0),
      color: color,
      constraints: const BoxConstraints(
        minWidth: _actionMinTapTarget,
        minHeight: _actionMinTapTarget,
      ),
      padding: EdgeInsets.all(paddingSize.clamp(4.0, 8.0)),
      style: IconButton.styleFrom(
        backgroundColor: Colors.black45,
        shape: const CircleBorder(),
        side: const BorderSide(color: Colors.white10, width: 1.0),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  List<PopupMenuEntry<dynamic>> _buildMenuItems(BuildContext context) {
    final playerModel = context.read<PlayerModel>();
    final isCurrentlyOpen =
        playerModel.currentlyOpen.value?.media.id == widget.media.id;

    return [
      if (_remoteTarget case final player?)
        PopupMenuItem(
          onTap: () => _playIn(player),
          child: Text('Play in ${player.sessionName}'),
        ),
      PopupMenuItem(
        onTap: () => _thumbnailController.regenerateThumbnail(),
        child: const Text('Regenerate Thumbnail'),
      ),
      if (isCurrentlyOpen)
        PopupMenuItem(
          onTap: () => _thumbnailController.currentFrameAsThumbnail(),
          child: const Text('Current frame as thumbnail'),
        ),
      PopupMenuItem(
        onTap: () async {
          await PlatformUtils.openFileExplorer(widget.media.mediaPath);
        },
        child: const Text('Open media file directory'),
      ),
      const PopupMenuDivider(height: 1, thickness: 1),
      PopupMenuItem(
        onTap: widget.onDelete,
        child: const Text(
          'Remove from Library',
          style: TextStyle(color: Colors.red),
        ),
      ),
    ];
  }

  void _showContextMenu(TapUpDetails details) async {
    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;

    final RelativeRect position = RelativeRect.fromRect(
      Rect.fromLTWH(details.globalPosition.dx, details.globalPosition.dy, 0, 0),
      overlay.localToGlobal(Offset.zero) & overlay.size,
    );

    await showMenu(
      context: context,
      position: position,
      menuPadding: EdgeInsets.zero,
      items: _buildMenuItems(context),
      elevation: 8.0,
    );
  }
}
