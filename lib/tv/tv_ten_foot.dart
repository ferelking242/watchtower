import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:watchtower/tv/tv_focus_guard.dart';
import 'package:watchtower/utils/tv.dart';

/// A [WidgetStateProperty] that paints nothing in any state, used to strip
/// Material's focus/press wash from the buttons on a television.
final WidgetStateProperty<Color?> _noOverlay =
    WidgetStateProperty.resolveWith((_) => Colors.transparent);

/// The app's own field border: a focused field on a television must not switch
/// to a blue outline that competes with the cursor.
InputBorder _accentFocusedBorder(InputBorder? base, Color color) {
  final side = BorderSide(color: color, width: 2);
  return switch (base) {
    final OutlineInputBorder border => border.copyWith(borderSide: side),
    final UnderlineInputBorder border => border.copyWith(borderSide: side),
    _ => OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: side,
    ),
  };
}

/// Ten-foot sizing for every surface that opens above a page.
///
/// Dialogs, modal sheets and popup menus are styled for a phone: a 14 pt body,
/// a panel hugging the screen edges and a bottom sheet pinned to the very
/// bottom. On a television the same widgets are unreadable from the sofa and
/// the sheet reads as a thin strip lost at the bottom of a 55-inch panel.
///
/// Rather than restyle 130 `showModalBottomSheet` call sites, the app wraps its
/// navigator in this widget: the theme reaches every dialog, sheet and menu the
/// app already opens, including the ones in third-party surfaces.
class TvTenFootTheme extends StatelessWidget {
  const TvTenFootTheme({super.key, required this.child});

  final Widget child;

  /// Panel widths used for the boxes, kept in one place so a dialog and a sheet
  /// opened from the same screen do not jump between two sizes.
  static const double dialogMaxWidth = 680;
  static const double sheetMaxWidth = 860;

  @override
  Widget build(BuildContext context) {
    if (!isTvUi(context)) return child;
    final base = Theme.of(context);
    final cs = base.colorScheme;
    final text = base.textTheme;

    return Theme(
      data: base.copyWith(
        // One cursor on a television: the accent `TvFocusRing`. Material's own
        // focus wash resolves to `colorScheme.primary` — Material blue — on
        // every button, icon button and ink well, so a focused control painted
        // both: a blue pill inside the accent ring. Both the theme-level washes
        // and the per-button overlays are silenced here; the ring is the only
        // focus affordance, and nothing on a ten-foot screen shows a ripple.
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
        textButtonTheme: TextButtonThemeData(
          style: ButtonStyle(overlayColor: _noOverlay),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: ButtonStyle(overlayColor: _noOverlay),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ButtonStyle(overlayColor: _noOverlay),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: ButtonStyle(overlayColor: _noOverlay),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: ButtonStyle(overlayColor: _noOverlay),
        ),
        menuButtonTheme: MenuButtonThemeData(
          style: ButtonStyle(overlayColor: _noOverlay),
        ),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(overlayColor: _noOverlay),
        ),
        checkboxTheme: base.checkboxTheme.copyWith(overlayColor: _noOverlay),
        radioTheme: base.radioTheme.copyWith(overlayColor: _noOverlay),
        inputDecorationTheme: base.inputDecorationTheme.copyWith(
          focusedBorder: _accentFocusedBorder(
            base.inputDecorationTheme.border,
            cs.primary,
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: cs.surfaceContainerHigh,
          surfaceTintColor: Colors.transparent,
          elevation: 14,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 48,
            vertical: 28,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          constraints: const BoxConstraints(
            minWidth: 420,
            maxWidth: dialogMaxWidth,
          ),
          titleTextStyle: text.headlineSmall?.copyWith(
            fontSize: 23,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          ),
          contentTextStyle: text.bodyLarge?.copyWith(
            fontSize: 17,
            height: 1.45,
            color: cs.onSurface,
          ),
        ),
        bottomSheetTheme: base.bottomSheetTheme.copyWith(
          backgroundColor: cs.surface,
          surfaceTintColor: Colors.transparent,
          showDragHandle: false,
          constraints: const BoxConstraints(maxWidth: sheetMaxWidth),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: cs.surfaceContainerHigh,
          surfaceTintColor: Colors.transparent,
          elevation: 12,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: text.bodyLarge?.copyWith(
            fontSize: 17,
            color: cs.onSurface,
          ),
        ),
        menuTheme: MenuThemeData(
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(cs.surfaceContainerHigh),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
        snackBarTheme: base.snackBarTheme.copyWith(
          contentTextStyle: text.bodyLarge?.copyWith(fontSize: 16),
        ),
        drawerTheme: base.drawerTheme.copyWith(
          width: 380,
          backgroundColor: cs.surface,
        ),
        dividerTheme: base.dividerTheme.copyWith(
          thickness: 1,
          color: cs.outlineVariant.withValues(alpha: 0.6),
        ),
        sliderTheme: base.sliderTheme.copyWith(
          trackHeight: 5,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
        ),
        switchTheme: base.switchTheme.copyWith(
          overlayColor: _noOverlay,
          materialTapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      child: child,
    );
  }
}

/// Puts the remote cursor inside a freshly opened box.
///
/// A sheet built from `GestureDetector` rows has nothing to focus, and a sheet
/// built from `InkWell` rows still starts with no cursor: the first arrow press
/// would otherwise be eaten before the user reaches the first row. This wraps
/// the content of a modal surface, and the first frame moves the cursor onto
/// its first actionable child.
class TvSheetFocus extends StatefulWidget {
  const TvSheetFocus({super.key, required this.child});

  final Widget child;

  @override
  State<TvSheetFocus> createState() => _TvSheetFocusState();
}

class _TvSheetFocusState extends State<TvSheetFocus> {
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'tv-sheet');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !isTvUi(context)) return;
      final current = FocusManager.instance.primaryFocus;
      if (current != null && current != _scope && _isInside(current)) return;
      TvFocusMover.focusFirstWithin(_scope);
    });
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  bool _isInside(FocusNode node) {
    for (FocusNode? n = node; n != null; n = n.parent) {
      if (n == _scope) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return FocusScope(node: _scope, child: widget.child);
  }
}

/// A tappable row that the D-pad can reach.
///
/// The shared boxes (account, notifications) were built from `GestureDetector`
/// rows, which are pointer-only: on a television nothing could be selected.
/// This keeps the same look — no ink splash unless a theme asks for one — and
/// gives the row a focus node, so the accent focus ring and the OK button work.
class TvTapRow extends StatefulWidget {
  const TvTapRow({
    super.key,
    required this.onTap,
    required this.child,
    this.borderRadius = 12,
    this.autofocus = false,
    this.semanticLabel,
  });

  final VoidCallback? onTap;
  final Widget child;
  final double borderRadius;
  final bool autofocus;
  final String? semanticLabel;

  @override
  State<TvTapRow> createState() => _TvTapRowState();
}

class _TvTapRowState extends State<TvTapRow> {
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        autofocus: widget.autofocus,
        enabled: widget.onTap != null,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        // The accent ring is painted once, by the app-level TvFocusRing. A second
        // border here made two cursors move together.
        // The ink surface needs a Material ancestor: these rows sit inside
        // shelves and overlays that do not always have one, and the missing
        // ancestor threw "Null check operator used on a null value" from
        // Material.of on every hover and tap (62 in one device report).
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            canRequestFocus: false,
            focusColor: Colors.transparent,
            hoverColor: Colors.transparent,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
