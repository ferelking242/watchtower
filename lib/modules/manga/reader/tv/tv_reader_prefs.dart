import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How the TV reader lays a chapter out.
enum TvReaderMode {
  /// Use the phone/tablet reader mode as-is (single, double, webtoon, horizontal).
  inherit,

  /// Spread for paged manga, cinema for a webtoon strip, panel never implied.
  auto,

  /// One page at a time, letterboxed on the TV.
  single,

  /// Two pages side by side, paged left/right.
  spread,

  /// Vertical strip, full width, no gaps.
  cinema,

  /// Continuous horizontal strip, one page after another.
  horizontal,

  /// One detected panel at a time.
  panel,
}

enum TvReaderDirection { auto, rtl, ltr }

/// Where the floating page counter sits when the TV chrome is hidden.
enum TvPageIndicatorPosition { left, center, right }

/// What the TV remote volume keys do in the reader.
enum TvVolumeAction { zoom, scroll, page }

/// TV-only reader preferences.
///
/// They live in [SharedPreferences] instead of the Isar `Settings` record on
/// purpose: adding fields to an Isar collection changes its schema, while the
/// TV layout is a rendering choice that can safely fall back to its defaults.
class TvReaderPrefs extends ChangeNotifier {
  TvReaderPrefs._();

  static final TvReaderPrefs instance = TvReaderPrefs._();

  static const _modeKey = 'tv_reader_mode_v1';
  static const _ambientKey = 'tv_reader_ambient_v1';
  static const _coverKey = 'tv_reader_cover_alone_v1';
  static const _wideKey = 'tv_reader_wide_alone_v1';
  static const _directionKey = 'tv_reader_direction_v1';
  static const _autoScrollKey = 'tv_reader_auto_scroll_v1';
  static const _panelSensitivityKey = 'tv_reader_panel_sensitivity_v1';
  static const _pageIndicatorKey = 'tv_reader_page_indicator_v1';
  static const _volumeActionKey = 'tv_reader_volume_action_v1';
  static const _invertChannelKey = 'tv_reader_invert_channel_v1';

  SharedPreferences? _prefs;

  TvReaderMode _mode = TvReaderMode.auto;
  bool _ambient = true;
  bool _coverAlone = true;
  bool _wideAlone = true;
  TvReaderDirection _direction = TvReaderDirection.auto;
  TvPageIndicatorPosition _pageIndicator = TvPageIndicatorPosition.center;
  TvVolumeAction _volumeAction = TvVolumeAction.scroll;
  bool _invertChannel = false;

  /// Auto-scroll speed in CSS pixels per second.
  int _autoScroll = 24;

  /// Ink ratio below which a row/column counts as a panel gutter.
  double _panelSensitivity = 0.006;

  TvReaderMode get mode => _mode;
  bool get ambient => _ambient;
  bool get coverAlone => _coverAlone;
  bool get wideAlone => _wideAlone;
  TvReaderDirection get direction => _direction;
  TvPageIndicatorPosition get pageIndicator => _pageIndicator;
  TvVolumeAction get volumeAction => _volumeAction;
  bool get invertChannel => _invertChannel;
  int get autoScrollPxPerSecond => _autoScroll;
  double get panelSensitivity => _panelSensitivity;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _prefs = prefs;
      _mode = _parseMode(prefs.getString(_modeKey));
      _ambient = prefs.getBool(_ambientKey) ?? _ambient;
      _coverAlone = prefs.getBool(_coverKey) ?? _coverAlone;
      _wideAlone = prefs.getBool(_wideKey) ?? _wideAlone;
      _direction = _parseDirection(prefs.getString(_directionKey));
      _pageIndicator = _parsePageIndicator(prefs.getString(_pageIndicatorKey));
      _volumeAction = _parseVolumeAction(prefs.getString(_volumeActionKey));
      _invertChannel = prefs.getBool(_invertChannelKey) ?? _invertChannel;
      _autoScroll = (prefs.getInt(_autoScrollKey) ?? _autoScroll).clamp(8, 80);
      _panelSensitivity =
          (prefs.getDouble(_panelSensitivityKey) ?? _panelSensitivity).clamp(
        0.001,
        0.05,
      );
      notifyListeners();
    } catch (_) {
      // A missing preference store must never block the reader: defaults win.
    }
  }

  Future<void> setMode(TvReaderMode value) async {
    if (_mode == value) return;
    _mode = value;
    notifyListeners();
    await _prefs?.setString(_modeKey, value.name);
  }

  Future<void> setAmbient(bool value) async {
    if (_ambient == value) return;
    _ambient = value;
    notifyListeners();
    await _prefs?.setBool(_ambientKey, value);
  }

  Future<void> setCoverAlone(bool value) async {
    if (_coverAlone == value) return;
    _coverAlone = value;
    notifyListeners();
    await _prefs?.setBool(_coverKey, value);
  }

  Future<void> setWideAlone(bool value) async {
    if (_wideAlone == value) return;
    _wideAlone = value;
    notifyListeners();
    await _prefs?.setBool(_wideKey, value);
  }

  Future<void> setDirection(TvReaderDirection value) async {
    if (_direction == value) return;
    _direction = value;
    notifyListeners();
    await _prefs?.setString(_directionKey, value.name);
  }

  Future<void> setPageIndicator(TvPageIndicatorPosition value) async {
    if (_pageIndicator == value) return;
    _pageIndicator = value;
    notifyListeners();
    await _prefs?.setString(_pageIndicatorKey, value.name);
  }

  Future<void> setVolumeAction(TvVolumeAction value) async {
    if (_volumeAction == value) return;
    _volumeAction = value;
    notifyListeners();
    await _prefs?.setString(_volumeActionKey, value.name);
  }

  Future<void> setInvertChannel(bool value) async {
    if (_invertChannel == value) return;
    _invertChannel = value;
    notifyListeners();
    await _prefs?.setBool(_invertChannelKey, value);
  }

  Future<void> setAutoScrollPxPerSecond(int value) async {
    final clamped = value.clamp(8, 80);
    if (_autoScroll == clamped) return;
    _autoScroll = clamped;
    notifyListeners();
    await _prefs?.setInt(_autoScrollKey, clamped);
  }

  Future<void> setPanelSensitivity(double value) async {
    final clamped = value.clamp(0.001, 0.05);
    if (_panelSensitivity == clamped) return;
    _panelSensitivity = clamped;
    notifyListeners();
    await _prefs?.setDouble(_panelSensitivityKey, clamped);
  }

  static TvReaderMode _parseMode(String? raw) {
    if (raw == null) return TvReaderMode.auto;
    for (final mode in TvReaderMode.values) {
      if (mode.name == raw) return mode;
    }
    return TvReaderMode.auto;
  }

  static TvReaderDirection _parseDirection(String? raw) {
    if (raw == null) return TvReaderDirection.auto;
    for (final direction in TvReaderDirection.values) {
      if (direction.name == raw) return direction;
    }
    return TvReaderDirection.auto;
  }

  static TvPageIndicatorPosition _parsePageIndicator(String? raw) {
    if (raw == null) return TvPageIndicatorPosition.center;
    for (final value in TvPageIndicatorPosition.values) {
      if (value.name == raw) return value;
    }
    return TvPageIndicatorPosition.center;
  }

  static TvVolumeAction _parseVolumeAction(String? raw) {
    if (raw == null) return TvVolumeAction.scroll;
    for (final value in TvVolumeAction.values) {
      if (value.name == raw) return value;
    }
    return TvVolumeAction.scroll;
  }
}
