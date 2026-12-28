import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/extensions.dart';
import 'package:syncopathy/helper/switcher_fade.dart';
import 'package:syncopathy/helper/task_queue.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/media_library/thumbnail_generator.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/video_player.dart';

/// A one-shot action sent from a [MediaThumbnailController] to the
/// [MediaThumbnail] currently listening to it.
enum ThumbnailCommand { regenerate, currentFrameAsThumbnail }

/// Dispatches thumbnail actions to a [MediaThumbnail] over a broadcast stream,
/// so the controller never holds a reference back into the widget's state. The
/// owner (the media card) creates it and is responsible for [dispose].
class MediaThumbnailController {
  final _commands = StreamController<ThumbnailCommand>.broadcast();
  Stream<ThumbnailCommand> get commands => _commands.stream;

  void regenerateThumbnail() => _commands.add(ThumbnailCommand.regenerate);

  void currentFrameAsThumbnail() =>
      _commands.add(ThumbnailCommand.currentFrameAsThumbnail);

  void dispose() => _commands.close();
}

class MediaThumbnail extends SignalStatefulWidget {
  final MediaThumbnailController controller;
  final MediaFile media;
  const MediaThumbnail({
    super.key,
    required this.media,
    required this.controller,
  });

  @override
  State<MediaThumbnail> createState() => _MediaThumbnailState();
}

enum _LoadingState { idle, quiet, visible }

class _MediaThumbnailState extends State<MediaThumbnail> {
  final Signal<_LoadingState> _loadingState = signal(_LoadingState.idle);
  final Signal<Uint8List?> _thumbnail = signal(null);
  Timer? _loadingTimer;
  int _loadGeneration = 0;
  StreamSubscription<ThumbnailCommand>? _commandSub;
  RequestTicket<Uint8List>? _request;

  @override
  void initState() {
    super.initState();
    _commandSub = widget.controller.commands.listen(_handleCommand);
    _generateThumbnail(0.03, false);
  }

  @override
  void dispose() {
    _commandSub?.cancel();
    _loadingTimer?.cancel();
    // Scrolling past a card should not commit to generating its thumbnail. A
    // no-op once the request has started or already resolved — in particular it
    // must not touch a request another card made for the same media, which is
    // what a re-sort produces: the replacement card is built before this one is
    // unmounted.
    _request?.cancel();
    _loadingState.dispose();
    _thumbnail.dispose();
    super.dispose();
  }

  void _handleCommand(ThumbnailCommand command) {
    switch (command) {
      case ThumbnailCommand.regenerate:
        final seekFraction = 0.01 + Random().nextInt(94) * 0.01;
        _generateThumbnail(seekFraction, true);
      case ThumbnailCommand.currentFrameAsThumbnail:
        _setThumbnail(getIt.get<VideoPlayer>().screenshot());
    }
  }

  Future<void> _setThumbnail(Future<Uint8List?> bytesFuture) async {
    // A previous capture or generation can finish after a retry. Only the
    // latest request owns the image and its delayed loading indicator.
    final generation = ++_loadGeneration;
    _loadingState.value = _LoadingState.quiet;
    _loadingTimer?.cancel();
    _loadingTimer = Timer(const Duration(milliseconds: 200), () {
      if (_loadingState.value == _LoadingState.quiet) {
        _loadingState.value = _LoadingState.visible;
      }
    });
    try {
      final bytes = await bytesFuture;
      if (mounted && generation == _loadGeneration) _thumbnail.value = bytes;
    } catch (e) {
      Logger.warning("Thumbnail error: $e");
    } finally {
      if (mounted && generation == _loadGeneration) {
        _loadingTimer?.cancel();
        _loadingState.value = _LoadingState.idle;
      }
    }
  }

  Future<void> _generateThumbnail(double seekFraction, bool regenerate) async {
    if (_thumbnail.value != null && !regenerate) return;
    final previous = _request;
    final ticket = ThumbnailGenerator().addRequest(
      ThumbnailRequest(
        file: widget.media,
        seekFraction: seekFraction,
        regenerate: regenerate,
      ),
    );
    _request = ticket;
    // Released after the new claim is taken, so a still-queued task isn't
    // dropped and immediately re-queued in between.
    previous?.cancel();
    await _setThumbnail(ticket.result);
  }

  @override
  Widget build(BuildContext context) {
    final mediaIcon = widget.media.type == MediaType.audio
        ? Icons.audiotrack
        : Icons.movie;

    final loadingState = _loadingState.value;
    final thumbnail = _thumbnail.value;

    final thumbnailWidget = switch ((loadingState, thumbnail)) {
      (_LoadingState.visible, _) => const Center(
        key: ValueKey('loading'),
        child: CircularProgressIndicator(),
      ),
      (_, null) => Center(
        key: const ValueKey('empty'),
        child: Icon(
          mediaIcon,
          size: 48,
          color: Theme.of(context).colorScheme.onSurface.withAlphaF(0.5),
        ),
      ),
      (_, Uint8List bytes) => Image.memory(
        key: const ValueKey('loaded'),
        bytes,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      ),
    };

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      transitionBuilder: switcherFade,
      child: thumbnailWidget,
    );
  }
}
