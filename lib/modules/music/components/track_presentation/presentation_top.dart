import 'package:flutter/material.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:watchtower/modules/music/collections/music_icons.dart';
import 'package:watchtower/modules/music/components/heart_button/heart_button.dart';
import 'package:watchtower/modules/music/components/image/universal_image.dart';
import 'package:watchtower/modules/music/components/track_presentation/presentation_props.dart';
import 'package:watchtower/modules/music/components/track_presentation/use_action_callbacks.dart';
import 'package:watchtower/modules/music/components/track_presentation/use_is_user_playlist.dart';
import 'package:watchtower/modules/music/design/music_design.dart';
import 'package:watchtower/modules/music/design/music_motion.dart';
import 'package:watchtower/modules/music/extensions/constrains.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/hooks/utils/use_palette_color.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/modules/playlist/playlist_create_dialog.dart';

/// Collection header shared by playlists, albums, liked songs and folders.
///
/// Layout follows the reference app: cover on the left with a drop shadow, the
/// title on the right, then a meta line and one action row where the primary
/// play control is a solid disc and everything secondary is a pill or an icon.
/// The wash behind the block is sampled from the cover so long collections feel
/// like they belong to their artwork.
class TrackPresentationTopSection extends HookConsumerWidget {
  const TrackPresentationTopSection({super.key});

  @override
  Widget build(BuildContext context, ref) {
    final mediaQuery = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final options = TrackPresentationOptions.of(context);
    final isUserPlaylist = useIsUserPlaylist(ref, options.collectionId);
    final palette = usePaletteGenerator(options.image);

    final imageDimension = mediaQuery.mdAndUp ? 208.0 : 132.0;

    final (:isLoading, :isActive, :onPlay, :onShuffle, :onAddToQueue) =
        useActionCallbacks(ref);

    final playButton = PressableScale(
      onTap: (!isLoading && !isActive) ? onPlay : null,
      child: Container(
        height: MusicSizes.playButton - 8,
        width: MusicSizes.playButton - 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: MusicColors.accent,
          boxShadow: [
            BoxShadow(
              color: MusicColors.accent.withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Center(
          child: isLoading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.black,
                  ),
                )
              : Icon(
                  isActive ? MusicIcons.pause : MusicIcons.play,
                  size: 26,
                  color: Colors.black,
                ),
        ),
      ),
    );

    final secondaryActions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(MusicIcons.shuffle),
          iconSize: 22,
          tooltip: context.l10n.shuffle,
          onPressed: (!isLoading && !isActive) ? onShuffle : null,
        ),
        MusicPill(
          icon: MusicIcons.add,
          label: context.l10n.queue,
          onTap: (!isLoading && !isActive) ? onAddToQueue : null,
        ),
        const SizedBox(width: MusicSpace.xs),
        if (isUserPlaylist)
          IconButton(
            iconSize: 20.0,
            icon: const Icon(MusicIcons.edit),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) {
                  return PlaylistCreateDialog(
                    playlistId: options.collectionId,
                    trackIds: options.tracks.map((e) => e.id).toList(),
                  );
                },
              );
            },
          ),
        if (options.shareUrl != null)
          IconButton(
            icon: const Icon(MusicIcons.share),
            iconSize: 20.0,
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: options.shareUrl!),
              );

              if (!context.mounted) return;

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    context.l10n
                        .copied_shareurl_to_clipboard(options.shareUrl!),
                  ),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
        if (options.onHeart != null)
          HeartButton(
            isLiked: options.isLiked,
            tooltip: options.isLiked
                ? context.l10n.remove_from_favorites
                : context.l10n.save_as_favorite,
            size: 20.0,
            onPressed: options.onHeart,
          ),
      ],
    );

    final title = AutoSizeText(
      options.title,
      maxLines: 3,
      minFontSize: 18,
      overflow: TextOverflow.ellipsis,
      style: MusicType.display.copyWith(
        fontSize: mediaQuery.mdAndUp ? 34 : 26,
        color: scheme.onSurface,
      ),
    );

    final meta = Row(
      children: [
        if (options.owner != null) ...[
          if (options.ownerImage != null)
            CircleAvatar(
              foregroundImage:
                  UniversalImage.imageProvider(options.ownerImage!),
              radius: 10,
            )
          else
            Icon(
              MusicIcons.user,
              size: MusicSizes.iconSmall,
              color: scheme.onSurfaceVariant,
            ),
          const SizedBox(width: MusicSpace.sm),
          Flexible(
            child: Text(
              options.owner!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MusicType.label.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: MusicSpace.sm),
        ],
        Text(
          '•',
          style: MusicType.label.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(width: MusicSpace.sm),
        Text(
          '${options.tracks.length}',
          style: MusicType.label.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );

    final cover = Container(
      height: imageDimension,
      width: imageDimension,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MusicRadius.artwork),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.38),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(MusicRadius.artwork),
        child: UniversalImage(
          path: options.image,
          placeholder: placeholderUrlMap[ImagePlaceholder.collection],
          fit: BoxFit.cover,
        ),
      ),
    );

    final wide = mediaQuery.mdAndUp;

    return SliverMainAxisGroup(
      slivers: [
        if (wide) const SliverToBoxAdapter(child: SizedBox(height: MusicSpace.lg)),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: MusicSpace.sm),
          sliver: SliverList.list(
            children: [
              Container(
                padding: EdgeInsets.all(wide ? MusicSpace.xl : MusicSpace.lg),
                decoration: BoxDecoration(
                  gradient: MusicGradient.vertical(
                    palette,
                    base: theme.scaffoldBackgroundColor,
                    strength: 0.6,
                  ),
                  borderRadius: BorderRadius.circular(MusicRadius.card),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          cover,
                          const SizedBox(width: MusicSpace.xl),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                title,
                                if (options.description != null) ...[
                                  const SizedBox(height: MusicSpace.sm),
                                  Text(
                                    options.description!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: MusicType.body.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: MusicSpace.md),
                                meta,
                                const SizedBox(height: MusicSpace.lg),
                                Wrap(
                                  spacing: MusicSpace.md,
                                  runSpacing: MusicSpace.sm,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [playButton, secondaryActions],
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          cover,
                          const SizedBox(width: MusicSpace.lg),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                title,
                                const SizedBox(height: MusicSpace.sm),
                                meta,
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: MusicSpace.lg),
                      Row(
                        children: [
                          playButton,
                          const SizedBox(width: MusicSpace.md),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: secondaryActions,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
