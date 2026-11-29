import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:flutter/material.dart';

import 'package:watchtower/modules/music/collections/music_icons.dart';
import 'package:watchtower/modules/music/collections/intents.dart';
import 'package:watchtower/modules/music/design/music_design.dart';
import 'package:watchtower/modules/music/design/music_motion.dart';
import 'package:watchtower/modules/music/extensions/constrains.dart';
import 'package:watchtower/modules/music/extensions/duration.dart';
import 'package:watchtower/modules/music/modules/player/use_progress.dart';
import 'package:watchtower/modules/music/provider/audio_player/audio_player.dart';
import 'package:watchtower/modules/music/provider/audio_player/querying_track_info.dart';
import 'package:watchtower/modules/music/services/audio_player/audio_player.dart';
import 'package:watchtower/modules/music/utils/platform.dart';

class PlayerControls extends HookConsumerWidget {
  final PaletteGenerator? palette;
  final bool compact;

  const PlayerControls({
    this.palette,
    this.compact = false,
    super.key,
  });

  static FocusNode focusNode = FocusNode();

  @override
  Widget build(BuildContext context, ref) {
    final shortcuts = useMemoized(
      () => {
        const SingleActivator(LogicalKeyboardKey.arrowRight): SeekIntent(ref, true),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): SeekIntent(ref, false),
      },
      [ref],
    );
    final actions = useMemoized(() => {SeekIntent: SeekAction()}, []);
    final isFetchingActiveTrack = ref.watch(queryingTrackInfoProvider);
    final playing = useStream(audioPlayer.playingStream).data ?? audioPlayer.isPlaying;
    final theme = Theme.of(context);
    final iconSize = kIsMobile ? 28.0 : 22.0;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (focusNode.canRequestFocus) focusNode.requestFocus();
      },
      child: FocusableActionDetector(
        focusNode: focusNode,
        shortcuts: shortcuts,
        actions: actions,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              if (!compact)
                HookBuilder(
                  builder: (context) {
                    final mediaQuery = MediaQuery.sizeOf(context);
                    final (:bufferProgress, :duration, :position, :progressStatic) =
                        useProgress(ref);
                    final progress = useState<double>(
                      useMemoized(() => progressStatic.toDouble(), []),
                    );

                    useEffect(() {
                      progress.value = progressStatic.toDouble();
                      return null;
                    }, [progressStatic]);

                    return Column(
                      children: [
                        SizedBox(
                          width: mediaQuery.xlAndUp ? 600 : 500,
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: MusicSizes.sliderTrack + 1.5,
                              activeTrackColor: MusicColors.accent,
                              inactiveTrackColor: MusicColors.hairline,
                              secondaryActiveTrackColor: MusicColors.pressOverlay,
                              thumbColor: Theme.of(context).colorScheme.onSurface,
                              overlayColor:
                                  MusicColors.accent.withValues(alpha: 0.12),
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 5,
                                pressedElevation: 0,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 14,
                              ),
                              trackShape: const RoundedRectSliderTrackShape(),
                              showValueIndicator: ShowValueIndicator.never,
                            ),
                            child: Slider(
                              secondaryTrackValue: bufferProgress.toDouble(),
                              value: progress.value.clamp(0.0, 1.0),
                              onChanged: isFetchingActiveTrack
                                  ? null
                                  : (v) => progress.value = v,
                              onChangeEnd: (value) async {
                                await audioPlayer.seek(
                                  Duration(
                                    seconds:
                                        (value * duration.inSeconds).toInt(),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: MusicSpace.sm),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                position.toHumanReadableString(),
                                style: MusicType.tabular.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                duration.toHumanReadableString(),
                                style: MusicType.tabular.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Consumer(builder: (context, ref, _) {
                    final shuffled =
                        ref.watch(audioPlayerProvider.select((s) => s.shuffled));
                    return IconButton(
                      icon: Icon(
                        MusicIcons.shuffle,
                        color: shuffled ? MusicColors.accent : null,
                        size: iconSize,
                      ),
                      onPressed: isFetchingActiveTrack
                          ? null
                          : () => audioPlayer.setShuffle(!shuffled),
                    );
                  }),
                  IconButton(
                    icon: Icon(MusicIcons.skipBack, size: iconSize),
                    onPressed:
                        isFetchingActiveTrack ? null : audioPlayer.skipToPrevious,
                  ),
                  _PlayPauseButton(
                    playing: playing,
                    loading: isFetchingActiveTrack,
                    onPressed: isFetchingActiveTrack
                        ? null
                        : Actions.handler<PlayPauseIntent>(
                            context, PlayPauseIntent(ref)),
                  ),
                  IconButton(
                    icon: Icon(MusicIcons.skipForward, size: iconSize),
                    onPressed:
                        isFetchingActiveTrack ? null : audioPlayer.skipToNext,
                  ),
                  Consumer(builder: (context, ref, _) {
                    final loopMode =
                        ref.watch(audioPlayerProvider.select((s) => s.loopMode));
                    final isLooping = loopMode == PlaylistMode.single ||
                        loopMode == PlaylistMode.loop;
                    return IconButton(
                      icon: Icon(
                        loopMode == PlaylistMode.single
                            ? MusicIcons.repeatOne
                            : MusicIcons.repeat,
                        color: isLooping ? MusicColors.accent : null,
                        size: iconSize,
                      ),
                      onPressed: isFetchingActiveTrack
                          ? null
                          : () async {
                              await audioPlayer.setLoopMode(
                                switch (loopMode) {
                                  PlaylistMode.loop => PlaylistMode.single,
                                  PlaylistMode.single => PlaylistMode.none,
                                  PlaylistMode.none => PlaylistMode.loop,
                                },
                              );
                            },
                    );
                  }),
                ],
              ),
              const SizedBox(height: 5),
            ],
          ),
        ),
      ),
    );
  }
}

/// Transport play/pause: a solid disc that dips on press, matching the size
/// of the reference player's primary control.
class _PlayPauseButton extends StatefulWidget {
  final bool playing;
  final bool loading;
  final VoidCallback? onPressed;

  const _PlayPauseButton({
    required this.playing,
    required this.loading,
    this.onPressed,
  });

  @override
  State<_PlayPauseButton> createState() => _PlayPauseButtonState();
}

class _PlayPauseButtonState extends State<_PlayPauseButton> {
  bool _pressed = false;

  void _set(bool value) {
    if (widget.onPressed == null || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = widget.onPressed != null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onPressed,
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1,
        duration: MusicMotion.fast,
        curve: MusicMotion.emphasized,
        child: AnimatedContainer(
          duration: MusicMotion.normal,
          curve: MusicMotion.emphasized,
          height: MusicSizes.playButton,
          width: MusicSizes.playButton,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled
                ? scheme.onSurface
                : scheme.onSurface.withValues(alpha: 0.3),
            boxShadow: [
              // Static accent halo instead of a looping pulse: a repeating
              // animation here would keep `pumpAndSettle` spinning forever.
              if (widget.playing)
                BoxShadow(
                  color: MusicColors.accent.withValues(alpha: 0.45),
                  blurRadius: 34,
                  spreadRadius: 2,
                ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Center(
            child: widget.loading
                ? SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: scheme.surface,
                    ),
                  )
                : AnimatedSwitcher(
                    duration: MusicMotion.fast,
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Icon(
                      widget.playing ? MusicIcons.pause : MusicIcons.play,
                      key: ValueKey(widget.playing),
                      size: 30,
                      color: scheme.surface,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
