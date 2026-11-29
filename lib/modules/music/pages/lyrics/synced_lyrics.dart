import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:flutter/material.dart';
import 'package:watchtower/modules/music/collections/music_icons.dart';
import 'package:watchtower/modules/music/design/music_design.dart';
import 'package:watchtower/modules/music/design/music_motion.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/modules/lyrics/zoom_controls.dart';
import 'package:watchtower/modules/music/components/shimmers/shimmer_lyrics.dart';
import 'package:watchtower/modules/music/extensions/constrains.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/hooks/controllers/use_auto_scroll_controller.dart';
import 'package:watchtower/modules/music/modules/lyrics/use_synced_lyrics.dart';
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:watchtower/modules/music/provider/audio_player/audio_player.dart';
import 'package:watchtower/modules/music/provider/lyrics/synced.dart';
import 'package:watchtower/modules/music/services/audio_player/audio_player.dart';
import 'package:watchtower/modules/music/services/logger/logger.dart';

class SyncedLyrics extends HookConsumerWidget {
  final PaletteColor palette;
  final bool? isModal;
  final int defaultTextZoom;

  const SyncedLyrics({
    required this.palette,
    this.isModal,
    this.defaultTextZoom = 100,
    super.key,
  });

  @override
  Widget build(BuildContext context, ref) {
    final mediaQuery = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);

    final playlist = ref.watch(audioPlayerProvider);

    final controller = useAutoScrollController();

    final delay = ref.watch(syncedLyricsDelayProvider);

    final timedLyricsQuery =
        ref.watch(syncedLyricsProvider(playlist.activeTrack));

    final lyricValue = timedLyricsQuery.asData?.value;

    final lyricsState = ref.watch(
      syncedLyricsMapProvider(playlist.activeTrack),
    );
    final currentTime =
        useSyncedLyrics(ref, lyricsState.asData?.value.lyricsMap ?? {}, delay);
    final textZoomLevel = useState<int>(defaultTextZoom);

    
    ref.listen(
      audioPlayerProvider.select((s) => s.activeTrack),
      (previous, next) {
        controller.animateTo(
          0,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
        );
        ref.read(syncedLyricsDelayProvider.notifier).set(0);
      },
    );

    final headlineTextStyle = (mediaQuery.mdAndUp
            ? theme.textTheme.headlineMedium!
            : theme.textTheme.headlineSmall!.copyWith(fontSize: 25))
        .copyWith(
      color: palette.titleTextColor,
    );

    final bodyTextTheme = Theme.of(context).textTheme.bodyLarge!.copyWith(
      color: palette.bodyTextColor,
    );

    useEffect(() {
      StreamSubscription? subscription;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        subscription = audioPlayer.positionStream.listen((event) {
          try {
            if (event > Duration.zero || !controller.hasClients) return;
            controller.animateTo(
              0,
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeInOut,
            );
          } catch (e, stack) {
            AppLogger.reportError(e, stack);
          }
        });
      });

      return subscription?.cancel;
    }, [controller]);

    // Lines melt into the edges instead of being clipped mid-glyph, which is
    // what makes the reference lyric view feel like a moving text column.
    return Stack(
      children: [
        ShaderMask(
          shaderCallback: (rect) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black,
              Colors.black,
              Colors.transparent,
            ],
            stops: [0, 0.12, 0.82, 1],
          ).createShader(rect),
          blendMode: BlendMode.dstIn,
          child: CustomScrollView(
            controller: controller,
            slivers: [
            if (isModal != true)
              SliverAppBar(
                automaticallyImplyLeading: false,
                backgroundColor: Colors.transparent,
                centerTitle: true,
                title: Text(
                  playlist.activeTrack?.name ?? context.l10n.not_playing,
                  style: headlineTextStyle,
                ),
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(40),
                  child: Text(
                    playlist.activeTrack?.artists.asString() ?? "",
                    style:
                        mediaQuery.mdAndUp ? theme.textTheme.headlineSmall! : theme.textTheme.titleLarge!,
                  ),
                ),
              ),
            if (lyricValue != null &&
                lyricValue.lyrics.isNotEmpty &&
                lyricsState.asData?.value.static != true)
              SliverList.builder(
                itemCount: lyricValue.lyrics.length,
                itemBuilder: (context, index) {
                  final lyricSlice = lyricValue.lyrics[index];
                  final isActive = lyricSlice.time.inSeconds == currentTime;

                  if (isActive) {
                    controller.scrollToIndex(
                      index,
                      preferPosition: AutoScrollPosition.middle,
                    );
                  }
                  return AutoScrollTag(
                    key: ValueKey(index),
                    index: index,
                    controller: controller,
                    child: lyricSlice.text.isEmpty
                        ? Container(
                            padding: index == lyricValue.lyrics.length - 1
                                ? EdgeInsets.only(
                                    bottom: mediaQuery.height / 2,
                                  )
                                : null,
                          )
                        : _LyricLine(
                            text: lyricSlice.text,
                            active: isActive,
                            distance:
                                (lyricSlice.time.inSeconds - currentTime).abs(),
                            zoom: textZoomLevel.value / 100,
                            bottomPadding:
                                index == lyricValue.lyrics.length - 1 ? 100 : 0,
                            onTap: () async {
                              final time = Duration(
                                seconds:
                                    (lyricSlice.time.inSeconds - delay).toInt(),
                              );
                              if (time > audioPlayer.duration ||
                                  time.isNegative) {
                                return;
                              }
                              await audioPlayer.seek(time);
                            },
                          ),
                  );
                },
              ),
            if (playlist.activeTrack != null &&
                (timedLyricsQuery.isLoading || timedLyricsQuery.isRefreshing))
              const SliverToBoxAdapter(child: ShimmerLyrics())
            else if (playlist.activeTrack != null &&
                (timedLyricsQuery.hasError)) ...[
              SliverToBoxAdapter(
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    context.l10n.no_lyrics_available,
                    style: bodyTextTheme,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 26)),
              const SliverToBoxAdapter(
                child: Icon(MusicIcons.noLyrics),
              ),
            ] else if (lyricsState.asData?.value.static == true)
              SliverFillRemaining(
                child: Center(
                  child: RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                      style: bodyTextTheme,
                      children: [
                        TextSpan(
                          text: context.l10n.synced_lyrics_not_available,
                        ),
                        TextSpan(
                          text: " ${context.l10n.plain_lyrics} ",
                          style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                            color: palette.bodyTextColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextSpan(text: context.l10n.tab_instead),
                      ],
                    ),
                  ),
                ),
              ),
          ],
          ),
        ),
        Align(
          alignment: Alignment.bottomRight,
          child: Builder(builder: (context) {
            final actions = [
              ZoomControls(
                value: delay,
                onChanged: (value) =>
                    ref.read(syncedLyricsDelayProvider.notifier).set(value),
                interval: 1,
                unit: "s",
                increaseIcon: const Icon(MusicIcons.add),
                decreaseIcon: const Icon(MusicIcons.remove),
                direction: isModal == true ? Axis.horizontal : Axis.vertical,
              ),
              ZoomControls(
                value: textZoomLevel.value,
                onChanged: (value) => textZoomLevel.value = value,
                min: 50,
                max: 200,
              ),
            ];

            return isModal == true
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: actions,
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: actions,
                  );
          }),
        ),
      ],
    );
  }
}

/// One lyric line with three tiers of emphasis: the sung line, its immediate
/// neighbours and the rest of the text. The emphasis rides on weight, tracking
/// and scale rather than colour alone, so it stays readable on any palette.
class _LyricLine extends StatelessWidget {
  final String text;
  final bool active;

  /// Distance in seconds from the playhead; used to fade neighbours.
  final int distance;
  final double zoom;
  final double bottomPadding;
  final VoidCallback onTap;

  const _LyricLine({
    required this.text,
    required this.active,
    required this.distance,
    required this.zoom,
    required this.onTap,
    this.bottomPadding = 0,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final opacity = active ? 1.0 : (distance <= 2 ? 0.55 : 0.32);
    final size = (active ? 28.0 : 26.0) * zoom;

    return Padding(
      padding: EdgeInsets.only(
        top: MusicSpace.sm,
        bottom: MusicSpace.sm + bottomPadding,
      ),
      child: Center(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedOpacity(
              opacity: opacity,
              duration: MusicMotion.normal,
              curve: MusicMotion.emphasized,
              child: AnimatedScale(
                scale: active ? 1.02 : 1,
                duration: MusicMotion.normal,
                curve: MusicMotion.spring,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: AnimatedDefaultTextStyle(
                    duration: MusicMotion.normal,
                    curve: MusicMotion.emphasized,
                    textAlign: TextAlign.center,
                    style: MusicType.headline.copyWith(
                      fontSize: size,
                      height: 1.25,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      letterSpacing: active ? -0.6 : -0.2,
                      color: scheme.onSurface,
                    ),
                    child: Text(text),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
