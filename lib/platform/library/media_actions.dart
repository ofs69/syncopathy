import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/helper/constants.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/media_library/media_manager.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/video_player.dart';

/// The favorite/dislike/close actions for the currently open media. Kept as its
/// own StatefulWidget so toggling a rating rebuilds just these buttons — which
/// also keeps the favorite and dislike icons consistent when a toggle flips both
/// — instead of rebuilding the whole app bar via `setState`.
class MediaActionButtons extends StatefulWidget {
  const MediaActionButtons({
    super.key,
    required this.video,
    required this.mediaManager,
    required this.isPlaylist,
  });

  final MediaFile video;
  final MediaManager? mediaManager;
  final bool isPlaylist;

  @override
  State<MediaActionButtons> createState() => _MediaActionButtonsState();
}

class _MediaActionButtonsState extends State<MediaActionButtons> {
  void _toggleRating(MediaRating rating) {
    try {
      oBox.mediaRepository.toggleRating(widget.video, rating);
    } catch (_) {
      AlertManager.showError("Couldn't update the rating. Please try again.");
      return;
    }
    // The icon flip (re-read from the entity below) is the confirmation.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.video;
    return Row(
      children: [
        if (widget.mediaManager != null)
          _buildRatingButton(
            active: video.isFavorite,
            activeIcon: Icons.star,
            inactiveIcon: Icons.star_border,
            activeColor: favoriteColor,
            rating: MediaRating.like,
            activeTooltip: 'Remove from Favorites',
            inactiveTooltip: 'Add to Favorites',
          ),
        if (widget.mediaManager != null)
          _buildRatingButton(
            active: video.isDislike,
            activeIcon: Icons.thumb_down,
            inactiveIcon: Icons.thumb_down_off_alt,
            activeColor: dislikeColor,
            rating: MediaRating.dislike,
            activeTooltip: 'Remove Dislike',
            inactiveTooltip: 'Dislike Video',
          ),
        if (widget.mediaManager != null) const SizedBox(width: 16),
        // Closes the local player, so it is only offered while the local
        // player is the one playing. Under an external session it would report
        // success and change nothing anyone can see.
        if (!syncopathySimpleMode && getIt.get<VideoPlayer>().ownsPlayback)
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => getIt.get<VideoPlayer>().closeMedia(),
            tooltip: widget.isPlaylist ? 'Close Playlist' : 'Close Video',
          ),
      ],
    );
  }

  /// A rating toggle: when [active] it shows [activeIcon]/[activeColor] and
  /// clears the rating on tap; otherwise it applies [rating]. Shared by the
  /// favorite and dislike buttons.
  Widget _buildRatingButton({
    required bool active,
    required IconData activeIcon,
    required IconData inactiveIcon,
    required Color activeColor,
    required MediaRating rating,
    required String activeTooltip,
    required String inactiveTooltip,
  }) {
    return IconButton(
      icon: Icon(
        active ? activeIcon : inactiveIcon,
        color: active ? activeColor : null,
      ),
      onPressed: () => _toggleRating(rating),
      tooltip: active ? activeTooltip : inactiveTooltip,
    );
  }
}
