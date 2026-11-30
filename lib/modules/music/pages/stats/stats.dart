import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/modules/music/components/scaffold/music_page_scaffold.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/modules/stats/summary/summary.dart';
import 'package:watchtower/modules/music/modules/stats/top/top.dart';

class StatsPage extends HookConsumerWidget {
  static const name = "stats";

  const StatsPage({super.key});

  @override
  Widget build(BuildContext context, ref) {
    return MusicPageScaffold(
      title: context.l10n.stats,
      slivers: const [
        SliverToBoxAdapter(child: SizedBox(height: 4)),
        StatsPageSummarySection(),
        StatsPageTopSection(),
        SliverToBoxAdapter(
          child: SafeArea(child: SizedBox(height: 24)),
        ),
      ],
    );
  }
}
