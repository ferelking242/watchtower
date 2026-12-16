import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/game/game_platforms.dart';
import 'package:watchtower/modules/game/providers/game_library_provider.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/constant.dart';

/// The Game tab of the unified library: platform picker, installed game rail
/// and the emulator/ROM feature cards. The discovery hub no longer owns this
/// content; it lives here, next to the user's game rows.
class GameLibraryPanel extends ConsumerStatefulWidget {
  const GameLibraryPanel({super.key});

  @override
  ConsumerState<GameLibraryPanel> createState() => _GameLibraryPanelState();
}

class _GameLibraryPanelState extends ConsumerState<GameLibraryPanel> {
  int _selectedPlatform = 0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final games = ref.watch(gameLibraryProvider);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              itemCount: gamePlatforms.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final p = gamePlatforms[i];
                final selected = _selectedPlatform == i;
                return FilterChip(
                  avatar: Icon(
                    p.icon,
                    size: 16,
                    color: selected ? Colors.white : p.color,
                  ),
                  label: Text(p.name),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: p.color,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : null,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                  onSelected: (_) => setState(() => _selectedPlatform = i),
                );
              },
            ),
          ),
          games.when(
            loading: () => const _GameRailSkeleton(),
            error: (_, _) => const SizedBox.shrink(),
            data: (list) => list.isEmpty
                ? const SizedBox.shrink()
                : _InstalledGamesRail(games: list),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Icon(
                  gamePlatforms[_selectedPlatform].icon,
                  size: 26,
                  color: gamePlatforms[_selectedPlatform].color,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.game_platform_games(
                          gamePlatforms[_selectedPlatform].name,
                        ),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        gamePlatforms[_selectedPlatform].subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurface.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _GameFeatureCard(
            icon: Icons.download_for_offline_rounded,
            title: context.l10n.game_feature_download_title,
            subtitle: context.l10n.game_feature_download_subtitle,
            color: Colors.blue,
          ),
          const SizedBox(height: 12),
          _GameFeatureCard(
            icon: Icons.sports_esports_rounded,
            title: context.l10n.game_feature_emulators_title,
            subtitle: context.l10n.game_feature_emulators_subtitle,
            color: Colors.green,
          ),
          const SizedBox(height: 12),
          _GameFeatureCard(
            icon: Icons.star_rounded,
            title: context.l10n.game_feature_track_title,
            subtitle: context.l10n.game_feature_track_subtitle,
            color: Colors.amber,
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton.icon(
              onPressed: () => context.go('/browse'),
              icon: const Icon(Icons.explore_outlined),
              label: Text(context.l10n.game_browse_extensions),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: gamePlatforms[_selectedPlatform].color,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InstalledGamesRail extends StatelessWidget {
  const _InstalledGamesRail({required this.games});

  final List<Manga> games;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Mes jeux',
          actionLabel: games.length > 8 ? 'Tout' : null,
          onAction: games.length > 8
              ? () => context.go('/Library')
              : null,
        ),
        SizedBox(
          height: 206,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: AppUI.pagePadding(context)),
            itemCount: games.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final game = games[index];
              return _GameCoverCard(game: game);
            },
          ),
        ),
      ],
    );
  }
}

class _GameCoverCard extends StatelessWidget {
  const _GameCoverCard({required this.game});

  final Manga game;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cover = game.imageUrl ?? '';
    return SizedBox(
      width: 132,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: game.id == null
            ? null
            : () => context.push('/manga-reader/detail', extra: game.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: cover.isEmpty
                    ? ColoredBox(color: cs.surfaceContainerHigh)
                    : Image.network(
                        toImgUrl(cover),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            ColoredBox(color: cs.surfaceContainerHigh),
                      ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              game.name ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameRailSkeleton extends StatelessWidget {
  const _GameRailSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmerScope(
      child: SizedBox(
        height: 206,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: AppUI.pagePadding(context)),
          itemCount: 5,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (_, _) => const SizedBox(
            width: 132,
            child: AppShimmerBlock(radius: 14),
          ),
        ),
      ),
    );
  }
}

class _GameFeatureCard extends StatelessWidget {
  const _GameFeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSurface.withValues(alpha: 0.6),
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
