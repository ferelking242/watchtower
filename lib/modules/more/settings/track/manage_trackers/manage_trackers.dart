import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/track_preference.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_subpage_scaffold.dart';
import 'package:watchtower/modules/widgets/gridview_widget.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';

class ManageTrackersScreen extends ConsumerWidget {
  const ManageTrackersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SettingsSubpageScaffold(
      title: context.l10n.manage_trackers,
      body: StreamBuilder(
        stream: isar.trackPreferences.filter().syncIdIsNotNull().watch(
          fireImmediately: true,
        ),
        builder: (context, snapshot) {
          final trackPreferences = snapshot.data ?? const <TrackPreference>[];
          if (trackPreferences.isEmpty) {
            return const _NoTrackerConnected();
          }
          return GridViewWidget(
            childAspectRatio: 0.69,
            itemCount: trackPreferences.length,
            itemBuilder: (context, index) {
              final trackerPref = trackPreferences[index];
              return Padding(
                padding: const EdgeInsets.all(8.0),
                child: MaterialButton(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  onPressed: () {
                    context.push('/trackingDetail', extra: trackerPref);
                  },
                  child: Column(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Container(
                            decoration: BoxDecoration(
                              color: trackerPref.syncId == -1
                                  ? Colors.grey
                                  : trackInfos(trackerPref.syncId!).$3,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: trackerPref.syncId == -1
                                ? SizedBox(
                                    width: context.width(1),
                                    child: const Icon(
                                      Broken.book_square,
                                      size: 60,
                                    ),
                                  )
                                : Image.asset(
                                    trackInfos(trackerPref.syncId!).$1,
                                  ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          trackerPref.syncId == -1
                              ? 'Local'
                              : trackInfos(trackerPref.syncId!).$2,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 19,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Nothing is connected yet: instead of a blank page, point the user at the
/// service list where each tracker can be logged in.
class _NoTrackerConnected extends StatelessWidget {
  const _NoTrackerConnected();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Broken.book_square, size: 56, color: context.secondaryColor),
            const SizedBox(height: 16),
            Text(
              l10n.tracking_no_service,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: context.secondaryColor),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => context.push('/track'),
              icon: const Icon(Broken.add),
              label: Text(l10n.tracking_connect_service),
            ),
          ],
        ),
      ),
    );
  }
}
