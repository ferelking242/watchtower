/// Number/menu shortcuts shared by the remote router and the navigation dock.
///
/// The dock registers while it is mounted; the router only forwards a digit
/// when a handler exists. [textEntryActive] keeps 1–9 inside text surfaces
/// (the TV search keypad, for example) so pressing 2 types a letter instead of
/// jumping to a dock destination.
class TvDockShortcuts {
  TvDockShortcuts._();

  static final TvDockShortcuts instance = TvDockShortcuts._();

  /// 1-based destination slot. Returns true when the press was consumed.
  bool Function(int slot)? onSlot;

  /// Called when the menu key is pressed. Returns true when consumed.
  bool Function()? onMenu;

  /// Focuses the dock when D-pad down has nowhere else to go.
  bool Function()? focusDock;

  int _textEntryDepth = 0;

  bool get textEntryActive => _textEntryDepth > 0;

  void beginTextEntry() => _textEntryDepth++;

  void endTextEntry() {
    if (_textEntryDepth > 0) _textEntryDepth--;
  }

  void clear() {
    onSlot = null;
    onMenu = null;
    focusDock = null;
  }
}
