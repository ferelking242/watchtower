import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/tv/tv_search_entry.dart';
import 'package:watchtower/utils/tv.dart';

/// Redesigned animated search field used inside [LibraryAppBar].
///
/// Changes vs old version:
/// - [StatefulWidget] with [FocusNode] for focus animation (border glow + color).
/// - Broken icons: [Broken.arrow_left_2] back, [Broken.close_circle] clear,
///   [Broken.filter] filter (optional).
/// - Better theme integration, rounded corners, improved padding.
/// - Optional [filterButton] widget shown at the right end (filter overlay trigger).
class SeachFormTextField extends StatefulWidget {
  final Function(String)? onChanged;
  final VoidCallback onPressed;
  final VoidCallback onSuffixPressed;
  final TextEditingController controller;
  final Function(String)? onFieldSubmitted;
  final bool autofocus;

  /// Optional widget shown at the right of the field (e.g. [AdaptiveOverlayMenuButton]).
  /// When null no filter icon is shown.
  final Widget? filterButton;

  /// Optional externally owned focus node. Callers that reopen the field from
  /// outside (the Marketplace search page does) need to be able to focus it
  /// again, which a private node cannot offer. The field only disposes the node
  /// it created itself.
  final FocusNode? focusNode;

  /// Placeholder text. Defaults to the generic "Search" label.
  final String? hint;

  const SeachFormTextField({
    super.key,
    required this.onChanged,
    required this.onPressed,
    required this.controller,
    this.onFieldSubmitted,
    required this.onSuffixPressed,
    this.autofocus = true,
    this.filterButton,
    this.focusNode,
    this.hint,
  });

  @override
  State<SeachFormTextField> createState() => _SeachFormTextFieldState();
}

class _SeachFormTextFieldState extends State<SeachFormTextField>
    with SingleTickerProviderStateMixin {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  late final AnimationController _ctrl;
  late final Animation<double> _focusAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _focusAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _focus.addListener(_handleFocusChange);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  /// Animates the field in and out of focus.
  ///
  /// Guarded by [State.mounted]: an externally provided [FocusNode] outlives
  /// this widget, so its listener kept firing after dispose and
  /// `AnimationController.forward()` threw on the disposed ticker
  /// ("Null check operator used on a null value", reported from the library
  /// search field on every focus change after leaving the page).
  void _handleFocusChange() {
    if (!mounted) return;
    if (_focus.hasFocus) {
      _ctrl.forward();
    } else {
      _ctrl.reverse();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_handleFocusChange);
    if (widget.focusNode == null) _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final focused = _focus.hasFocus;
    final isTv = isTvUi(context);

    // The field must not assume its parent is a `Flex`: call sites put it in
    // `AppBar.actions` (a min-size Row), inside `AppBar.title`, and inside
    // `Padding` wrappers. The previous internal `Flexible` threw
    // "Incorrect use of ParentDataWidget" as soon as the direct parent was not
    // a Flex (e.g. the Padding on the History/Updates app bars), and the
    // resulting unbounded RenderFlex overflow rendered as the grey square.
    // Sizing off the incoming constraints instead keeps every call site safe.
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final width = maxWidth.isFinite
            ? maxWidth
            : (MediaQuery.sizeOf(context).width - 140).clamp(160.0, 360.0);
        return SizedBox(
          width: width,
          child: AnimatedBuilder(
            animation: _focusAnim,
            builder: (context, child) {
              final t = _focusAnim.value;
              // Neutral focus ring: the previous primary-tinted glow read as an
              // unwanted blue halo around the field, so we only shift the fill
              // and outline instead.
              final borderColor = Color.lerp(
                cs.outline.withValues(alpha: isDark ? 0.10 : 0.14),
                cs.onSurface.withValues(alpha: 0.28),
                t,
              )!;
              final fillColor = isDark
                  ? Colors.white.withValues(alpha: 0.06 + t * 0.08)
                  : Color.lerp(cs.surfaceContainerHigh, cs.surface, t * 0.5)!;

              return AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 44,
                decoration: BoxDecoration(
                  color: fillColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor, width: 1.2),
                ),
                child: Row(
                  children: [
                    // ── Back arrow ──────────────────────────────────────────
                    GestureDetector(
                      onTap: widget.onPressed,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(
                          Broken.arrow_left_2,
                          size: 20,
                          color: cs.onSurface.withValues(
                            alpha: focused ? 0.7 : 0.55,
                          ),
                        ),
                      ),
                    ),

                    // ── Text field ──────────────────────────────────────────
                    Expanded(
                      child: isTv
                          ? TvSearchEntry(
                              controller: widget.controller,
                              focusNode: _focus,
                              // The surrounding bar already draws the fill and
                              // outline; the entry only supplies the ten-foot
                              // focus target and the keyboard dialog.
                              decorated: false,
                              padding: EdgeInsets.zero,
                              height: 44,
                              autofocus: widget.autofocus,
                              hint: widget.hint ?? l10n.search,
                              foregroundColor: cs.onSurface,
                              accentColor: cs.primary,
                              onChanged: widget.onChanged,
                              onSubmit: widget.onFieldSubmitted,
                            )
                          : TextFormField(
                              focusNode: _focus,
                              autofocus: widget.autofocus,
                              controller: widget.controller,
                              keyboardType: TextInputType.text,
                              style: TextStyle(
                                color: cs.onSurface,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w400,
                              ),
                              onChanged: (v) {
                                widget.onChanged?.call(v);
                                setState(() {});
                              },
                              onFieldSubmitted: widget.onFieldSubmitted,
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: widget.hint ?? l10n.search,
                                hintStyle: TextStyle(
                                  color: cs.onSurface.withValues(alpha: 0.38),
                                  fontSize: 14.5,
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                              ),
                            ),
                    ),

                    // ── Clear button ────────────────────────────────────────
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 120),
                      opacity: widget.controller.text.isNotEmpty ? 1.0 : 0.0,
                      child: GestureDetector(
                        onTap: () {
                          widget.onSuffixPressed();
                          setState(() {});
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(
                            Broken.close_circle,
                            size: 18,
                            color: cs.onSurface.withValues(alpha: 0.40),
                          ),
                        ),
                      ),
                    ),

                    // ── Optional filter button ──────────────────────────────
                    if (widget.filterButton != null) ...[
                      widget.filterButton!,
                      const SizedBox(width: 6),
                    ],

                    // Padding when no filter button
                    if (widget.filterButton == null) const SizedBox(width: 4),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}
