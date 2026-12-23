import 'package:flutter/material.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/tv/tv_focus_ring.dart';

/// Minimal "Correction auto" switch of the television search bar.
///
/// Shared by the Discovery global search and the Marketplace search page: the
/// two pages show the same chrome, so they must not grow two copies of it.
class TvAutocorrectPill extends StatefulWidget {
  const TvAutocorrectPill({
    super.key,
    required this.active,
    required this.onChanged,
  });

  final bool active;
  final ValueChanged<bool> onChanged;

  @override
  State<TvAutocorrectPill> createState() => _TvAutocorrectPillState();
}

class _TvAutocorrectPillState extends State<TvAutocorrectPill> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Semantics(
        toggled: widget.active,
        button: true,
        child: InkWell(
          onTap: () => widget.onChanged(!widget.active),
          focusColor: Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          onFocusChange: (focused) {
            if (mounted && focused != _focused) {
              setState(() => _focused = focused);
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: cs.onSurface.withValues(alpha: .06),
              border: Border.all(
                color: _focused ? kTvFocusGold : cs.outlineVariant,
                width: _focused ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Broken.magicpen,
                  size: 15,
                  color: widget.active
                      ? cs.primary
                      : cs.onSurface.withValues(alpha: .45),
                ),
                const SizedBox(width: 7),
                Text(
                  l10n.browse_intelligent_search,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface.withValues(alpha: .8),
                  ),
                ),
                const SizedBox(width: 8),
                _PillIndicator(active: widget.active, cs: cs),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PillIndicator extends StatelessWidget {
  const _PillIndicator({required this.active, required this.cs});

  final bool active;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 26,
      height: 14,
      decoration: BoxDecoration(
        color: active
            ? cs.primary.withValues(alpha: .85)
            : cs.onSurface.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(7),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 150),
        alignment: active ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: cs.onPrimary,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}
