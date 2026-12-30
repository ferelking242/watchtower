import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

/// Width of the rail, straight from Seanime's `sidebar-slim` layout (`w-20`).
const double kSeanimeRailWidth = 80;

/// One entry of the [SeanimeSidebar].
class SeanimeSidebarItem {
  const SeanimeSidebarItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.activeIcon,
    this.active = false,
    this.sectionLabel,
    this.badge,
    this.shortcut,
  });

  final IconData icon;
  final IconData? activeIcon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  /// Group heading. A new value starts a new block with its own separator.
  final String? sectionLabel;

  /// Count bubble on the icon, like Seanime's missing-episode counter.
  final Widget? badge;

  /// Remote shortcut for this entry, shown in the hover card (`3 · Manga`).
  final int? shortcut;
}

/// Seanime's left sidebar, rebuilt for Flutter.
///
/// Reference: `seanime-web/src/app/(main)/_features/navigation/main-sidebar.tsx`
/// with `components/ui/vertical-menu` and `components/ui/app-layout`.
///
/// The web build ships a fixed, icon-only rail: 80 px wide (`w-20`), 16 px
/// side padding (`px-4`), 40 px entries (`h-10`), 20 px icons (`size-5`), a
/// 4 px gap (`gap-1`), `rounded-2xl` corners and a muted icon that turns full
/// white on hover and on the current page, which also gets the `--subtle`
/// fill. Labels only exist in the hover card: `vertical-menu.tsx` wraps a
/// collapsed item in a `Tooltip` fed by `itemTooltipProps`, and Seanime's
/// `HoverCard` draws it as a small paper card with the name beside the icon.
/// [SeanimeSidebarEntry] paints that card on hover and on D-pad focus, because
/// a tooltip alone leaves a 10-foot screen with icons and nothing to read.
///
/// No surface: unless the user turns off `disableSidebarTransparency`,
/// `main-sidebar.tsx` adds `bg-transparent` and the page background shows
/// through, with a `border-transparent` edge. Painting a slab of our own is
/// what made the rail read as a black band next to a lighter page.
class SeanimeSidebar extends StatelessWidget {
  const SeanimeSidebar({
    super.key,
    required this.items,
    this.footerItems = const [],
    this.logo,
    this.width = kSeanimeRailWidth,
  });

  final List<SeanimeSidebarItem> items;
  final List<SeanimeSidebarItem> footerItems;
  final Widget? logo;
  final double width;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (logo != null)
            // `mb-4 p-4 pb-0` around the 40 px logo in main-sidebar.tsx.
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 16),
              child: Center(child: logo),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // A 1080p television is 540 dp tall and can list thirteen
                // titles, so the 40 px entry of the web build has to give: the
                // icons keep their 20 px and the row tightens until every
                // entry is on screen. A desktop window tall enough keeps
                // Seanime's exact metrics.
                final footer = footerItems.isEmpty ? 0.0 : 65.0;
                final free = constraints.maxHeight - footer - 12;
                final perEntry = items.isEmpty ? 40.0 : free / items.length;
                final compact = perEntry < 44;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  children: _withSeparators(
                    items,
                    cs,
                    entryHeight: compact
                        ? (perEntry - 2).clamp(24.0, 40.0)
                        : 40.0,
                    gap: compact ? 2.0 : 4.0,
                  ),
                );
              },
            ),
          ),
          if (footerItems.isNotEmpty)
            // `flex w-full gap-2 flex-col px-4 pb-2` in main-sidebar.tsx.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                children: _withSeparators(
                  footerItems,
                  cs,
                  separators: false,
                  gap: 8,
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _withSeparators(
    List<SeanimeSidebarItem> items,
    ColorScheme cs, {
    bool separators = true,
    double entryHeight = 40,
    double gap = 4,
  }) {
    final children = <Widget>[];
    String? previousSection;
    for (final item in items) {
      final startsSection =
          separators &&
          item.sectionLabel != null &&
          item.sectionLabel != previousSection;
      if (startsSection && previousSection != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Divider(
              height: 1,
              thickness: 1,
              color: cs.outlineVariant.withValues(alpha: .22),
            ),
          ),
        );
      }
      if (item.sectionLabel != null) previousSection = item.sectionLabel;
      children.add(
        SeanimeSidebarEntry(item: item, height: entryHeight, gap: gap),
      );
    }
    return children;
  }
}

/// One 40 px square of the rail: icon only, label in the hover card.
class SeanimeSidebarEntry extends StatefulWidget {
  const SeanimeSidebarEntry({
    super.key,
    required this.item,
    this.height = 40,
    this.gap = 4,
  });

  final SeanimeSidebarItem item;
  final double height;
  final double gap;

  @override
  State<SeanimeSidebarEntry> createState() => _SeanimeSidebarEntryState();
}

class _SeanimeSidebarEntryState extends State<SeanimeSidebarEntry> {
  bool _focused = false;
  bool _hovered = false;
  final _card = OverlayPortalController();
  final _link = LayerLink();

  bool get _showCard => _hovered || _focused;

  void _syncCard() {
    if (!mounted) return;
    if (_showCard && !_card.isShowing) {
      _card.show();
    } else if (!_showCard && _card.isShowing) {
      _card.hide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final item = widget.item;
    final highlighted = item.active || _focused;
    // `--muted` is rgba(255, 255, 255, .4) in the dark theme, `--foreground`
    // gray-200, and the current item fills with `--subtle` (6 % white).
    final muted = cs.onSurface.withValues(alpha: .40);
    final foreground = cs.onSurface.withValues(alpha: .88);

    return Padding(
      padding: EdgeInsets.only(bottom: widget.gap),
      child: Semantics(
        button: true,
        selected: item.active,
        label: item.label,
        child: OverlayPortal(
          controller: _card,
          overlayChildBuilder: (context) => _RailHoverCard(
            link: _link,
            icon: item.active && item.activeIcon != null
                ? item.activeIcon!
                : item.icon,
            label: item.label,
            shortcut: item.shortcut,
          ),
          child: CompositedTransformTarget(
            link: _link,
            child: MouseRegion(
            onEnter: (_) {
              setState(() => _hovered = true);
              _syncCard();
            },
            onExit: (_) {
              setState(() => _hovered = false);
              _syncCard();
            },
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
              onTap: item.onTap,
              focusColor: Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              onFocusChange: (focused) {
                if (mounted && focused != _focused) {
                  setState(() => _focused = focused);
                  _syncCard();
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                height: widget.height,
                decoration: BoxDecoration(
                  color: highlighted
                      ? cs.onSurface.withValues(alpha: .06)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // `group-hover:scale-[1.05] group-hover:-rotate-2`,
                        // the only motion in Seanime's rail.
                        AnimatedScale(
                          scale: _hovered ? 1.05 : 1,
                          duration: const Duration(milliseconds: 150),
                          child: AnimatedRotation(
                            turns: _hovered ? -2 / 360 : 0,
                            duration: const Duration(milliseconds: 150),
                            child: Icon(
                              item.active && item.activeIcon != null
                                  ? item.activeIcon
                                  : item.icon,
                              size: 20,
                              color: highlighted ? foreground : muted,
                            ),
                          ),
                        ),
                        if (item.badge != null)
                          Positioned(right: -7, top: -6, child: item.badge!),
                      ],
                    ),
                  ),
                ),
              ),
              ),
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Seanime's `HoverCard` for a collapsed menu item: a small paper card beside
/// the icon with the destination's name.
class _RailHoverCard extends StatelessWidget {
  const _RailHoverCard({
    required this.link,
    required this.icon,
    required this.label,
    this.shortcut,
  });

  final LayerLink link;
  final IconData icon;
  final String label;
  final int? shortcut;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return CompositedTransformFollower(
      link: link,
      targetAnchor: Alignment.centerRight,
      followerAnchor: Alignment.centerLeft,
      offset: const Offset(10, 0),
      child: IgnorePointer(
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              // `--paper` in globals.css: a shade above the page, one hairline.
              color: Color.alphaBlend(
                Colors.white.withValues(alpha: .05),
                cs.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cs.outlineVariant.withValues(alpha: .5)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .35),
                  blurRadius: 18,
                  spreadRadius: -2,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: cs.onSurface.withValues(alpha: .6)),
                const SizedBox(width: 8),
                if (shortcut != null) ...[
                  Text(
                    '$shortcut',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface.withValues(alpha: .45),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    ' · ',
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: .3),
                    ),
                  ),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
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

/// The small count bubble Seanime pins on a rail icon.
class SeanimeSidebarBadge extends StatelessWidget {
  const SeanimeSidebarBadge({super.key, required this.count, this.color});

  final int count;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: color ?? cs.error,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: Theme.of(context).scaffoldBackgroundColor,
          width: 1.5,
        ),
      ),
      child: Center(
        child: Text(
          count > 99 ? '99+' : '$count',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ),
    );
  }
}
