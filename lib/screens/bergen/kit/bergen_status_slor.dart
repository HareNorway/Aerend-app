import 'package:flutter/widgets.dart';

import '../../../ui/kit/kfolelse.dart';

/// V3 Step 6 (D-R39): cards no longer scroll under the status-bar clock. A band as tall as the status bar plus
/// [ekstra] paints the screen's own [bakgrunn] again (laid out at the full screen size, so gradients and glows line
/// up exactly) and fades it out downward: the cards dissolve before the clock instead of running into it. The
/// design has no status bar, so it is silent here. Pointer-transparent; only the band is a layer. Put it last in the
/// screen's Stack as `Positioned.fill`. `folelse: false`: nothing.
class BergenStatusSlor extends StatelessWidget {
  const BergenStatusSlor({super.key, required this.bakgrunn, this.ekstra = 18});

  /// The screen's background, exactly as the screen paints it full-size.
  final Widget bakgrunn;

  /// How far below the status bar the fade reaches.
  final double ekstra;

  @override
  Widget build(BuildContext context) {
    final topp = MediaQuery.paddingOf(context).top;
    if (topp <= 0 || !KFolelse.overlevert) return const SizedBox.shrink();
    final band = topp + ekstra;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) => Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            key: const Key('v3-status-slor'),
            width: box.maxWidth,
            height: band,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
                stops: [0, (topp * .7) / band, 1],
              ).createShader(r),
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: box.maxHeight,
                  maxHeight: box.maxHeight,
                  child: bakgrunn,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
