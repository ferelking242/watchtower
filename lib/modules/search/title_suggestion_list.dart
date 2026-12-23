import 'package:flutter/material.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/search/title_suggestions.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/tv/tv_focus_ring.dart';

/// Suggestion list shared by every search surface.
///
/// YouTube-style: while typing it lists title completions with the typed
/// prefix in strong white and the rest dimmed; with an empty field it lists the
/// recent searches, then a few titles from the library. Only works are ever
/// listed (see [TitleSuggestions]).
class TitleSuggestionList extends StatelessWidget {
  const TitleSuggestionList({
    super.key,
    required this.suggestions,
    required this.typed,
    required this.onPick,
    this.heading,
    this.dense = false,
    this.maxHeight,
    this.trailingOf,
  });

  final List<TitleSuggestion> suggestions;
  final String typed;
  final ValueChanged<String> onPick;

  /// Overrides the built-in heading ("history" / "suggestions").
  final String? heading;

  /// Compact rows, for a dropdown under a search field.
  final bool dense;

  /// Caps the list height; the list scrolls past it.
  final double? maxHeight;

  /// Optional right-hand caption, e.g. the content type and language of the
  /// catalogue entry a completion points at.
  final String? Function(TitleSuggestion suggestion)? trailingOf;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final prefix = typed.trim();
    final title = heading ??
        (prefix.isEmpty
            ? l10n.history.toUpperCase()
            : l10n.marketplace_search_suggestions.toUpperCase());

    final list = suggestions.isEmpty
        ? Padding(
            padding: EdgeInsets.fromLTRB(dense ? 12 : 20, 8, dense ? 12 : 20, 8),
            child: Text(
              l10n.media_suggestions_here,
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: .5),
              ),
            ),
          )
        : ListView.builder(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(dense ? 6 : 12, 0, dense ? 6 : 12, 8),
            itemCount: suggestions.length,
            itemBuilder: (context, index) => _TitleSuggestionRow(
              suggestion: suggestions[index],
              prefix: prefix,
              dense: dense,
              trailing: trailingOf?.call(suggestions[index]),
              onTap: () => onPick(suggestions[index].title),
            ),
          );

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!dense)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
                color: cs.onSurface.withValues(alpha: .45),
              ),
            ),
          ),
        if (maxHeight == null) list else Flexible(child: list),
      ],
    );

    return maxHeight == null ? body : ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight!),
      child: body,
    );
  }
}

class _TitleSuggestionRow extends StatefulWidget {
  const _TitleSuggestionRow({
    required this.suggestion,
    required this.prefix,
    required this.onTap,
    this.dense = false,
    this.trailing,
  });

  final TitleSuggestion suggestion;
  final String prefix;
  final String? trailing;
  final VoidCallback onTap;
  final bool dense;

  @override
  State<_TitleSuggestionRow> createState() => _TitleSuggestionRowState();
}

class _TitleSuggestionRowState extends State<_TitleSuggestionRow> {
  bool _focused = false;

  /// Splits the title so the typed prefix reads as the strong half.
  TextSpan _label(ColorScheme cs) {
    final title = widget.suggestion.title;
    final prefix = widget.prefix;
    final fontSize = widget.dense ? 14.0 : 15.0;
    final strong = TextStyle(
      color: cs.onSurface,
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
    );
    final dim = TextStyle(
      color: cs.onSurface.withValues(alpha: .62),
      fontSize: fontSize,
      fontWeight: FontWeight.w500,
    );
    if (prefix.isEmpty ||
        !title.toLowerCase().startsWith(prefix.toLowerCase())) {
      return TextSpan(text: title, style: strong);
    }
    return TextSpan(
      children: [
        TextSpan(text: title.substring(0, prefix.length), style: strong),
        TextSpan(text: title.substring(prefix.length), style: dim),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Semantics(
        button: true,
        label: widget.suggestion.title,
        child: InkWell(
          onTap: widget.onTap,
          focusColor: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          onFocusChange: (focused) {
            if (mounted && focused != _focused) {
              setState(() => _focused = focused);
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: EdgeInsets.symmetric(
              horizontal: widget.dense ? 10 : 12,
              vertical: widget.dense ? 8 : 10,
            ),
            decoration: BoxDecoration(
              color: _focused
                  ? kTvFocusGold.withValues(alpha: .18)
                  : Colors.transparent,
              border: Border.all(
                color: _focused ? kTvFocusGold : Colors.transparent,
                width: _focused ? 2 : 0,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  widget.suggestion.fromHistory
                      ? Broken.clock
                      : Broken.search_normal_1,
                  size: widget.dense ? 15 : 17,
                  color: cs.onSurface.withValues(alpha: .5),
                ),
                SizedBox(width: widget.dense ? 10 : 12),
                Expanded(child: Text.rich(_label(cs), maxLines: 1)),
                if (widget.trailing != null) ...[
                  const SizedBox(width: 10),
                  Text(
                    widget.trailing!,
                    style: TextStyle(
                      fontSize: widget.dense ? 10 : 10.5,
                      color: cs.onSurface.withValues(alpha: .45),
                    ),
                  ),
                ],
                if (_focused)
                  Icon(Broken.arrow_right_2, size: 16, color: kTvFocusGold),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
