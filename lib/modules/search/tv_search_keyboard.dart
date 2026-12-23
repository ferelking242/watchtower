import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:watchtower/tv/tv_focus_ring.dart';

/// Letter sets of the numeric keypad used by old phones.
///
/// 2–6 and 8 carry three letters, 7 and 9 carry four. This mapping is only
/// used for the physical 1–9 keys of a TV remote: the on-screen keyboard stays
/// a YouTube-TV-style letter grid.
const Map<String, String> kTvT9Letters = {
  '1': '.,?!',
  '2': 'ABC',
  '3': 'DEF',
  '4': 'GHI',
  '5': 'JKL',
  '6': 'MNO',
  '7': 'PQRS',
  '8': 'TUV',
  '9': 'WXYZ',
};

/// Accented forms offered above the keyboard for the focused letter.
const Map<String, List<String>> kTvLetterVariants = {
  'A': ['à', 'á', 'â', 'ä', 'ã', 'å', 'ā', 'æ'],
  'C': ['ç', 'ć', 'č'],
  'D': ['ď'],
  'E': ['é', 'è', 'ê', 'ë', 'ē', 'ė', 'ę'],
  'G': ['ğ'],
  'I': ['í', 'ì', 'î', 'ï', 'ī', 'į'],
  'L': ['ł'],
  'N': ['ñ', 'ń'],
  'O': ['ó', 'ò', 'ô', 'ö', 'õ', 'ø', 'ō', 'œ'],
  'R': ['ř'],
  'S': ['ś', 'š', 'ş', 'ß'],
  'T': ['ť'],
  'U': ['ú', 'ù', 'û', 'ü', 'ū'],
  'Y': ['ý', 'ÿ'],
  'Z': ['ź', 'ż', 'ž'],
};

@visibleForTesting
String tvT9LettersForDigit(String digit) => kTvT9Letters[digit] ?? '';

@visibleForTesting
List<String> tvLetterVariants(String letter) =>
    kTvLetterVariants[letter] ?? const <String>[];

/// On-screen search keyboard for Android TV.
///
/// Mirrors YouTube TV: a letter grid, a backspace key at the end of the first
/// row, and SPACE / CLEAR / SEARCH underneath. When a letter is focused its
/// accented forms are shown in a strip above the grid (E → é è ê ë …).
///
/// The numeric 1–9 remote keys keep the old phone behaviour: 2 cycles A, B, C,
/// 7 and 9 cycle through four letters. That is the only place T9 is used.
class TvSearchKeyboard extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback onSubmit;
  final bool autofocus;

  /// Closes the keyboard without submitting (Back / "Fermer"). Null on
  /// surfaces where the keyboard is always visible and the app bar owns the
  /// toggle.
  final VoidCallback? onClose;

  /// Draws the keyboard as the right-hand panel of a two-pane TV search
  /// screen instead of a full-width strip under the results.
  final bool sidePanel;

  /// When on, SPACE accepts the best title completion instead of inserting a
  /// blank: typing "naruto shipp" then space yields "Naruto Shippuden ".
  final bool autocorrect;

  /// Completion offered for the current text, or null when there is none.
  final String? Function(String text)? completion;

  const TvSearchKeyboard({
    super.key,
    required this.controller,
    required this.onSubmit,
    this.autofocus = true,
    this.sidePanel = false,
    this.autocorrect = false,
    this.completion,
    this.onClose,
  });

  @override
  State<TvSearchKeyboard> createState() => _TvSearchKeyboardState();
}

class _TvSearchKeyboardState extends State<TvSearchKeyboard> {
  static const _rows = <List<String>>[
    ['A', 'B', 'C', 'D', 'E', 'F', 'G'],
    ['H', 'I', 'J', 'K', 'L', 'M', 'N'],
    ['O', 'P', 'Q', 'R', 'S', 'T', 'U'],
    ['V', 'W', 'X', 'Y', 'Z', '-', "'"],
  ];

  String? _focusedLetter;

  /// Multi-tap state for the physical numeric keys.
  String? _lastDigit;
  int _cycle = 0;
  DateTime? _lastPress;
  int? _replaceStart;
  Timer? _commitTimer;

  final _keyboardFocus = FocusNode(debugLabel: 'tv-search-keyboard');

  TextEditingController get _controller => widget.controller;

  @override
  void dispose() {
    _commitTimer?.cancel();
    _keyboardFocus.dispose();
    super.dispose();
  }

  void _resetT9() {
    _commitTimer?.cancel();
    _commitTimer = null;
    _lastDigit = null;
    _cycle = 0;
    _lastPress = null;
    _replaceStart = null;
  }

  void _insert(String text) {
    final value = _controller.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final next = value.text.replaceRange(start, end, text);
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  void _backspace() {
    _resetT9();
    final value = _controller.value;
    final selection = value.selection;
    if (!selection.isValid) {
      if (value.text.isEmpty) return;
      final next = value.text.substring(0, value.text.length - 1);
      _controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
      return;
    }
    if (!selection.isCollapsed) {
      final next = value.text.replaceRange(selection.start, selection.end, '');
      _controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: selection.start),
      );
      return;
    }
    if (selection.start == 0) return;
    final next = value.text.replaceRange(
      selection.start - 1,
      selection.start,
      '',
    );
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: selection.start - 1),
    );
  }

  void _clear() {
    _resetT9();
    _controller.clear();
  }

  void _typeLetter(String letter) {
    _resetT9();
    _insert(letter.toLowerCase());
  }

  void _typeVariant(String variant) {
    _resetT9();
    _insert(variant);
  }

  void _typeDigit(String digit) {
    final letters = kTvT9Letters[digit];
    if (letters == null || letters.isEmpty) return;
    final now = DateTime.now();
    final sameDigit =
        _lastDigit == digit &&
        _lastPress != null &&
        now.difference(_lastPress!) < const Duration(milliseconds: 900);
    if (sameDigit) {
      _cycle = (_cycle + 1) % letters.length;
      final start = _replaceStart;
      if (start != null && start >= 0 && start < _controller.text.length) {
        final text = _controller.text.replaceRange(
          start,
          start + 1,
          letters[_cycle].toLowerCase(),
        );
        _controller.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: start + 1),
        );
      } else {
        _insert(letters[_cycle].toLowerCase());
      }
    } else {
      _cycle = 0;
      _replaceStart = _controller.selection.isValid
          ? _controller.selection.start
          : _controller.text.length;
      _insert(letters[0].toLowerCase());
    }
    _lastDigit = digit;
    _lastPress = now;
    _commitTimer?.cancel();
    _commitTimer = Timer(const Duration(milliseconds: 900), _resetT9);
  }

  void _submit() {
    _resetT9();
    widget.onSubmit();
  }

  void _onLetterFocused(String letter, bool focused) {
    if (!focused || _focusedLetter == letter || !mounted) return;
    setState(() => _focusedLetter = letter);
  }

  KeyEventResult _handleHardwareKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _backspace();
      return KeyEventResult.handled;
    }
    final digit = _digitForKey(key);
    if (digit != null) {
      if (digit == '0') {
        _insertSpace();
      } else {
        _typeDigit(digit);
      }
      return KeyEventResult.handled;
    }
    final character = event.character;
    if (character != null &&
        character.length == 1 &&
        character.codeUnitAt(0) >= 0x20) {
      _insert(character);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String? _digitForKey(LogicalKeyboardKey key) {
    final digits = {
      LogicalKeyboardKey.digit1: '1',
      LogicalKeyboardKey.digit2: '2',
      LogicalKeyboardKey.digit3: '3',
      LogicalKeyboardKey.digit4: '4',
      LogicalKeyboardKey.digit5: '5',
      LogicalKeyboardKey.digit6: '6',
      LogicalKeyboardKey.digit7: '7',
      LogicalKeyboardKey.digit8: '8',
      LogicalKeyboardKey.digit9: '9',
      LogicalKeyboardKey.digit0: '0',
      LogicalKeyboardKey.numpad1: '1',
      LogicalKeyboardKey.numpad2: '2',
      LogicalKeyboardKey.numpad3: '3',
      LogicalKeyboardKey.numpad4: '4',
      LogicalKeyboardKey.numpad5: '5',
      LogicalKeyboardKey.numpad6: '6',
      LogicalKeyboardKey.numpad7: '7',
      LogicalKeyboardKey.numpad8: '8',
      LogicalKeyboardKey.numpad9: '9',
      LogicalKeyboardKey.numpad0: '0',
    };
    return digits[key];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);

    // No panel: the keys sit directly on the screen background, like the rest
    // of the ten-foot UI. A filled box here was the only opaque block left.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Focus(
        focusNode: _keyboardFocus,
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _handleHardwareKey,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildVariantBar(cs),
                const SizedBox(height: 4),
                _buildLetterRows(cs),
                const SizedBox(height: 6),
                _buildBottomActions(cs, localizations),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVariantBar(ColorScheme cs) {
    final letter = _focusedLetter;
    final variants = letter == null ? const <String>[] : tvLetterVariants(letter);
    return SizedBox(
      height: 36,
      child: variants.isEmpty
          ? const SizedBox.shrink()
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final variant in variants)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _TvKey(
                      width: 38,
                      height: 34,
                      semanticLabel: 'Lettre $variant',
                      onTap: () => _typeVariant(variant),
                      child: Text(
                        variant,
                        style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildLetterRows(ColorScheme cs) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var rowIndex = 0; rowIndex < _rows.length; rowIndex++)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final letter in _rows[rowIndex])
                  Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: _TvKey(
                      width: 52,
                      height: 40,
                      autofocus: widget.autofocus &&
                          rowIndex == 0 &&
                          letter == _rows.first.first,
                      semanticLabel: letter,
                      onTap: () => _typeLetter(letter),
                      onFocusChange: (focused) =>
                          _onLetterFocused(letter, focused),
                      child: Text(
                        letter,
                        style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                if (rowIndex == 0)
                  _TvKey(
                    width: 52,
                    height: 40,
                    semanticLabel: 'Backspace',
                    onTap: _backspace,
                    child: Icon(
                      Icons.backspace_outlined,
                      size: 18,
                      color: cs.onSurface,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildBottomActions(
    ColorScheme cs,
    MaterialLocalizations localizations,
  ) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _bottomKey(
            cs,
            width: 168,
            icon: Icons.space_bar,
            label: _shortLabel(localizations.keyboardKeySpace, 'ESPACE'),
            onTap: _insertSpace,
          ),
          const SizedBox(width: 6),
          _bottomKey(
            cs,
            width: 140,
            icon: Icons.clear_all,
            label: _shortLabel(localizations.clearButtonTooltip, 'EFFACER'),
            onTap: _clear,
          ),
          const SizedBox(width: 6),
          _bottomKey(
            cs,
            width: 168,
            icon: Icons.search,
            label: _shortLabel(localizations.searchFieldLabel, 'RECHERCHER'),
            onTap: _submit,
          ),
          if (widget.onClose != null) ...[
            const SizedBox(width: 6),
            _bottomKey(
              cs,
              width: 128,
              icon: Icons.close_rounded,
              label: _shortLabel(localizations.closeButtonTooltip, 'FERMER'),
              onTap: widget.onClose!,
            ),
          ],
        ],
      ),
    );
  }

  Widget _bottomKey(
    ColorScheme cs, {
    required double width,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return _TvKey(
      width: width,
      height: 38,
      semanticLabel: label,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: cs.onSurface),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: .3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Keeps the key labels inside their width: the locale strings can be long
  /// ("Effacer la saisie"), a truncated label is worse than a short one.
  String _shortLabel(String raw, String fallback) {
    final value = raw.trim().toUpperCase();
    if (value.isEmpty) return fallback;
    if (value.length <= 11) return value;
    final word = value.split(' ').first;
    return word.length <= 11 ? word : fallback;
  }

  void _insertSpace() {
    _resetT9();
    if (widget.autocorrect) {
      final completed = widget.completion?.call(_controller.text);
      if (completed != null && completed.trim().isNotEmpty) {
        final next = '$completed ';
        _controller.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: next.length),
        );
        return;
      }
    }
    _insert(' ');
  }
}

class _TvKey extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool autofocus;
  final double width;
  final double height;
  final String semanticLabel;
  final ValueChanged<bool>? onFocusChange;

  const _TvKey({
    required this.child,
    required this.onTap,
    required this.width,
    required this.height,
    required this.semanticLabel,
    this.autofocus = false,
    this.onFocusChange,
  });

  @override
  State<_TvKey> createState() => _TvKeyState();
}

class _TvKeyState extends State<_TvKey> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Semantics(
        button: true,
        label: widget.semanticLabel,
        child: InkWell(
          autofocus: widget.autofocus,
          onTap: widget.onTap,
          onFocusChange: (focused) {
            if (mounted && focused != _focused) {
              setState(() => _focused = focused);
            }
            widget.onFocusChange?.call(focused);
          },
          focusColor: Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _focused
                  ? kTvFocusGold.withValues(alpha: .24)
                  : cs.onSurface.withValues(alpha: .06),
              border: Border.all(
                color: _focused
                    ? kTvFocusGold
                    : cs.outlineVariant.withValues(alpha: .5),
                width: _focused ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(9),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
