import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:collection/collection.dart';
import 'package:fuzzywuzzy/fuzzywuzzy.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:watchtower/modules/music/components/fallbacks/error_box.dart';
import 'package:watchtower/modules/music/components/button/filter_button.dart';
import 'package:watchtower/modules/music/components/scaffold/music_page_scaffold.dart';
import 'package:watchtower/modules/music/components/fallbacks/no_default_metadata_plugin.dart';
import 'package:watchtower/modules/music/components/playbutton_view/playbutton_view.dart';
import 'package:watchtower/modules/music/modules/album/album_card.dart';
import 'package:watchtower/modules/music/components/fallbacks/anonymous_fallback.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/core/auth.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/library/albums.dart';
import 'package:watchtower/modules/music/services/metadata/errors/exceptions.dart';

class UserAlbumsPage extends HookConsumerWidget {
  static const name = 'user_albums';
  const UserAlbumsPage({super.key});

  @override
  Widget build(BuildContext context, ref) {
    final authenticated = ref.watch(metadataPluginAuthenticatedProvider);
    final albumsQuery = ref.watch(metadataPluginSavedAlbumsProvider);
    final albumsQueryNotifier =
        ref.watch(metadataPluginSavedAlbumsProvider.notifier);

    final controller = useScrollController();
    final searchText = useState('');
    final sortOrder = useState(MusicSortOrder.server);

    final albums = useMemoized(() {
      final source = albumsQuery.asData?.value.items ?? [];
      if (searchText.value.isEmpty) {
        return sortMusicEntries(source, sortOrder.value, (e) => e.name);
      }
      return sortMusicEntries(
        source
            .map((e) => (weightedRatio(e.name, searchText.value), e))
            .sorted((a, b) => b.$1.compareTo(a.$1))
            .where((e) => e.$1 > 50)
            .map((e) => e.$2)
            .toList(),
        sortOrder.value,
        (e) => e.name,
      );
    }, [albumsQuery.asData?.value, searchText.value, sortOrder.value]);

    if (albumsQuery.error
        case MetadataPluginException(
          errorCode: MetadataPluginErrorCode.noDefaultMetadataPlugin,
          message: _,
        )) {
      return const Center(child: NoDefaultMetadataPlugin());
    }

    if (authenticated.asData?.value != true) {
      return const AnonymousFallback();
    }

    if (albumsQuery.hasError) {
      return ErrorBox(
        error: albumsQuery.error!,
        onRetry: () {
          ref.invalidate(metadataPluginSavedAlbumsProvider);
        },
      );
    }

    return RefreshIndicator.adaptive(
      onRefresh: () async {
        ref.invalidate(metadataPluginSavedAlbumsProvider);
      },
      child: MusicPageScaffold(
        title: context.l10n.albums,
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
        searchHint: context.l10n.filter_albums,
        onSearchChanged: (value) => searchText.value = value,
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 10)),
          if (albums.isEmpty &&
              !albumsQuery.isLoading &&
              searchText.value.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              sliver: SliverToBoxAdapter(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    AppEmptyState(
                      icon: Broken.music_square,
                      title: context.l10n.no_favorite_albums_yet,
                      message: context.l10n.search_to_get_results,
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              sliver: PlaybuttonView(
                controller: controller,
                itemCount: albums.length,
                hasMore: albumsQuery.asData?.value.hasMore == true,
                isLoading: albumsQuery.isLoading,
                onRequestMore: albumsQueryNotifier.fetchMore,
                gridItemBuilder: (context, index) =>
                    AlbumCard(albums[index]),
                listItemBuilder: (context, index) =>
                    AlbumCard.tile(albums[index]),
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
