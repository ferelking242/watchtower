import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/search/tv_search_keyboard.dart';
import 'package:watchtower/tv/tv_focus_ring.dart';

/// A television search field that behaves like a button until the user presses
/// OK.
///
/// A real [TextField] owns the D-pad once focused: the arrow keys move the
/// caret instead of the ten-foot cursor, and the viewer can no longer reach the
/// results or leave the screen. This widget keeps the field out of the focus
/// tree and opens [TvSearchKeyboard] in a dialog on activation, so:
///  - D-pad traversal always works while browsing;
///  - typing starts only after an explicit OK;
///  - Back closes the keyboard and returns focus to the field.
class TvSearchEntry extends StatefulWidget {
  const TvSearchEntry({
    required this.controller,
    required this.hint,
    this.focusNode,
    this.autofocus = false,
    this.onChanged,
    this.onSubmit,
    this.onActivate,
    this.foregroundColor,
    this.outlineColor,
    this.accentColor,
    this.height = 46,
    this.borderRadius = 14,
    this.decorated = true,
    this.autocorrect = false,
    this.completion,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
    super.key,
  });

  final TextEditingController controller;
  final String hint;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmit;

  /// Replaces the built-in keyboard dialog. The global search uses this to
  /// drive the keypad that already lives beside its results.
  final VoidCallback? onActivate;

  final Color? foregroundColor;
  final Color? outlineColor;
  final Color? accentColor;
  final double height;
  final double borderRadius;

  /// False when the caller already draws the field's background and border.
  final bool decorated;

  final bool autocorrect;
  final String? Function(String text)? completion;
  final EdgeInsetsGeometry padding;

  @override
  State<TvSearchEntry> createState() => _TvSearchEntryState();
}

class _TvSearchEntryState extends State<TvSearchEntry> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  late final bool _ownsFocus = widget.focusNode == null;

  TextEditingController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant TvSearchEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    if (_ownsFocus) _focus.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (!mounted) return;
    setState(() {});
    widget.onChanged?.call(_controller.text);
  }

  void _activate() {
    final custom = widget.onActivate;
    if (custom != null) {
      custom();
      return;
    }
    _openKeyboard();
  }

  Future<void> _openKeyboard() async {
    final value = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => _TvSearchDialog(
        controller: _controller,
        autocorrect: widget.autocorrect,
        completion: widget.completion,
      ),
    );
    if (!mounted) return;
    _focus.requestFocus();
    if (value != null) widget.onSubmit?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final foreground = widget.foregroundColor ?? cs.onSurface;
    final accent = widget.accentColor ?? cs.primary;
    final outline =
        widget.outlineColor ?? cs.outlineVariant.withValues(alpha: 0.55);
    final shown = _controller.text.trim().isEmpty
        ? widget.hint
        : _controller.text;
    final isHint = _controller.text.trim().isEmpty;

    return Semantics(
      button: true,
      label: widget.hint,
      child: FocusableActionDetector(
        focusNode: _focus,
        autofocus: widget.autofocus,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _activate,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: widget.height,
            padding: widget.padding,
            decoration: widget.decorated
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.borderRadius),
                    border: Border.all(color: outline),
                  )
                : null,
            child: Row(
              children: [
                Icon(
                  Broken.search_normal,
                  size: 18,
                  color: foreground.withValues(alpha: 0.65),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    shown,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isHint
                          ? foreground.withValues(alpha: 0.5)
                          : foreground,
                      fontSize: 14.5,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.keyboard_rounded,
                  size: 18,
                  color: accent.withValues(alpha: 0.55),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The remote-driven keyboard, hosted in a centred dialog so it also fits the
/// 640×360 dp panel of a 720p Android TV.
class _TvSearchDialog extends StatelessWidget {
  const _TvSearchDialog({
    required this.controller,
    required this.autocorrect,
    this.completion,
  });

  final TextEditingController controller;
  final bool autocorrect;
  final String? Function(String text)? completion;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 780,
          maxHeight: (size.height - 20).clamp(240.0, 620.0).toDouble(),
        ),
        child: Material(
          color: cs.surface,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Broken.search_normal, size: 20, color: cs.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        localizations.searchFieldLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: localizations.closeButtonTooltip,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: TvFocusTextEntry(
                      child: TvSearchKeyboard(
                        controller: controller,
                        autofocus: true,
                        autocorrect: autocorrect,
                        completion: completion,
                        onSubmit: () =>
                            Navigator.of(context).pop(controller.text),
                        onClose: () => Navigator.of(context).pop(),
                      ),
                    ),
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
