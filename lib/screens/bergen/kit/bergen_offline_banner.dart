import 'package:flutter/material.dart';

import '../../../theme/bergen_tokens.dart';
import '../../common/auth/onboarding_kit.dart' show onbBlur;

/// "Uten nett · viser siste kjente status" (design `.offline`). Grows in
/// above the content when [visible]; the copy is the contract wording.
class BergenOfflineBanner extends StatelessWidget {
  const BergenOfflineBanner({super.key, this.visible = true, this.tekst});

  static const String copy = 'Uten nett · viser siste kjente status';

  final bool visible;

  /// Live Tracking (v1.1 §8.5): the tracking screen's own words; [copy] otherwise.
  final String? tekst;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: BergenTokens.motion(context, BergenTokens.motionBase),
      curve: BergenTokens.motionCurve,
      alignment: Alignment.topCenter,
      child: visible
          ? Semantics(
              liveRegion: true,
              // V3-P9-09: the design's `Offline-banner` (L…«kOffline»): 40 px, radius 14, `#8A5A12`,
              // `0 10px 20px -12px rgba(8,24,32,.6)`, white wifi-off 15 px, gap 9, padding 0 14, 12.5/800 white.
              child: Container(
                width: double.infinity,
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF8A5A12),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color.fromRGBO(8, 24, 32, .6),
                      offset: const Offset(0, 10),
                      blurRadius: onbBlur(20),
                      spreadRadius: -12,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        tekst ?? copy,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BergenTokens.text(
                          12.5,
                          weight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}
