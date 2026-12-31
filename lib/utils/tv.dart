import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/material.dart';
import 'package:watchtower/services/device_capabilities.dart';

/// True inside an APK produced by the Android TV workflow, which sets the
/// define. The runtime flags are not trustworthy on cheap boxes: some declare
/// neither `FEATURE_LEANBACK` nor `FEATURE_TELEVISION`, and a remote the input
/// stack reports as touch keeps `navigationMode` at `traditional`. The build
/// itself knows it targets a television, so it says so.
const bool isTvBuild = String.fromEnvironment('TV_BUILD_SHA') != '';

/// Whether the current UI should use the 10-foot television layout.
///
/// A 1080p Android TV reports roughly 960 × 540 dp (density 2), so a width
/// threshold alone never fires. The TV build wins, then the native Leanback
/// flag, then the directional navigation mode Flutter derives from the
/// platform, then a landscape-only size rule for boxes that report neither.
bool isTvUi(BuildContext context) {
  if (isTvBuild) return true;
  if (DeviceCapabilities.isTelevision) return true;
  final media = MediaQuery.maybeOf(context);
  if (media == null) return false;
  if (media.navigationMode == NavigationMode.directional) return true;
  return looksLikeTelevisionPanel(media.size, android: Platform.isAndroid);
}

/// Size-only fallback for a television that reports neither Leanback nor
/// directional navigation.
///
/// 960 × 540 is a 1080p panel at density 2. The aspect gate keeps a phone held
/// sideways (wide but short) and a tablet in landscape out.
bool looksLikeTelevisionPanel(Size size, {required bool android}) {
  if (size.width >= 1600) return true;
  return android &&
      size.width >= 900 &&
      size.height >= 500 &&
      size.width / size.height >= 1.65;
}

/// Scale applied to the reader chrome on TV.
///
/// Kept in one place so the rail, the app bar and the settings panel agree on
/// the same size. The manga page is never scaled by this value.
double tvChromeScale(BuildContext context, double configuredScale) {
  if (!isTvUi(context)) return 1.0;
  return configuredScale.clamp(1.0, 1.75).toDouble();
}

/// Material paints a wash on a focused [InkWell], [ListTile] or button. On a
/// television the accent `TvFocusRing` is the only cursor, so explicit focus
/// colours must not add a second highlight. Phones and tablets keep [color].
Color tvFocusWash(BuildContext context, Color color) {
  return isTvUi(context) ? Colors.transparent : color;
}

/// Whether the app runs somewhere a two-pane settings hub makes sense: a
/// television or a desktop computer.
///
/// Phones and tablets keep the single-column list, where a permanent left dock
/// would eat half the screen.
bool isDesktopOrTv(BuildContext context) {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) return true;
  return isTvUi(context);
}
