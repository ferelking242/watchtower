import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SliverConstraints;
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';
import 'package:watchtower/modules/music/extensions/constrains.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/modules/stats/summary/summary_card.dart';
import 'package:watchtower/modules/music/provider/history/summary.dart';
import 'package:watchtower/widgets/shimmer_skeleton.dart';

/// Headline block of the stats page: total listening time on the left, the
/// lifetime counters on the right, then the metric tiles.
///
/// The hero answers the question the page is opened for ("how much did I
/// listen?") before the six counters, which are supporting detail.
class StatsPageSummarySection extends HookConsumerWidget {
  const StatsPageSummarySection({super.key});

  SliverGridDelegateWithFixedCrossAxisCount _gridDelegate(
    SliverConstraints constrains,
  ) {
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: constrains.isXs
          ? 2
          : constrains.smAndDown
              ? 3
              : constrains.mdAndDown
                  ? 4
                  : constrains.lgAndDown
                      ? 5
                      : 6,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: constrains.isXs ? 0.92 : 1.05,
    );
  }

  @override
  Widget build(BuildContext context, ref) {
    final cs = Theme.of(context).colorScheme;
    final summary = ref.watch(playbackHistorySummaryProvider);
    final summaryData = summary.asData?.value;

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: _Hero(
              duration: summaryData?.duration,
              tracks: summaryData?.tracks,
              artists: summaryData?.artists,
              loading: summary.isLoading && summaryData == null,
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: Text(
              context.l10n.summary_streamed_overall,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
        if (summaryData == null)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverLayoutBuilder(builder: (context, constrains) {
              return SliverGrid(
                gridDelegate: _gridDelegate(constrains),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => Container(
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  childCount: 6,
                ),
              );
            }),
          )
        else
          ShimmerSkeleton.sliver(
            enabled: summary.isLoading,
            child: SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverLayoutBuilder(builder: (context, constrains) {
                return SliverGrid(
                  gridDelegate: _gridDelegate(constrains),
                  delegate: SliverChildListDelegate([
                    SummaryCard(
                      title: summaryData.duration.inMinutes.toDouble(),
                      unit: context.l10n.summary_minutes,
                      description: context.l10n.summary_listened_to_music,
                      icon: Broken.clock_1,
                      color: cs.primary,
                      onTap: () => context.navigateTo(const StatsMinutesRoute()),
                    ),
                    SummaryCard(
                      title: summaryData.tracks.toDouble(),
                      unit: context.l10n.summary_songs,
                      description: context.l10n.summary_streamed_overall,
                      icon: Broken.musicnote,
                      color: cs.secondary,
                      onTap: () => context.navigateTo(const StatsStreamsRoute()),
                    ),
                    SummaryCard.unformatted(
                      title: summaryData.fees.toStringAsFixed(2),
                      unit: "\$",
                      description: context.l10n.summary_owed_to_artists,
                      icon: Broken.wallet_3,
                      color: cs.tertiary,
                      onTap: () =>
                          context.navigateTo(const StatsStreamFeesRoute()),
                    ),
                    SummaryCard(
                      title: summaryData.artists.toDouble(),
                      unit: context.l10n.summary_artists,
                      description: context.l10n.summary_music_reached_you,
                      icon: Broken.user,
                      color: cs.primaryContainer,
                      onTap: () => context.navigateTo(const StatsArtistsRoute()),
                    ),
                    SummaryCard(
                      title: summaryData.albums.toDouble(),
                      unit: context.l10n.summary_full_albums,
                      description: context.l10n.summary_got_your_love,
                      icon: Broken.music_library_2,
                      color: cs.secondaryContainer,
                      onTap: () => context.navigateTo(const StatsAlbumsRoute()),
                    ),
                    SummaryCard(
                      title: summaryData.playlists.toDouble(),
                      unit: context.l10n.summary_playlists,
                      description: context.l10n.summary_were_on_repeat,
                      icon: Broken.play_circle,
                      color: cs.tertiaryContainer,
                      onTap: () =>
                          context.navigateTo(const StatsPlaylistsRoute()),
                    ),
                  ]),
                );
              }),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 18)),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  final Duration? duration;
  final int? tracks;
  final int? artists;
  final bool loading;

  const _Hero({
    required this.duration,
    required this.tracks,
    required this.artists,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hours = (duration?.inMinutes ?? 0) ~/ 60;
    final minutes = (duration?.inMinutes ?? 0) % 60;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(cs.primary.withValues(alpha: 0.45), cs.surface),
            Color.alphaBlend(cs.tertiary.withValues(alpha: 0.28), cs.surface),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Broken.chart_2, size: 16, color: cs.onSurface),
              const SizedBox(width: 8),
              Text(
                context.l10n.stats,
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 0.6,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (loading)
            Container(
              height: 46,
              width: 160,
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$hours',
                  style: const TextStyle(
                    fontSize: 44,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 2, right: 6),
                  child: Text('h', style: TextStyle(fontSize: 20)),
                ),
                Text(
                  minutes.toString().padLeft(2, '0'),
                  style: const TextStyle(
                    fontSize: 44,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 2),
                  child: Text('min', style: TextStyle(fontSize: 20)),
                ),
              ],
            ),
          const SizedBox(height: 6),
          Text(
            context.l10n.summary_listened_to_music,
            style: TextStyle(
              fontSize: 12.5,
              color: cs.onSurface.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _HeroChip(
                icon: Broken.musicnote,
                label:
                    '${tracks ?? 0} ${context.l10n.summary_songs.toLowerCase()}',
              ),
              _HeroChip(
                icon: Broken.user,
                label:
                    '${artists ?? 0} ${context.l10n.summary_artists.toLowerCase()}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _HeroChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: cs.onSurface.withValues(alpha: 0.85)),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: cs.onSurface.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}
