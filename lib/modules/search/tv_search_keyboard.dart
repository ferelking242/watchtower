import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Letter sets of the numeric keypad used by old phones.
///
/// 2–6 and 8 carry three letters, 7 and 9 carry four. 1 keeps the punctuation
/// row and 0 inserts a space, so a TV remote can type a query without opening
/// the Android IME.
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

@visibleForTesting
String tvT9LettersForDigit(String digit) => kTvT9Letters[digit] ?? '';

/// On-screen search keyboard for Android TV.
///
/// YouTube TV puts a letter grid on the left and the destructive/confirm
/// actions on the right. This does the same, then adds a T9 keypad so the
/// numeric remote keys can be used exactly like an old flip phone: press 2
/// repeatedly for A, B, C; 7 and 9 cycle through four letters.
class TvSearchKeyboard extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback onSubmit;
  final bool autofocus;

  const TvSearchKeyboard({
    super.key,
    required this.controller,
    required this.onSubmit,
    this.autofocus = true,
  });

  @override
  State<TvSearchKeyboard> createState() => _TvSearchKeyboardState();
}

class _TvSearchKeyboardState extends State<TvSearchKeyboard> {
  static const _rows = <List<String>>[
    ['A', 'B', 'C', 'D', 'E', 'F', 'G'],
    ['H', 'I', 'J', 'K', 'L', 'M', 'N'],
    ['O', 'P', 'Q', 'R', 'S', 'T', 'U'],
    ['V', 'W', 'X', 'Y', 'Z'],
  ];

  static const _digits = <List<String>>[
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
  ];

  bool _t9 = false;

  /// Multi-tap state: the digit pressed last and how many letters were cycled.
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

  KeyEventResult _handleHardwareKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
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

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          top: BorderSide(color: cs.outlineVariant.withValues(alpha: .45)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Focus(
        focusNode: _keyboardFocus,
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _handleHardwareKey,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: _t9 ? _buildT9Grid(cs) : _buildLetterGrid(cs),
                ),
                const SizedBox(width: 14),
                SizedBox(width: 148, child: _buildActions(cs, localizations)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLetterGrid(ColorScheme cs) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in _rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final letter in row)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _TvKey(
                      width: 52,
                      height: 42,
                      autofocus: widget.autofocus &&
                          letter == _rows.first.first,
                      semanticLabel: letter,
                      onTap: () => _typeLetter(letter),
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
              ],
            ),
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TvKey(
              width: 110,
              height: 40,
              semanticLabel: '123',
              onTap: () => setState(() => _t9 = true),
              child: Text(
                '123',
                style: TextStyle(
                  color: cs.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildT9Grid(ColorScheme cs) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in _digits)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final digit in row)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _TvKey(
                      width: 104,
                      height: 46,
                      semanticLabel: '$digit ${tvT9LettersForDigit(digit)}',
                      onTap: () => _typeDigit(digit),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            digit,
                            style: TextStyle(
                              color: cs.onSurface,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              height: 1,
                            ),
                          ),
                          Text(
                            tvT9LettersForDigit(digit),
                            style: TextStyle(
                              color: cs.onSurface.withValues(alpha: .62),
                              fontSize: 8.5,
                              letterSpacing: .4,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TvKey(
              width: 104,
              height: 40,
              semanticLabel: 'ABC',
              onTap: () => setState(() => _t9 = false),
              child: Text(
                'ABC',
                style: TextStyle(
                  color: cs.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 6),
            _TvKey(
              width: 104,
              height: 40,
              semanticLabel: '0',
              onTap: _insertSpace,
              child: Text(
                '0',
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActions(ColorScheme cs, MaterialLocalizations localizations) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _actionKey(
          cs,
          icon: Icons.backspace_outlined,
          label: localizations.keyboardKeyBackspace,
          onTap: _backspace,
        ),
        _actionKey(
          cs,
          icon: Icons.clear_all,
          label: localizations.clearButtonTooltip,
          onTap: _clear,
        ),
        _actionKey(
          cs,
          icon: Icons.space_bar,
          label: localizations.keyboardKeySpace,
          onTap: _insertSpace,
        ),
        _actionKey(
          cs,
          icon: Icons.search,
          label: localizations.searchFieldLabel,
          onTap: _submit,
        ),
      ],
    );
  }

  Widget _actionKey(
    ColorScheme cs, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: _TvKey(
        width: 148,
        height: 42,
        semanticLabel: label,
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: cs.onSurface),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _insertSpace() {
    _resetT9();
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

  const _TvKey({
    required this.child,
    required this.onTap,
    required this.width,
    required this.height,
    required this.semanticLabel,
    this.autofocus = false,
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
          },
          focusColor: Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _focused
                  ? cs.primary.withValues(alpha: .24)
                  : cs.onSurface.withValues(alpha: .06),
              border: Border.all(
                color: _focused
                    ? cs.primary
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
