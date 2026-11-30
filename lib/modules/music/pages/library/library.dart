import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';
import 'package:watchtower/modules/music/collections/side_bar_tiles.dart';
import 'package:watchtower/modules/music/collections/music_icons.dart';
import 'package:watchtower/modules/music/extensions/constrains.dart';
import 'package:watchtower/modules/music/extensions/context.dart';

class LibraryPage extends HookConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, ref) {
    final router = context.watchRouter;
    final sidebarLibraryTileList = useMemoized(
      () => getSidebarLibraryTileList(context.l10n),
      [context.l10n],
    );
    final index = sidebarLibraryTileList.indexWhere(
      (e) => router.currentPath.startsWith(e.pathPrefix),
    );
    final mediaQuery = MediaQuery.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        context.navigateTo(const HomeRoute());
      },
      child: SafeArea(
        bottom: false,
        child: Scaffold(
          appBar: mediaQuery.smAndDown
              ? AppBar(
                  automaticallyImplyLeading: false,
                  titleSpacing: 0,
                  title: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const SizedBox(width: 8),
                        for (final tile in sidebarLibraryTileList) ...[
                          ChoiceChip(
                            label: Text(tile.title),
                            selected: sidebarLibraryTileList.indexOf(tile) ==
                                index,
                            showCheckmark: false,
                            onSelected: (_) {
                              context.navigateTo(tile.route);
                            },
                          ),
                          const SizedBox(width: 6),
                        ],
                        const SizedBox(width: 2),
                      ],
                    ),
                  ),
                  actions: [
                    IconButton(
                      tooltip: context.l10n.search,
                      icon: const Icon(MusicIcons.search),
                      onPressed: () => context.navigateTo(const SearchRoute()),
                    ),
                    const SizedBox(width: 4),
                  ],
                )
              : null,
          body: const AutoRouter(),
        ),
      ),
    );
  }
}
