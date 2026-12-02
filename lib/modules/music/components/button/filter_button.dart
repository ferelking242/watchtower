import 'package:flutter/material.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';

/// Filter affordance shared by the hub's list pages.
///
/// Same shape as the filter button of the Watchtower library: a circular glyph
/// that fills with the accent colour once a filter actually narrows the list,
/// so "nothing matches because I filtered" is visible without reading the list.
class MusicFilterButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;
  final String? tooltip;

  const MusicFilterButton({
    super.key,
    required this.onTap,
    this.active = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: active
            ? cs.primary
            : cs.onSurface.withValues(alpha: isDark ? 0.08 : 0.06),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              Broken.filter,
              size: 20,
              color: active
                  ? cs.onPrimary
                  : cs.onSurface.withValues(alpha: isDark ? 0.60 : 0.55),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sort orders offered by the hub's list pages through [MusicFilterButton].
enum MusicSortOrder { server, az, za }

/// Applies [order] to a list of named entries without touching the source.
List<T> sortMusicEntries<T>(
  List<T> entries,
  MusicSortOrder order,
  String Function(T entry) name,
) {
  if (order == MusicSortOrder.server) return entries;
  final sorted = [...entries]
    ..sort((a, b) => name(a).toLowerCase().compareTo(name(b).toLowerCase()));
  return order == MusicSortOrder.az ? sorted : sorted.reversed.toList();
}

/// Bottom sheet behind [MusicFilterButton].
Future<void> showMusicSortSheet(
  BuildContext context, {
  required MusicSortOrder current,
  required ValueChanged<MusicSortOrder> onSelected,
  String? title,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final cs = Theme.of(sheetContext).colorScheme;
      final entries = <(MusicSortOrder, String, IconData)>[
        (MusicSortOrder.server, 'Par défaut', Broken.arrange_circle),
        (MusicSortOrder.az, 'Nom (A → Z)', Broken.sort),
        (MusicSortOrder.za, 'Nom (Z → A)', Broken.sort),
      ];
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                title ?? 'Trier',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final (order, label, icon) in entries)
              ListTile(
                dense: true,
                leading: Icon(
                  icon,
                  size: 20,
                  color: order == current ? cs.primary : cs.onSurfaceVariant,
                ),
                title: Text(
                  label,
                  style: TextStyle(
                    fontWeight:
                        order == current ? FontWeight.w700 : FontWeight.w500,
                    color: order == current ? cs.primary : null,
                  ),
                ),
                trailing: order == current
                    ? Icon(Broken.tick_circle, size: 18, color: cs.primary)
                    : null,
                onTap: () {
                  onSelected(order);
                  Navigator.of(sheetContext).pop();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}
