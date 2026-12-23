import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/update.dart';
import 'package:watchtower/modules/home/widgets/home_header.dart'
    show Account3DButton, showAccountSheet;
import 'package:watchtower/modules/main_view/widgets/reotaku_menu_sheet.dart';
import 'package:watchtower/modules/main_view/widgets/watchtower_brand_mark.dart';
import 'package:watchtower/modules/updates/notifications_sheet.dart';
import 'package:watchtower/tv/tv_ten_foot.dart';

/// Shared top bar used by the library and the discovery hub.
class WatchtowerHeader extends ConsumerWidget {
  const WatchtowerHeader({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 18),
    this.leading,
    this.onSearch,
    this.accountOptions,
  });

  final EdgeInsetsGeometry padding;

  /// Optional back button (or any leading action) shown before the app mark.
  final Widget? leading;

  /// Replaces the menu button with a search button. Callers that already own a
  /// search field (Live TV) pass their focus handler here; the app menu stays
  /// reachable from the dock.
  final VoidCallback? onSearch;

  /// Extra rows appended to the shared account box. The Marketplace passes its
  /// own entries (installed extensions, catalogue preferences) so both pages
  /// open the same account surface instead of a private copy of it.
  final Widget? accountOptions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 6),
          ],
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.go('/Library'),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: WatchtowerBrandMark(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          WatchtowerTopBarIcon(
            icon: onSearch != null ? Broken.search_normal_1 : Broken.menu_1,
            iconSize: 24,
            onTap: onSearch ?? () => showReOtakuMenuSheet(context),
          ),
          const SizedBox(width: 6),
          const _NotificationBell(),
          const SizedBox(width: 6),
          Account3DButton(
            size: 42,
            onTap: () => showAccountSheet(
              context,
              marketplaceOptions: accountOptions,
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationBell extends StatelessWidget {
  const _NotificationBell();

  /// The bell is drawn before the database is guaranteed to be open (first
  /// frame, tests, headless hosts), so the stream is optional rather than a
  /// late field dereference that would take the whole header down.
  Stream<List<Update>>? _updates() {
    try {
      return isar.updates.where().watch(fireImmediately: true);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Update>>(
      stream: _updates(),
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        return WatchtowerTopBarIcon(
          icon: Broken.notification_1,
          iconSize: 24,
          badgeCount: count,
          onTap: () => showNotificationsSheet(context),
        );
      },
    );
  }
}

class WatchtowerTopBarIcon extends StatelessWidget {
  const WatchtowerTopBarIcon({
    super.key,
    required this.icon,
    required this.onTap,
    this.iconSize = 22,
    this.badgeCount = 0,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double iconSize;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final iconWidget = Icon(icon, size: iconSize, color: cs.primary);
    return TvTapRow(
      onTap: onTap,
      borderRadius: 20,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Center(
          child: badgeCount > 0
              ? Badge(
                  backgroundColor: cs.error,
                  textColor: cs.onError,
                  label: Text(
                    badgeCount > 99 ? '99+' : '$badgeCount',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: iconWidget,
                )
              : iconWidget,
        ),
      ),
    );
  }
}
