import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import '../../../data/feed/cloudinary_url.dart';
import '../../../theme/bergen_tokens.dart';
import '../../../ui/kit/kfolelse.dart';
import 'bergen_perf.dart';

/// Perf plan Step 7 (C7): the Bergen screens' network pictures.
///
/// [BergenBilde.nett] is `Image.network` with a disk cache: the same widget (`Image`), the same fit, alignment,
/// error builder, gapless playback and decode size — no placeholder and no fade, exactly as before — but the
/// picture is read through `cached_network_image`'s provider, so it is downloaded once and is there on the next
/// visit, the next start and without a network. [BergenBilde.kilde] is the same for a place that wants the
/// provider (`NetworkImage`).
///
/// A Cloudinary picture is also asked for at the width it is decoded at ([cloudinaryMedBredde]); any other URL
/// is used as it is.
///
/// [BergenBilde.bredde] is the decode width for a picture whose size on screen is known (a logo, a row's
/// thumbnail): its size in device pixels, in a few steps, and never more than the old value
/// ([BergenPerf.decodeWidth], the screen's width).
abstract final class BergenBilde {
  /// The disk cache. Off in widget tests (`flutter test` sets FLUTTER_TEST; the cache needs platform plugins that
  /// are not there): the pictures then load as they always did, as a plain `NetworkImage`. A test sets it to
  /// check the cached path.
  static bool diskCache = !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');

  /// [url] as the CDN is asked for it when it is decoded [px] device pixels wide.
  static String url(String url, int? px) => cloudinaryMedBredde(url, px);

  /// The provider behind [nett]: `NetworkImage(url)` with the disk cache, decoded at [cacheWidth] ×
  /// [cacheHeight] exactly as `Image.network(cacheWidth:, cacheHeight:)` does.
  static ImageProvider<Object> kilde(String url, {int? cacheWidth, int? cacheHeight}) {
    final u = cloudinaryMedBredde(url, cacheWidth);
    final ImageProvider<Object> p = diskCache ? CachedNetworkImageProvider(u) : NetworkImage(u);
    return ResizeImage.resizeIfNeeded(cacheWidth, cacheHeight, p);
  }

  /// `Image.network`, from the disk cache. The parameters are `Image.network`'s own, with its defaults.
  static Image nett(
    String src, {
    Key? key,
    ImageFrameBuilder? frameBuilder,
    ImageLoadingBuilder? loadingBuilder,
    ImageErrorWidgetBuilder? errorBuilder,
    String? semanticLabel,
    bool excludeFromSemantics = false,
    double? width,
    double? height,
    Color? color,
    Animation<double>? opacity,
    BlendMode? colorBlendMode,
    BoxFit? fit,
    AlignmentGeometry alignment = Alignment.center,
    ImageRepeat repeat = ImageRepeat.noRepeat,
    bool matchTextDirection = false,
    bool gaplessPlayback = false,
    int? cacheWidth,
    int? cacheHeight,
  }) =>
      Image(
        key: key,
        image: kilde(src, cacheWidth: cacheWidth, cacheHeight: cacheHeight),
        frameBuilder: frameBuilder ?? (KFolelse.bildeInn && !gaplessPlayback ? inn : null),
        loadingBuilder: loadingBuilder,
        errorBuilder: errorBuilder,
        semanticLabel: semanticLabel,
        excludeFromSemantics: excludeFromSemantics,
        width: width,
        height: height,
        color: color,
        opacity: opacity,
        colorBlendMode: colorBlendMode,
        fit: fit,
        alignment: alignment,
        repeat: repeat,
        matchTextDirection: matchTextDirection,
        gaplessPlayback: gaplessPlayback,
      );

  /// V3-P2: a picture that arrives from the network or the disk fades in over 300 ms `ease` (the design's plain
  /// fade, `vkFade .3s ease`) instead of popping in; one already in memory (`wasSynchronouslyLoaded`) shows at
  /// once, and Reduce Motion shows it at once. Not for `gaplessPlayback` (a swapped URL would fade the old picture
  /// out) or a caller's own [ImageFrameBuilder]. The box is the same either way: no layout change.
  static Widget inn(BuildContext context, Widget child, int? frame, bool wasSynchronouslyLoaded) {
    if (wasSynchronouslyLoaded) return child;
    return AnimatedOpacity(
      opacity: frame == null ? 0 : 1,
      duration: BergenTokens.motion(context, const Duration(milliseconds: 300)),
      curve: Curves.ease,
      child: child,
    );
  }

  /// The decode widths used for sized pictures, in device pixels (the CDN's steps: one picture, few variants).
  static const List<int> trinn = cloudinaryBreddeTrinn;

  /// The decode width for a picture shown in a box [w] × [h] logical pixels (h = w when not given).
  ///
  /// With `BoxFit.cover` (the default here) the picture is scaled until it covers the box, so a wide photo in a
  /// square box is drawn wider than the box: room is kept for a photo up to twice as wide as it is high. With
  /// [contain] the box's own width is enough. The result is rounded up to a step and is never more than
  /// [BergenPerf.decodeWidth], so no picture is decoded larger than before.
  static int bredde(BuildContext context, double w, {double? h, bool contain = false}) {
    final gammel = BergenPerf.decodeWidth;
    if (!w.isFinite || w <= 0) return gammel;
    final hh = (h != null && h.isFinite && h > 0) ? h : w;
    final logisk = contain ? w : math.max(w, hh * 2);
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    return math.min(cloudinaryBreddeFor(logisk * dpr), gammel);
  }
}
