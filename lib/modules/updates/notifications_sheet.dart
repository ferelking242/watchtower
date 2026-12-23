import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/update.dart';
import 'package:watchtower/tv/tv_ten_foot.dart';
import 'package:watchtower/utils/isar_batch.dart';

/// RE:OTAKU-style notification centre, shown as a bottom sheet from the bell.
void showNotificationsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (_) => const _NotificationsSheet(),
  );
}

class _NotificationsSheet extends ConsumerStatefulWidget {
  const _NotificationsSheet();

  @override
  ConsumerState<_NotificationsSheet> createState() =>
      _NotificationsSheetState();
}

class _NotificationsSheetState extends ConsumerState<_NotificationsSheet> {
  static const _tabs = ['Tout', 'Épisodes', 'À venir', 'Annonces'];
  int _tab = 1;

  Future<void> _markAllRead() async {
    try {
      await isar.writeTxn(() => isar.updates.clear());
    } catch (_) {
      // The box also opens on the first frame and in tests, where the database
      // may not be open yet: an unread counter is not worth a crash.
    }
  }

  /// Same guard as the bell: the sheet can be opened before the database is
  /// open (first frame, headless host), so the stream degrades to empty.
  Stream<List<Update>> _watchUpdates() {
    try {
      return isar.updates
          .where()
          .sortByUpdatedAtDesc()
          .watch(fireImmediately: true);
    } catch (_) {
      return Stream.value(const <Update>[]);
    }
  }

  Stream<List<Update>> _watchAll() {
    try {
      return isar.updates.where().watch(fireImmediately: true);
    } catch (_) {
      return Stream.value(const <Update>[]);
    }
  }

  void _close() => Navigator.of(context).pop();

  void _go(String route) {
    _close();
    context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        height: maxHeight,
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: TvSheetFocus(
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.onSurface.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Notifications',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.7,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                      _RoundButton(
                        icon: Broken.filter,
                        onTap: () => _go('/settings'),
                      ),
                      const SizedBox(width: 10),
                      _RoundButton(
                        icon: Broken.close_circle,
                        onTap: _close,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        for (var i = 0; i < _tabs.length; i++)
                          Expanded(
                            child: TvTapRow(
                              borderRadius: 12,
                              onTap: () => setState(() => _tab = i),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _tab == i
                                      ? cs.primary
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  _tabs[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _tab == i
                                        ? cs.onPrimary
                                        : cs.onSurface.withValues(alpha: 0.62),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: StreamBuilder<List<Update>>(
                    stream: _watchUpdates(),
                    builder: (context, snapshot) {
                      final updates = snapshot.data ?? const <Update>[];
                      final showUpdates = _tab == 0 || _tab == 1;
                      if (!showUpdates || updates.isEmpty) {
                        return _EmptyNotifications(
                          icon: _tab == 2
                              ? Broken.calendar
                              : _tab == 3
                              ? Broken.notification
                              : Broken.notification,
                          title: _tab == 2
                              ? 'Rien à venir'
                              : _tab == 3
                              ? 'Aucune annonce'
                              : 'Vous êtes à jour',
                          subtitle: _tab == 2
                              ? 'Les prochains épisodes de vos séries apparaîtront ici.'
                              : _tab == 3
                              ? 'Les annonces de l’application apparaîtront ici.'
                              : 'Les nouveaux épisodes de vos séries apparaîtront ici.',
                        );
                      }
                      return _UpdatesList(updates: updates);
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: StreamBuilder<List<Update>>(
                    stream: _watchAll(),
                    builder: (context, snapshot) {
                      final hasUpdates = (snapshot.data ?? const []).isNotEmpty;
                      return TvTapRow(
                        borderRadius: 26,
                        onTap: hasUpdates ? _markAllRead : null,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: hasUpdates ? 1 : 0.45,
                          child: Container(
                            height: 52,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(26),
                            ),
                            child: Text(
                              'Tout marquer comme lu',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdatesList extends StatelessWidget {
  const _UpdatesList({required this.updates});

  final List<Update> updates;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mangas = loadMangasByIds(updates.map((e) => e.mangaId));
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      itemCount: updates.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final update = updates[index];
        final manga = mangas[update.mangaId];
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.14),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cs.primary.withValues(alpha: 0.16),
                ),
                child: Icon(
                  Broken.notification,
                  size: 19,
                  color: cs.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      manga?.name ?? 'Nouvel épisode',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      update.chapterName ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 30,
              color: cs.primary.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.4,
                color: cs.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TvTapRow(
      borderRadius: 22,
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: cs.surfaceContainerHigh,
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.2),
          ),
        ),
        child: Icon(icon, size: 20, color: cs.primary),
      ),
    );
  }
}
