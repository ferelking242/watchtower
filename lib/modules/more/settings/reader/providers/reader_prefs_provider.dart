import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

/// Extra reader options (Mihon parity) that have no field in the Isar settings
/// model yet. Persisted in the `reader_prefs` Hive box.
const _kBox = 'reader_prefs';

Box? get _box => Hive.isBoxOpen(_kBox) ? Hive.box(_kBox) : null;

T _read<T>(String key, T fallback) {
  final v = _box?.get(key);
  return v is T ? v : fallback;
}

void _write(String key, Object? value) => _box?.put(key, value);

/// Reads a preference from the box, for providers declared in another file.
bool readerPrefsBool(String key, bool fallback) => _read(key, fallback);

/// Writes a preference to the box, for providers declared in another file.
void readerPrefsPut(String key, Object? value) => _write(key, value);

/// Generic bool preference backed by the box.
class _BoolPref extends Notifier<bool> {
  _BoolPref(this._key, this._default);
  final String _key;
  final bool _default;

  @override
  bool build() => _read(_key, _default);

  void set(bool v) {
    _write(_key, v);
    state = v;
  }
}

class _IntPref extends Notifier<int> {
  _IntPref(this._key, this._default);
  final String _key;
  final int _default;

  @override
  int build() => _read(_key, _default);

  void set(int v) {
    _write(_key, v);
    state = v;
  }
}

class _StringPref extends Notifier<String> {
  _StringPref(this._key, this._default);
  final String _key;
  final String _default;

  @override
  String build() => _read(_key, _default);

  void set(String v) {
    _write(_key, v);
    state = v;
  }
}

class _DoublePref extends Notifier<double> {
  _DoublePref(this._key, this._default);
  final String _key;
  final double _default;

  @override
  double build() => _read(_key, _default);

  void set(double v) {
    _write(_key, v);
    state = v;
  }
}

NotifierProvider<_BoolPref, bool> _boolPref(String key, bool def) =>
    NotifierProvider<_BoolPref, bool>(() => _BoolPref(key, def));

NotifierProvider<_IntPref, int> _intPref(String key, int def) =>
    NotifierProvider<_IntPref, int>(() => _IntPref(key, def));

NotifierProvider<_StringPref, String> _stringPref(String key, String def) =>
    NotifierProvider<_StringPref, String>(() => _StringPref(key, def));

NotifierProvider<_DoublePref, double> _doublePref(String key, double def) =>
    NotifierProvider<_DoublePref, double>(() => _DoublePref(key, def));

// ── En cours ────────────────────────────────────────────────────────────────

/// Skip chapters already marked as read when navigating.
final skipReadChaptersProvider = _boolPref('skip_read_chapters', false);

/// Skip chapters hidden by filters.
final skipFilteredChaptersProvider = _boolPref('skip_filtered_chapters', false);

/// Ignore duplicate chapters.
final skipDuplicateChaptersProvider = _boolPref('skip_duplicate_chapters', true);

/// Always show the transition between chapters.
final alwaysShowChapterTransitionProvider =
    _boolPref('always_show_chapter_transition', true);

// ── Affichage ───────────────────────────────────────────────────────────────

/// Show the reading-mode picker when the reader opens.
final showReadingModeProvider = _boolPref('show_reading_mode', false);

/// Briefly show the tap zones when the reader opens.
final showTapZonesOverlayProvider = _boolPref('show_tap_zones_overlay', false);

/// Load pages ahead only while on Wi-Fi.
final loadAheadOnlyOnWifiProvider = _boolPref('load_ahead_only_on_wifi', false);

/// Default screen rotation: free | portrait | landscape.
final readerRotationProvider = _stringPref('reader_rotation', 'free');

/// Draw inside the display cutout area.
final readerCutoutProvider = _boolPref('reader_cutout', false);

/// E-ink: flash the screen on page change to reduce ghosting.
final einkFlashOnPageChangeProvider =
    _boolPref('eink_flash_on_page_change', false);

// ── Pages ───────────────────────────────────────────────────────────────────

/// Invert the tap zones (next/previous swap).
final invertPageTapZonesProvider = _boolPref('invert_page_tap_zones', false);

/// Zoom start position: auto | left | right | center.
final zoomStartPositionProvider = _stringPref('zoom_start_position', 'auto');

/// Pan wide images instead of shrinking them.
final panoramaImagesProvider = _boolPref('panorama_images', false);

/// Split wide (two-page) spreads into separate pages.
final splitWidePagesProvider = _boolPref('split_wide_pages', false);

/// Rotate wide pages so they fit the screen.
final rotateWidePagesProvider = _boolPref('rotate_wide_pages', false);

/// Double tap zooms out again (off = double tap only zooms in).
final doubleTapZoomOutProvider = _boolPref('double_tap_zoom_out', true);

// ── Bande continue ──────────────────────────────────────────────────────────

/// Continuous mode: hide the menu on scroll sensitivity (0 low … 2 high).
final continuousMenuHideSensitivityProvider =
    _intPref('continuous_menu_hide_sensitivity', 0);

// ── Navigation ──────────────────────────────────────────────────────────────

/// Vertical chapter navigator placement: none | left | right | both.
final verticalChapterNavigatorProvider =
    _stringPref('vertical_chapter_navigator', 'none');

/// Hardware volume keys turn pages in the reader.
const kVolumeButtonNavigationKey = 'volume_button_navigation';

/// Swaps the volume-key page direction (up = next page instead of previous).
const kInvertVolumeButtonNavigationKey = 'invert_volume_button_navigation';

// ── Chapter sheet ───────────────────────────────────────────────────────────

const kChapterDisplayOptions = <String>['list', 'grid'];

const kChapterGridSizes = <int>[2, 3, 4];

const kChapterFilterOptions = <String>[
  'all',
  'unread',
  'downloaded',
  'bookmarked',
];

const kChapterSortOptions = <String>[
  'source',
  'newest',
  'oldest',
  'alpha',
];

/// List or grid layout for the in-reader chapter sheet.
final chapterSheetDisplayProvider = _stringPref('chapter_sheet_display', 'list');

/// Columns per row when the chapter sheet is in grid mode.
final chapterSheetGridSizeProvider = _intPref('chapter_sheet_grid_size', 2);

/// Which chapters the sheet shows.
final chapterSheetFilterProvider = _stringPref('chapter_sheet_filter', 'all');

/// Order of the chapters in the sheet.
final chapterSheetSortProvider = _stringPref('chapter_sheet_sort', 'source');

// ── Actions ─────────────────────────────────────────────────────────────────

/// Show the action list on long press.
final longPressActionsProvider = _boolPref('long_press_actions', true);

/// Save each page into its own folder.
final savePagesInSeparateFoldersProvider =
    _boolPref('save_pages_in_separate_folders', false);

// Value-only option lists: the labels are localized at the call site through
// [readerOptionLabel], which keeps this provider free of any Flutter import.
const kReaderRotationOptions = <String>['free', 'portrait', 'landscape'];

const kZoomStartOptions = <String>['auto', 'left', 'right', 'center'];

const kVerticalNavigatorOptions = <String>['none', 'left', 'right', 'both'];

const kMenuHideSensitivityOptions = <int>[0, 1, 2];

// ── Android TV ──────────────────────────────────────────────────────────────

/// Where the reader puts its controls on a television.
///
/// `auto` keeps the rail on the left and only shows it when the TV layout is
/// active; `left`/`right` force one side, `off` restores the bottom bar.
const kTvSideRailOptions = <String>['auto', 'left', 'right', 'off'];

const kTvDefaultReaderModeOptions = <String>[
  'inherit',
  'vertical',
  'ltr',
  'rtl',
];

const kTvDefaultPageModeOptions = <String>['auto', 'always', 'never'];

const double kTvTextScaleMin = 1.0;
const double kTvTextScaleMax = 1.75;
const double kTvTextScaleStep = 0.05;

/// `auto` (default), `left`, `right` or `off`.
final tvSideRailProvider = _stringPref('tv_side_rail', 'auto');

/// Extra scale applied to the reader chrome (bars, rail, settings panel).
///
/// The manga page itself is never scaled: it keeps its own fit/zoom controls.
final tvTextScaleProvider = _doublePref('tv_text_scale', 1.3);

/// Reading mode used on TV when the manga has no per-title preference.
final tvDefaultReaderModeProvider = _stringPref(
  'tv_default_reader_mode',
  'inherit',
);

/// Double-page default on TV when the manga has no per-title preference.
final tvDefaultPageModeProvider = _stringPref('tv_default_page_mode', 'auto');

/// Show the cover alone before the first spread (standard manga pairing).
final tvFirstPageSoloProvider = _boolPref('tv_first_page_solo', true);

/// Enable the rail's page zoom buttons and the +/- keys on TV.
final tvRemoteZoomProvider = _boolPref('tv_remote_zoom', true);
