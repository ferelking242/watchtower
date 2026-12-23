import 'package:extended_image/extended_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:watchtower/modules/widgets/custom_extended_image_provider.dart';
import 'package:watchtower/utils/log/logger.dart';

/// Deduplicates cover-load failures reported from the render path, keyed by
/// host. The provider logs the HTTP-level detail; this catches the cases it
/// cannot see (a cached-but-corrupt file, a decoder failure surfaced only as
/// `LoadState.failed`). First 5 per host, then every 20th, with a total.
final _renderFailures = <String, int>{};

/// How long hub covers (Movies/Series spotlight, rails, tag tiles) stay on
/// disk. Long enough that a cold start without Internet still paints the hub
/// with its real artwork; short enough that changed posters refresh.
const Duration kHubCoverCacheMaxAge = Duration(hours: 72);

void _logRenderFailure(String url, {bool hasHeaders = false}) {
  final host = Uri.tryParse(url)?.host ?? '?';
  final count = (_renderFailures[host] ?? 0) + 1;
  _renderFailures[host] = count;
  if (count <= 5 || count % 20 == 0) {
    // `headers=NON` on a hotlink-protected CDN means the card never inherited
    // the extension headers (missing `ExtensionImageHeaders` scope); that is a
    // different bug from a download the server rejected.
    AppLogger.log(
      'rendu impossible (#$count) $host → placeholder '
      '${hasHeaders ? "headers=oui" : "headers=NON"}',
      logLevel: LogLevel.warning,
      tag: LogTag.image,
    );
  }
}

Widget cachedNetworkImage({
  Map<String, String>? headers,
  required String imageUrl,
  required double? width,
  required double? height,
  required BoxFit? fit,
  AlignmentGeometry? alignment,
  bool useCustomNetworkImage = true,
  int? sourceId,
  Widget errorWidget = const Icon(Icons.image_not_supported_outlined, size: 50, color: Colors.white38),
  /// Shown while the image downloads.
  ///
  /// The default shimmer owns an [AnimationController], so a screen that stacks
  /// dozens of images pays for dozens of tickers until they all land. A caller
  /// that already paints its own placeholder should pass a static widget
  /// instead (e.g. `SizedBox.shrink()`).
  Widget loadingWidget = const _SkeletonShimmer(),
}) {
  if (kIsWeb) {
    return Image.network(
      imageUrl,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment ?? Alignment.center,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => errorWidget,
    );
  }
  return ExtendedImage(
    image: useCustomNetworkImage
        ? CustomExtendedNetworkImageProvider(
            imageUrl,
            headers: headers,
            sourceId: sourceId,
          )
        : ExtendedNetworkImageProvider(imageUrl, headers: headers),
    width: width,
    height: height,
    fit: fit,
    filterQuality: FilterQuality.medium,
    mode: ExtendedImageMode.none,
    handleLoadingProgress: true,
    loadStateChanged: (state) {
      if (state.extendedImageLoadState == LoadState.loading) {
        return loadingWidget;
      }
      if (state.extendedImageLoadState == LoadState.failed) {
        _logRenderFailure(imageUrl, hasHeaders: headers != null && headers.isNotEmpty);
        return errorWidget;
      }
      return null;
    },
  );
}

/// Network image decoded at the size it is painted at.
///
/// A store front paints hundreds of 38 px icons and a handful of wide banners.
/// Decoding the 512 px source of every icon at full size, and each banner at
/// 1920 px, is what fills the image cache until a 1 GB television box is killed
/// with an allocation failure. Wrapping the provider in an [ExtendedResizeImage]
/// keeps only the pixels actually drawn: the cache shrinks by an order of
/// magnitude and the decode itself gets cheaper.
///
/// [width] and [height] are logical pixels; the device pixel ratio is applied
/// here so callers pass the box size they laid out.
Widget cachedSizedNetworkImage({
  required BuildContext context,
  required String imageUrl,
  required double width,
  required double height,
  BoxFit fit = BoxFit.cover,
  AlignmentGeometry alignment = Alignment.center,
  Map<String, String>? headers,
  bool useCustomNetworkImage = true,
  int? sourceId,
  Widget errorWidget =
      const Icon(Icons.image_not_supported_outlined, size: 22, color: Colors.white38),
  Widget loadingWidget = const SizedBox.shrink(),
}) {
  final ratio = MediaQuery.devicePixelRatioOf(context);
  final decodeWidth = (width * ratio).round().clamp(1, 4096);
  final decodeHeight = (height * ratio).round().clamp(1, 4096);
  if (kIsWeb) {
    return Image.network(
      imageUrl,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      filterQuality: FilterQuality.medium,
      cacheWidth: decodeWidth,
      cacheHeight: decodeHeight,
      errorBuilder: (_, _, _) => errorWidget,
    );
  }
  final provider = useCustomNetworkImage
      ? CustomExtendedNetworkImageProvider(
          imageUrl,
          headers: headers,
          sourceId: sourceId,
        )
      : ExtendedNetworkImageProvider(imageUrl, headers: headers);
  return ExtendedImage(
    image: ExtendedResizeImage(
      provider,
      width: decodeWidth,
      height: decodeHeight,
    ),
    width: width,
    height: height,
    fit: fit,
    alignment: alignment,
    filterQuality: FilterQuality.medium,
    mode: ExtendedImageMode.none,
    loadStateChanged: (state) {
      if (state.extendedImageLoadState == LoadState.loading) {
        return loadingWidget;
      }
      if (state.extendedImageLoadState == LoadState.failed) {
        _logRenderFailure(
          imageUrl,
          hasHeaders: headers != null && headers.isNotEmpty,
        );
        return errorWidget;
      }
      return null;
    },
  );
}

Widget cachedCompressedNetworkImage({
  Map<String, String>? headers,
  required String imageUrl,
  required double? width,
  required double? height,
  required BoxFit? fit,
  AlignmentGeometry? alignment,
  bool useCustomNetworkImage = true,
  int? sourceId,
  Widget errorWidget = const Icon(Icons.image_not_supported_outlined, size: 50, color: Colors.white38),
  int maxBytes = 5 << 10,
}) {
  if (kIsWeb) {
    return Image.network(
      imageUrl,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment ?? Alignment.center,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => errorWidget,
    );
  }
  return ExtendedImage(
    image: ExtendedResizeImage(
      useCustomNetworkImage
          ? CustomExtendedNetworkImageProvider(
              imageUrl,
              headers: headers,
              sourceId: sourceId,
            )
          : ExtendedNetworkImageProvider(imageUrl, headers: headers),
      maxBytes: maxBytes,
    ),
    width: width,
    height: height,
    fit: fit,
    filterQuality: FilterQuality.medium,
    mode: ExtendedImageMode.none,
    handleLoadingProgress: true,
    clearMemoryCacheWhenDispose: true,
    loadStateChanged: (state) {
      if (state.extendedImageLoadState == LoadState.loading) {
        return const _SkeletonShimmer();
      }
      if (state.extendedImageLoadState == LoadState.failed) {
        _logRenderFailure(imageUrl, hasHeaders: headers != null && headers.isNotEmpty);
        return errorWidget;
      }
      return null;
    },
  );
}

class _SkeletonShimmer extends StatefulWidget {
  const _SkeletonShimmer();

  @override
  State<_SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<_SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  static const _dark = Color(0xFF1A1A2E);
  static const _light = Color(0xFF3A3A5C);

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, _) => Container(
        color: Color.lerp(_dark, _light, _anim.value),
      ),
    );
  }
}
