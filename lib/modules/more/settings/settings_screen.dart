// Settings hub. The search spans every settings page through
// `kSettingsSearchIndex`, so a query such as "don't kill" finds the entry in
// Advanced even while the General page is open.
//
// A television or a desktop gets `SettingsDockScreen` instead: categories on a
// left dock, the chosen page beside them.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';

import 'package:watchtower/modules/more/settings/settings_dock_screen.dart';
import 'package:watchtower/modules/more/settings/settings_hub_items.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_subpage_scaffold.dart';
import 'package:watchtower/modules/more/widgets/list_tile_widget.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/tv.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final items = buildSettingsHubItems(context);

    // A 10-foot screen shows the map and the page together; a phone shows one
    // list and pushes a page, because a dock would eat half the width.
    if (isDesktopOrTv(context)) {
      return SettingsDockScreen(items: items);
    }

    return SettingsSubpageScaffold(
      title: l10n.settings,
      leading: IconButton(
        icon: const Icon(Broken.arrow_left_2),
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        onPressed: () {
          // /settings is a top-level shell route: popping it would empty the
          // stack and let the platform back handler close the app. Always go
          // back to the home tab instead.
          context.go('/WatchtowerHome');
        },
      ),
      slivers: [
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final item = items[index];
              return ListTileWidget(
                title: item.title,
                subtitle: item.subtitle,
                icon: item.icon,
                onTap: () => context.push(item.route),
              );
            },
            childCount: items.length,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}
