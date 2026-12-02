import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:collection/collection.dart';
import 'package:fuzzywuzzy/fuzzywuzzy.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:watchtower/modules/music/components/fallbacks/anonymous_fallback.dart';
import 'package:watchtower/modules/music/components/fallbacks/error_box.dart';
import 'package:watchtower/modules/music/components/button/filter_button.dart';
import 'package:watchtower/modules/music/components/scaffold/music_page_scaffold.dart';
import 'package:watchtower/modules/music/components/fallbacks/no_default_metadata_plugin.dart';
import 'package:watchtower/modules/music/components/shimmers/music_shimmer.dart';
import 'package:watchtower/modules/music/modules/artist/artist_card.dart';
import 'package:watchtower/modules/music/components/waypoint.dart';
import 'package:watchtower/modules/music/extensions/constrains.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/core/auth.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/library/artists.dart';
import 'package:watchtower/modules/music/services/metadata/errors/exceptions.dart';

class UserArtistsPage extends HookConsumerWidget {
  static const name = 'user_artists';
  const UserArtistsPage({super.key});

  @override
  Widget build(BuildContext context, ref) {
    final authenticated = ref.watch(metadataPluginAuthenticatedProvider);
    final artistQuery = ref.watch(metadataPluginSavedArtistsProvider);
    final artistQueryNotifier =
        ref.watch(metadataPluginSavedArtistsProvider.notifier);
    final searchText = useState('');
    final sortOrder = useState(MusicSortOrder.server);
    final controller = useScrollController();

    final filteredArtists = useMemoized(() {
      final artists = artistQuery.asData?.value.items ?? [];
      if (searchText.value.isEmpty) {
        return sortMusicEntries(artists.toList(), sortOrder.value, (e) => e.name);
      }
      return sortMusicEntries(
        artists
            .map((e) => (weightedRatio(e.name, searchText.value), e))
            .sorted((a, b) => b.$1.compareTo(a.$1))
            .where((e) => e.$1 > 50)
            .map((e) => e.$2)
            .toList(),
        sortOrder.value,
        (e) => e.name,
      );
    }, [artistQuery.asData?.value.items, searchText.value, sortOrder.value]);

    if (artistQuery.error
        case MetadataPluginException(
          errorCode: MetadataPluginErrorCode.noDefaultMetadataPlugin,
          message: _,
        )) {
      return const Center(child: NoDefaultMetadataPlugin());
    }

    if (authenticated.asData?.value != true) {
      return const AnonymousFallback();
    }

    if (artistQuery.hasError) {
      return ErrorBox(
        error: artistQuery.error!,
        onRetry: () {
          ref.invalidate(metadataPluginSavedArtistsProvider);
        },
      );
    }

    return RefreshIndicator.adaptive(
      onRefresh: () async {
        ref.invalidate(metadataPluginSavedArtistsProvider);
      },
      child: MusicPageScaffold(
        title: context.l10n.artists,
        scrollController: controller,
        headerActionIcon: Broken.filter,
        pageAction: MusicFilterButton(
          active: sortOrder.value != MusicSortOrder.server,
          onTap: () => showMusicSortSheet(
            context,
            current: sortOrder.value,
            onSelected: (order) => sortOrder.value = order,
          ),
        ),
        showSearch: true,
        searchHint: context.l10n.filter_artist,
        onSearchChanged: (value) => searchText.value = value,
        slivers: [
          if (filteredArtists.isNotEmpty || artistQuery.isLoading)
            SliverLayoutBuilder(builder: (context, constrains) {
              return SliverGrid.builder(
                itemCount: filteredArtists.length + 1,
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 200,
                  mainAxisExtent: constrains.smAndDown ? 225 : 250,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemBuilder: (context, index) {
                  if (index >= filteredArtists.length) {
                    final placeholder = MusicCardShimmer(
                      height: constrains.smAndDown ? 225 : 250,
                    );

                    if (filteredArtists.isEmpty) return placeholder;

                    if (artistQuery.asData?.value.hasMore != true) {
                      return const SizedBox.shrink();
                    }
                    return Waypoint(
                      controller: controller,
                      isGrid: true,
                      onTouchEdge: artistQueryNotifier.fetchMore,
                      child: placeholder,
                    );
                  }
                  return ArtistCard(filteredArtists[index]);
                },
              );
            })
          else if (filteredArtists.isEmpty &&
              searchText.value.isEmpty &&
              !artistQuery.isLoading)
            SliverToBoxAdapter(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  AppEmptyState(
                    icon: Broken.user_search,
                    title: context.l10n.not_following_artists,
                    message: context.l10n.search_to_get_results,
                  ),
                ],
              ),
            )
          else
            SliverToBoxAdapter(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  AppEmptyState(
                    icon: Broken.user_search,
                    title: context.l10n.nothing_found,
                    message: context.l10n.search_to_get_results,
                  ),
                ],
              ),
            ),
          const SliverSafeArea(
            sliver: SliverToBoxAdapter(child: SizedBox(height: 10)),
          ),
        ],
      ),
    );
  }
}
