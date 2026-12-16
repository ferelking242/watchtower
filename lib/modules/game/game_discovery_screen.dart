import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/game/game_platforms.dart';
import 'package:watchtower/modules/game/providers/game_library_provider.dart';
import 'package:watchtower/modules/main_view/widgets/watchtower_header.dart';
import 'package:watchtower/modules/main_view/widgets/watchtower_mode_pill.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:watchtower/utils/constant.dart';

enum _GameMode {
  all('Tous', Icons.apps_rounded, ''),
  action('Action', Icons.sports_martial_arts_rounded, 'action'),
  adventure('Aventure', Icons.explore_rounded, 'adventure'),
  rpg('RPG', Icons.auto_awesome_rounded, 'rpg'),
  racing('Course', Icons.sports_score_rounded, 'racing'),
  fighting('Combat', Icons.sports_kabaddi_rounded, 'fighting'),
  strategy('Stratégie', Icons.psychology_rounded, 'strategy'),
  sports('Sport', Icons.sports_soccer_rounded, 'sport');

  const _GameMode(this.label, this.icon, this.keyword);

  final String label;
  final IconData icon;
  final String keyword;

  bool matches(Manga game) {
    if (this == _GameMode.all) return true;
    final genres = (game.genre ?? const <String>[]).join(' ').toLowerCase();
    return genres.contains(keyword);
  }
}

/// Game discovery hub: shared Watchtower header, Discovery-style pills and a
/// landscape game carousel inspired by the Nintendo Switch eShop.
class GameDiscoveryScreen extends ConsumerStatefulWidget {
  const GameDiscoveryScreen({super.key});

  @override
  ConsumerState<GameDiscoveryScreen> createState() =>
      _GameDiscoveryScreenState();
}

class _GameDiscoveryScreenState extends ConsumerState<GameDiscoveryScreen> {
  _GameMode _mode = _GameMode.all;

  void _openSearch() {
    context.push('/globalSearch', extra: (null, ItemType.game));
  }

  @override
  Widget build(BuildContext context) {
    final games = ref.watch(gameLibraryProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            WatchtowerHeader(onSearch: _openSearch),
            Expanded(
              child: games.when(
                loading: () => const GameDiscoveryLoading(),
                error: (error, _) => _GameError(
                  error: error,
                  onRetry: () => ref.invalidate(gameLibraryProvider),
                ),
                data: (list) => _GameHubBody(
                  games: list,
                  mode: _mode,
                  onModeChanged: (mode) => setState(() => _mode = mode),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameHubBody extends StatelessWidget {
  const _GameHubBody({
    required this.games,
    required this.mode,
    required this.onModeChanged,
  });

  final List<Manga> games;
  final _GameMode mode;
  final ValueChanged<_GameMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final filtered = games.where(mode.matches).toList(growable: false);
    final hasGames = games.isNotEmpty;
    final hasVisible = filtered.isNotEmpty;
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 2, 12, 6),
              itemCount: _GameMode.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 9),
              itemBuilder: (context, index) {
                final item = _GameMode.values[index];
                return WatchtowerModePill(
                  icon: item.icon,
                  label: item.label,
                  selected: mode == item,
                  onTap: () => onModeChanged(item),
                );
              },
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: AppSectionHeader(
            title: hasGames ? 'À la une' : 'Explorer les plateformes',
            subtitle: hasGames
                ? '${filtered.length} jeu${filtered.length > 1 ? 'x' : ''}'
                : 'Installez une extension de jeux pour commencer',
            leadingIcon: Broken.gameboy,
          ),
        ),
        SliverToBoxAdapter(
          child: hasVisible
              ? _GameHeroCarousel(games: filtered)
              : hasGames
              ? _EmptyMode(mode: mode)
              : _PlatformCarousel(onTap: () => _openSearch(context)),
        ),
        if (hasVisible) ...[
          const SliverToBoxAdapter(
            child: AppSectionHeader(
              title: 'Tous les jeux',
              leadingIcon: Broken.gameboy,
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              AppUI.pagePadding(context),
              0,
              AppUI.pagePadding(context),
              120,
            ),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: AppUI.mediaGridColumns(context),
                crossAxisSpacing: AppUI.mediaGridCrossAxisSpacing,
                mainAxisSpacing: 14,
                childAspectRatio: 3 / 4.35,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => _GameGridCard(game: filtered[index]),
                childCount: filtered.length,
              ),
            ),
          ),
        ] else
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
              child: _InstallGameExtensions(onTap: () => _openSearch(context)),
            ),
          ),
      ],
    );
  }

  void _openSearch(BuildContext context) {
    context.push('/globalSearch', extra: (null, ItemType.game));
  }
}

class _EmptyMode extends StatelessWidget {
  const _EmptyMode({required this.mode});

  final _GameMode mode;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(mode.icon, color: cs.primary, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Aucun jeu ${mode.label.toLowerCase()} dans votre bibliothèque.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: cs.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GameHeroCarousel extends StatefulWidget {
  const _GameHeroCarousel({required this.games});

  final List<Manga> games;

  @override
  State<_GameHeroCarousel> createState() => _GameHeroCarouselState();
}

class _GameHeroCarouselState extends State<_GameHeroCarousel> {
  late final PageController _controller;

  @override
  void initState() {
    super.initState();
    final width = MediaQuery.sizeOf(context).width;
    _controller = PageController(
      viewportFraction: width < 600 ? 0.86 : 0.72,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardHeight = (width * 0.52).clamp(210.0, 330.0);
    return SizedBox(
      height: cardHeight,
      child: PageView.builder(
        padEnds: false,
        controller: _controller,
        itemCount: widget.games.length,
        itemBuilder: (context, index) {
          final game = widget.games[index];
          return Padding(
            padding: const EdgeInsets.only(left: 20, right: 12),
            child: _GameHeroCard(
              game: game,
              onTap: game.id == null
                  ? null
                  : () => context.push('/manga-reader/detail', extra: game.id),
            ),
          );
        },
      ),
    );
  }
}

class _GameHeroCard extends StatelessWidget {
  const _GameHeroCard({required this.game, required this.onTap});

  final Manga game;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cover = game.imageUrl ?? '';
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (cover.isEmpty)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [cs.primary, cs.primaryContainer],
                  ),
                ),
              )
            else
              Image.network(
                toImgUrl(cover),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: cs.surfaceContainerHigh,
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x22000000), Color(0xE6000000)],
                ),
              ),
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.90),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Broken.gameboy,
                              size: 13,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              (game.genre?.isNotEmpty ?? false)
                                  ? game.genre!.first
                                  : 'Jeu',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    game.name ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      height: 1.05,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.play_arrow_rounded, size: 18),
                        SizedBox(width: 4),
                        Text(
                          'Jouer',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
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

class _PlatformCarousel extends StatelessWidget {
  const _PlatformCarousel({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardHeight = (width * 0.52).clamp(210.0, 330.0);
    final platforms = gamePlatforms.skip(1).toList(growable: false);
    return SizedBox(
      height: cardHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(left: 20, right: 20),
        itemCount: platforms.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final platform = platforms[index];
          return SizedBox(
            width: (width * 0.78).clamp(240.0, 420.0),
            child: _PlatformCard(platform: platform, onTap: onTap),
          );
        },
      ),
    );
  }
}

class _PlatformCard extends StatelessWidget {
  const _PlatformCard({required this.platform, required this.onTap});

  final GamePlatform platform;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                platform.color.withValues(alpha: 0.95),
                platform.color.withValues(alpha: 0.55),
              ],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -12,
                top: 14,
                child: Icon(
                  platform.icon,
                  size: 150,
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(platform.icon, color: Colors.white, size: 32),
                    const SizedBox(height: 12),
                    Text(
                      platform.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      platform.subtitle,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GameGridCard extends StatelessWidget {
  const _GameGridCard({required this.game});

  final Manga game;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cover = game.imageUrl ?? '';
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: game.id == null
          ? null
          : () => context.push('/manga-reader/detail', extra: game.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: double.infinity,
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
    );
  }
}

class _InstallGameExtensions extends StatelessWidget {
  const _InstallGameExtensions({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outline.withValues(alpha: 0.15)),
      ),
      child: Column(
        children: [
          Icon(Broken.gameboy, size: 34, color: cs.primary),
          const SizedBox(height: 10),
          Text(
            'Aucun jeu installé',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Ajoutez une extension de jeux pour remplir ce carrousel.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurface.withValues(alpha: 0.60),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.tonalIcon(
            onPressed: onTap,
            icon: const Icon(Broken.search_normal_1, size: 17),
            label: const Text('Chercher des jeux'),
          ),
        ],
      ),
    );
  }
}

class _GameError extends StatelessWidget {
  const _GameError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Broken.gameboy, size: 40, color: cs.onSurfaceVariant),
            const SizedBox(height: 12),
            const Text('Impossible de charger les jeux'),
            const SizedBox(height: 14),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }
}

class GameDiscoveryLoading extends StatelessWidget {
  const GameDiscoveryLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return AppShimmerScope(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
              itemCount: 6,
              separatorBuilder: (_, _) => const SizedBox(width: 9),
              itemBuilder: (_, _) => const SizedBox(
                width: 96,
                child: AppShimmerBlock(radius: 20),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
            child: Row(
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: AppShimmerBlock(radius: 6),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      SizedBox(
                        height: 16,
                        child: AppShimmerBlock(radius: 6),
                      ),
                      SizedBox(height: 6),
                      SizedBox(
                        width: 120,
                        height: 10,
                        child: AppShimmerBlock(radius: 5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: (MediaQuery.sizeOf(context).width * 0.52).clamp(
              210.0,
              330.0,
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 20, right: 20),
              itemCount: 3,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, _) => SizedBox(
                width: (MediaQuery.sizeOf(context).width * 0.78).clamp(
                  240.0,
                  420.0,
                ),
                child: const AppShimmerBlock(radius: 22),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: SizedBox(height: 14, child: AppShimmerBlock(radius: 8)),
          ),
        ],
      ),
    );
  }
}
