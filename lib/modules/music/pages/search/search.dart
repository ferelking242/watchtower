import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/tv/tv_search_entry.dart';
import 'package:watchtower/utils/tv.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/music/collections/riverpod_compat.dart';
import 'package:watchtower/modules/music/components/button/back_button.dart';
import 'package:watchtower/modules/music/components/fallbacks/error_box.dart';
import 'package:watchtower/modules/music/components/fallbacks/no_default_metadata_plugin.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/pages/search/search_landing.dart';
import 'package:watchtower/modules/music/pages/search/search_results.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/search/all.dart';
import 'package:watchtower/modules/music/services/kv_store/kv_store.dart';
import 'package:watchtower/modules/music/services/metadata/errors/exceptions.dart';

final searchTermStateProvider = StateProvider<String>((ref) {
  return "";
});

/// Music search, in the shape the rest of the app already uses for search:
/// one field in the header, suggestions while typing, then a single scrolling
/// list of results grouped by kind.
///
/// There is no type chip row any more: the results are all on one page, so a
/// chip that only hid two thirds of them was a step for nothing. Every entry
/// point (hub header, nav bar, discovery pills) lands here.
class SearchPage extends HookConsumerWidget {
  static const name = "search";
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context, ref) {
    final controller = useTextEditingController();
    final focusNode = useFocusNode();
    // The clear button, the landing, the header title and the suggestion list
    // all depend on the live text/focus, so both have to drive rebuilds.
    useListenable(controller);
    useListenable(focusNode);

    final searchTerm = ref.watch(searchTermStateProvider);
    final chipsSnapshot = ref.watch(metadataPluginSearchChipsProvider);

    useEffect(() {
      controller.text = searchTerm;
      return null;
    }, []);

    void submit(String value) {
      final trimmed = value.trim();
      ref.read(searchTermStateProvider.notifier).set(trimmed);
      focusNode.unfocus();
      if (trimmed.isEmpty) return;
      final recent = KVStoreService.recentSearches.where((e) => e != trimmed);
      KVStoreService.setRecentSearches(
        [trimmed, ...recent].take(12).toList(),
      );
    }

    void clear() {
      controller.clear();
      ref.read(searchTermStateProvider.notifier).set('');
      focusNode.requestFocus();
    }

    final cs = Theme.of(context).colorScheme;

    final editing = focusNode.hasFocus || controller.text.isNotEmpty;

    return SafeArea(
      bottom: false,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: Column(
          children: [
            if (!editing)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    context.l10n.search,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(editing ? 4 : 16, 6, 12, 8),
              child: Row(
                children: [
                  if (editing) const MusicBackButton(),
                  Expanded(
                    child: _SearchField(
                      controller: controller,
                      focusNode: focusNode,
                      onSubmitted: submit,
                      onClear: clear,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: chipsSnapshot.hasError &&
                      chipsSnapshot.error
                          is MetadataPluginException &&
                      (chipsSnapshot.error as MetadataPluginException)
                              .errorCode ==
                          MetadataPluginErrorCode.noDefaultMetadataPlugin
                  ? const NoDefaultMetadataPlugin()
                  : chipsSnapshot.hasError
                      ? ErrorBox(
                          error: chipsSnapshot.error!,
                          onRetry: () => ref.invalidate(
                            metadataPluginSearchChipsProvider,
                          ),
                        )
                      : AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: searchTerm.trim().isEmpty
                              ? SearchLanding(
                                  key: const ValueKey('landing'),
                                  onTermSelected: (term) {
                                    controller.text = term;
                                    submit(term);
                                  },
                                )
                              : SearchResultsList(
                                  key: ValueKey(searchTerm),
                                  query: controller.text,
                                  onSuggestionSelected: (term) {
                                    controller.text = term;
                                    submit(term);
                                  },
                                ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = isDark ? Colors.white : cs.surfaceContainerHighest;
    final foreground = isDark ? Colors.black87 : cs.onSurface;
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(
            Broken.search_normal_1,
            size: 20,
            color: foreground.withValues(alpha: 0.65),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: isTvUi(context)
                ? TvSearchEntry(
                    controller: controller,
                    focusNode: focusNode,
                    decorated: false,
                    padding: EdgeInsets.zero,
                    height: 48,
                    hint: context.l10n.search_tracks,
                    foregroundColor: foreground,
                    accentColor: cs.primary,
                    onSubmit: onSubmitted,
                  )
                : TextField(
                    controller: controller,
                    focusNode: focusNode,
                    onSubmitted: onSubmitted,
                    textInputAction: TextInputAction.search,
                    style: TextStyle(fontSize: 15.5, color: foreground),
                    cursorColor: foreground,
                    decoration: InputDecoration(
                      hintText: context.l10n.search_tracks,
                      hintStyle: TextStyle(
                        fontSize: 15.5,
                        color: foreground.withValues(alpha: 0.5),
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Broken.close_circle,
                size: 18,
                color: foreground.withValues(alpha: 0.55),
              ),
              onPressed: onClear,
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}
