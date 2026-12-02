import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fuzzywuzzy/fuzzywuzzy.dart';
import 'package:collection/collection.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:watchtower/modules/music/collections/assets.gen.dart';
import 'package:watchtower/modules/music/components/fallbacks/error_box.dart';
import 'package:watchtower/modules/music/components/button/filter_button.dart';
import 'package:watchtower/modules/music/components/scaffold/music_page_scaffold.dart';
import 'package:watchtower/modules/music/components/fallbacks/no_default_metadata_plugin.dart';
import 'package:watchtower/modules/music/components/playbutton_view/playbutton_view.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/modules/playlist/playlist_create_dialog.dart';
import 'package:watchtower/modules/music/components/fallbacks/anonymous_fallback.dart';
import 'package:watchtower/modules/music/modules/playlist/playlist_card.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/core/auth.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/library/playlists.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/core/user.dart';
import 'package:watchtower/modules/music/services/metadata/errors/exceptions.dart';

class UserPlaylistsPage extends HookConsumerWidget {
  static const name = 'user_playlists';
  const UserPlaylistsPage({super.key});

  @override
  Widget build(BuildContext context, ref) {
    final searchText = useState('');
    final sortOrder = useState(MusicSortOrder.server);

    final authenticated = ref.watch(metadataPluginAuthenticatedProvider);
    final me = ref.watch(metadataPluginUserProvider);
    final playlistsQuery = ref.watch(metadataPluginSavedPlaylistsProvider);
    final playlistsQueryNotifier =
        ref.watch(metadataPluginSavedPlaylistsProvider.notifier);

    final likedTracksPlaylist = useMemoized(
      () => me.asData?.value == null
          ? null
          : SpotubeSimplePlaylistObject(
              id: "user-liked-tracks",
              name: context.l10n.liked_tracks,
              description: context.l10n.liked_tracks_description,
              externalUri: "",
              owner: me.asData!.value!,
              images: [
                SpotubeImageObject(
                  url: Assets.images.likedTracks.path,
                  width: 300,
                  height: 300,
                )
              ]),
      [context.l10n, me.asData?.value],
    );

    final playlists = useMemoized(
      () {
        if (searchText.value.isEmpty) {
          return sortMusicEntries(
            [
              ?likedTracksPlaylist,
              ...?playlistsQuery.asData?.value.items,
            ],
            sortOrder.value,
            (e) => e.name,
          );
        }
        return sortMusicEntries(
          [
            ?likedTracksPlaylist,
            ...?playlistsQuery.asData?.value.items,
          ]
              .map((e) => (weightedRatio(e.name, searchText.value), e))
              .sorted((a, b) => b.$1.compareTo(a.$1))
              .where((e) => e.$1 > 50)
              .map((e) => e.$2)
              .toList(),
          sortOrder.value,
          (e) => e.name,
        );
      },
      [playlistsQuery, searchText.value, sortOrder.value],
    );

    final controller = useScrollController();

    if (playlistsQuery.error
        case MetadataPluginException(
          errorCode: MetadataPluginErrorCode.noDefaultMetadataPlugin,
          message: _,
        )) {
      return const Center(child: NoDefaultMetadataPlugin());
    }

    if (authenticated.asData?.value != true) {
      return const AnonymousFallback();
    }

    if (playlistsQuery.hasError) {
      return ErrorBox(
        error: playlistsQuery.error!,
        onRetry: () {
          ref.invalidate(metadataPluginSavedPlaylistsProvider);
        },
      );
    }

    return RefreshIndicator.adaptive(
      onRefresh: () async {
        ref.invalidate(metadataPluginSavedPlaylistsProvider);
      },
      child: MusicPageScaffold(
        title: context.l10n.playlists,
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
        searchHint: context.l10n.filter_playlists,
        onSearchChanged: (value) => searchText.value = value,
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 10)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            sliver: PlaybuttonView(
              leading: const Expanded(
                child: Row(
                  children: [
                    PlaylistCreateDialogButton(),
                  ],
                ),
              ),
              controller: controller,
              hasMore: playlistsQuery.asData?.value.hasMore == true,
              isLoading: playlistsQuery.isLoading,
              onRequestMore: playlistsQueryNotifier.fetchMore,
              itemCount: playlists.length,
              gridItemBuilder: (context, index) {
                return PlaylistCard(playlists[index]);
              },
              listItemBuilder: (context, index) {
                return PlaylistCard.tile(playlists[index]);
              },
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
