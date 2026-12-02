import 'package:flutter/material.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';

import 'package:watchtower/modules/more/settings/widgets/settings_subpage_scaffold.dart';
import 'package:watchtower/modules/music/components/button/back_button.dart';

/// Shell for the hub's secondary pages (playlists, local files, stats…).
///
/// It reuses the settings sub-page header — a floating back chevron, the title
/// on the page, then a bar that appears on scroll — so every page inside the
/// music module opens the same way and always has a way back. Back presses are
/// left to the module router, which takes priority over the app router and
/// therefore pops one music page instead of closing the hub.
class MusicPageScaffold extends StatelessWidget {
  final String title;
  final List<Widget> slivers;
  final Widget? body;
  final Widget? trailing;
  final PreferredSizeWidget? bottom;
  final Widget? floatingActionButton;
  final ScrollController? scrollController;
  final IconData headerActionIcon;
  final Widget? pageAction;
  final VoidCallback? onHeaderAction;
  final bool showSearch;
  final String? searchHint;
  final ValueChanged<String>? onSearchChanged;

  const MusicPageScaffold({
    super.key,
    required this.title,
    this.slivers = const [],
    this.body,
    this.trailing,
    this.bottom,
    this.floatingActionButton,
    this.scrollController,
    this.headerActionIcon = Broken.search_normal,
    this.pageAction,
    this.onHeaderAction,
    this.showSearch = false,
    this.searchHint,
    this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SettingsSubpageScaffold(
      title: title,
      leading: const MusicBackButton(),
      showSearch: showSearch,
      searchHint: searchHint,
      onSearchChanged: onSearchChanged,
      trailing: trailing,
      bottom: bottom,
      floatingActionButton: floatingActionButton,
      scrollController: scrollController,
      headerActionIcon: headerActionIcon,
      pageAction: pageAction,
      onHeaderAction: onHeaderAction,
      slivers: slivers,
      body: body,
    );
  }
}
