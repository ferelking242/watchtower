import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:auto_route/auto_route.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:sliding_up_panel/sliding_up_panel.dart';

import 'package:watchtower/modules/music/collections/assets.gen.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';
import 'package:watchtower/modules/music/collections/music_icons.dart';
import 'package:watchtower/modules/music/design/music_design.dart';
import 'package:watchtower/modules/music/design/music_motion.dart';
import 'package:watchtower/modules/music/hooks/utils/use_palette_color.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/modules/player/player_actions.dart';
import 'package:watchtower/modules/music/modules/player/player_controls.dart';
import 'package:watchtower/modules/music/modules/player/volume_slider.dart';
import 'package:watchtower/modules/music/components/dialogs/track_details_dialog.dart';
import 'package:watchtower/modules/music/components/links/artist_link.dart';
import 'package:watchtower/modules/music/components/image/universal_image.dart';
import 'package:watchtower/modules/music/extensions/constrains.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/modules/root/music_navigation_bar.dart';
import 'package:watchtower/modules/music/provider/audio_player/audio_player.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/audio_source/quality_label.dart';
import 'package:watchtower/modules/music/provider/server/active_track_sources.dart';
import 'package:watchtower/modules/music/provider/volume_provider.dart';

class PlayerView extends HookConsumerWidget {
  final PanelController panelController;
  final ScrollController scrollController;
  const PlayerView({
    super.key,
    required this.panelController,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context, ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sourcedCurrentTrack = ref.watch(activeTrackSourcesProvider);
    final currentActiveTrack =
        ref.watch(audioPlayerProvider.select((s) => s.activeTrack));
    final currentActiveTrackSource = sourcedCurrentTrack.asData?.value?.source;
    final isLocalTrack = currentActiveTrack is SpotubeLocalTrackObject;
    final mediaQuery = MediaQuery.sizeOf(context);
    final qualityLabel = ref.watch(audioSourceQualityLabelProvider);

    final shouldHide = useState(true);

    ref.listen(navigationPanelHeight, (_, height) {
      shouldHide.value = (height).ceil() == 50;
    });

    if (shouldHide.value) {
      return const SizedBox();
    }

    useEffect(() {
      if (mediaQuery.lgAndUp) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          panelController.close();
        });
      }
      return null;
    }, [mediaQuery.lgAndUp]);

    String albumArt = useMemoized(
      () => (currentActiveTrack?.album.images).asUrlString(
        placeholder: ImagePlaceholder.albumArt,
      ),
      [currentActiveTrack?.album.images],
    );

    final palette = usePaletteGenerator(albumArt);

    useEffect(() {
      for (final renderView in WidgetsBinding.instance.renderViews) {
        renderView.automaticSystemUiAdjustment = false;
      }

      return () {
        for (final renderView in WidgetsBinding.instance.renderViews) {
          renderView.automaticSystemUiAdjustment = true;
        }
      };
    }, [panelController.isAttached && panelController.isPanelOpen]);

    final onSurface = scheme.onSurface;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        await panelController.close();
      },
      child: Scaffold(
        backgroundColor: MusicColors.canvas,
        body: Stack(
          children: [
            // Artwork-derived wash: the page takes the colour of the cover,
            // then settles back onto the canvas so text stays legible.
            Positioned.fill(
              child: AnimatedContainer(
                duration: MusicMotion.slow,
                curve: MusicMotion.emphasized,
                decoration: BoxDecoration(
                  gradient: MusicGradient.vertical(
                    palette,
                    base: theme.scaffoldBackgroundColor,
                    strength: 0.7,
                  ),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _PlayerAppBar(
                    onClose: panelController.close,
                    subtitle: currentActiveTrack?.album.name,
                    onInfo: currentActiveTrackSource == null
                        ? null
                        : () {
                            showDialog(
                              context: context,
                              builder: (context) {
                                return TrackDetailsDialog(
                                  track: currentActiveTrack
                                      as SpotubeFullTrackObject,
                                );
                              },
                            );
                          },
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(
                        MusicSpace.gutter,
                        0,
                        MusicSpace.gutter,
                        MusicSpace.xl,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Artwork(
                                albumArt: albumArt,
                                trackId: currentActiveTrack?.id,
                                onTap: () => context
                                    .pushRoute(const PlayerLyricsRoute()),
                              ),
                              const SizedBox(height: MusicSpace.xl),
                              AutoSizeText(
                                currentActiveTrack?.name ??
                                    context.l10n.not_playing,
                                style: MusicType.headline
                                    .copyWith(color: onSurface),
                                maxFontSize: 24,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: MusicSpace.xs),
                              if (isLocalTrack)
                                Text(
                                  currentActiveTrack.artists.asString(),
                                  style: MusicType.body.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              else
                                ArtistLink(
                                  artists: currentActiveTrack?.artists ?? [],
                                  textStyle: MusicType.body.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  onRouteChange: (route) {
                                    panelController.close();
                                    context.router.navigateNamed(route);
                                  },
                                  onOverflowArtistClick: () =>
                                      context.navigateTo(
                                    TrackRoute(
                                      trackId: currentActiveTrack!.id,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: MusicSpace.sm),
                              PlayerControls(palette: palette),
                              const SizedBox(height: MusicSpace.sm),
                              PlayerActions(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                showQueue: false,
                              ),
                              const SizedBox(height: MusicSpace.lg),
                              Row(
                                children: [
                                  Expanded(
                                    child: MusicPill(
                                      icon: MusicIcons.music,
                                      label: context.l10n.lyrics,
                                      onTap: () => context
                                          .pushRoute(const PlayerLyricsRoute()),
                                    ),
                                  ),
                                  const SizedBox(width: MusicSpace.sm),
                                  Expanded(
                                    child: MusicPill(
                                      icon: MusicIcons.queue,
                                      label: context.l10n.queue,
                                      onTap: () => context
                                          .pushRoute(const PlayerQueueRoute()),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: MusicSpace.lg),
                              Row(
                                children: [
                                  Icon(
                                    MusicIcons.volumeHigh,
                                    size: MusicSizes.iconSmall,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: MusicSpace.sm),
                                  Expanded(
                                    child: Consumer(
                                      builder: (context, ref, _) {
                                        final volume = ref.watch(volumeProvider);
                                        return VolumeSlider(
                                          fullWidth: true,
                                          value: volume,
                                          onChanged: (value) {
                                            ref
                                                .read(volumeProvider.notifier)
                                                .setVolume(value);
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: MusicSpace.md),
                                  _QualityBadge(label: qualityLabel),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerAppBar extends StatelessWidget {
  final VoidCallback onClose;
  final VoidCallback? onInfo;
  final String? subtitle;

  const _PlayerAppBar({
    required this.onClose,
    this.onInfo,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          const SizedBox(width: MusicSpace.xs),
          IconButton(
            iconSize: MusicSizes.icon,
            icon: const Icon(MusicIcons.angleDown),
            onPressed: onClose,
          ),
          Expanded(
            child: Text(
              subtitle ?? '',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MusicType.label.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
          ),
          IconButton(
            iconSize: MusicSizes.icon,
            icon: const Icon(MusicIcons.info),
            onPressed: onInfo,
          ),
          const SizedBox(width: MusicSpace.xs),
        ],
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  final String albumArt;
  final String? trackId;
  final VoidCallback onTap;

  const _Artwork({
    required this.albumArt,
    required this.onTap,
    this.trackId,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    // The cover shares the viewport with the transport: on a short screen a
    // width-only size pushed the play row below the fold.
    final side = math
        .min(media.width - MusicSpace.gutter * 4, media.height * 0.34)
        .clamp(140.0, MusicSizes.artworkMax)
        .toDouble();
    final radius = BorderRadius.circular(MusicRadius.large);

    return Center(
      child: Hero(
        tag: musicArtworkHeroTag(trackId),
        child: PressableScale(
          onTap: onTap,
          pressedScale: 0.98,
          child: Container(
            height: side,
            width: side,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: UniversalImage(
                path: albumArt,
                placeholder: Assets.images.albumPlaceholder.path,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QualityBadge extends StatelessWidget {
  final String label;

  const _QualityBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: MusicSpace.sm,
        vertical: MusicSpace.xxs,
      ),
      decoration: BoxDecoration(
        color: MusicColors.hairline,
        borderRadius: BorderRadius.circular(MusicRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            MusicIcons.lightningOutlined,
            size: MusicSizes.iconSmall - 2,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: MusicSpace.xxs + 2),
          Text(
            label,
            style: MusicType.caption.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
