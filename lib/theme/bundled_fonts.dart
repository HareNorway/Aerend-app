import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_fonts/google_fonts.dart';

/// Perf plan Step 7 (C6): the text fonts ship with the app.
///
/// `google_fonts` looks for `<Family>-<Weight>.ttf` among the app's assets before it downloads anything, so the
/// files under `assets/google_fonts/` are used from the first frame: no download on a first launch, and no jump
/// from a fallback font to the real one. The files are the very ones the package downloaded before (same bytes,
/// checked against the package's own hashes), so nothing looks different.
///
/// Bundled: every weight the code asks for (the only weights written anywhere in `lib/` are 400–900):
///  * Plus Jakarta Sans 400, 500, 600, 700, 800 (a 900 request resolves to 800, the family's heaviest)
///  * Inter 400, 500, 600, 700, 800
///  * IBM Plex Mono 400, 500, 600, 700
///  * JetBrains Mono 400, 500
/// `test/perf/bundled_fonts_test.dart` fails when the code starts asking for a family or weight that is not here.
abstract final class BundledFonts {
  /// The folders under `assets/google_fonts/`, one per family, each with its `OFL.txt`.
  static const List<String> families = ['PlusJakartaSans', 'Inter', 'IBMPlexMono', 'JetBrainsMono'];

  static bool _installed = false;

  /// Call once at start-up, before the first text style is built.
  static void install() {
    if (_installed) return;
    _installed = true;
    // Everything the app uses is bundled: never fetch a font at run time.
    GoogleFonts.config.allowRuntimeFetching = false;
    // The fonts' licences (SIL OFL 1.1) appear with the app's other licences.
    LicenseRegistry.addLicense(() async* {
      for (final f in families) {
        try {
          yield LicenseEntryWithLineBreaks(['google_fonts ($f)'], await rootBundle.loadString('assets/google_fonts/$f/OFL.txt'));
        } catch (_) {}
      }
    });
  }
}
