import 'dart:async';

import 'package:flutter/services.dart';
// The package's own test seam (`@visibleForTesting assetManifest`).
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as gf;

/// Perf plan Step 7 (C6): the app now ships its text fonts (`assets/google_fonts/`).
///
/// Left alone, every widget test would start loading those real fonts half-way through a test (google_fonts finds
/// them in the test asset bundle), and text would change size under the test: positions, taps and overflow checks
/// would depend on when the load landed. The tests were written against the test font, so by default google_fonts
/// sees no bundled fonts here — exactly the test environment from before the fonts were added.
///
/// A test that wants the real bundled fonts (`test/perf/bundled_fonts_test.dart`) calls [useBundledFontsInTest].
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  gf.assetManifest = const _NoBundledFonts();
  await testMain();
}

/// Lets google_fonts read the real asset manifest again (for this test file only: each file is its own isolate).
void useBundledFontsInTest() {
  gf.assetManifest = null;
  gf.clearCache();
}

class _NoBundledFonts implements AssetManifest {
  const _NoBundledFonts();

  @override
  List<String> listAssets() => const [];

  @override
  List<AssetMetadata>? getAssetVariants(String key) => null;
}
