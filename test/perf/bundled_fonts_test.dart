import 'dart:async';
import 'dart:io';

import 'package:aerend_customer/theme/bergen_tokens.dart';
import 'package:aerend_customer/theme/bundled_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../flutter_test_config.dart';

/// Perf plan Step 7 (C6): the fonts ship with the app and nothing is fetched at run time.
///
/// With fetching off, google_fonts throws for a font that is not among the assets — so building every
/// family × weight the code can ask for, and waiting for the loads, proves each one resolves to a bundled file.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Every `GoogleFonts.<family>(` the app calls, by the name in the source.
  final families = <String, TextStyle Function({FontWeight? fontWeight})>{
    'plusJakartaSans': ({fontWeight}) => GoogleFonts.plusJakartaSans(fontWeight: fontWeight),
    'inter': ({fontWeight}) => GoogleFonts.inter(fontWeight: fontWeight),
    'ibmPlexMono': ({fontWeight}) => GoogleFonts.ibmPlexMono(fontWeight: fontWeight),
    'jetBrainsMono': ({fontWeight}) => GoogleFonts.jetBrainsMono(fontWeight: fontWeight),
  };

  /// The weights each family is asked for. Plus Jakarta Sans, Inter and IBM Plex Mono sit behind helpers that
  /// take any weight, so they must cover every weight written in `lib/`; JetBrains Mono is only called with
  /// none (400) or 500.
  const anyWeight = [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700, FontWeight.w800, FontWeight.w900];
  final asked = <String, List<FontWeight>>{
    'plusJakartaSans': anyWeight,
    // Inter's helpers are never given 900 (the only w900 literals go to Plus Jakarta Sans: `aoText`, `_sans`).
    'inter': const [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700, FontWeight.w800],
    // The receipt's mono (`kvMono`) is asked for 500–700; 400 is bundled for a call without a weight.
    'ibmPlexMono': const [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700],
    'jetBrainsMono': const [FontWeight.w400, FontWeight.w500],
  };

  /// The app's Dart sources (comments dropped).
  String kilde() {
    final b = StringBuffer();
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final l in f.readAsLinesSync()) {
        final t = l.trimLeft();
        if (t.startsWith('//')) continue;
        b.writeln(l);
      }
    }
    return b.toString();
  }

  setUp(() {
    useBundledFontsInTest();
    GoogleFonts.config.allowRuntimeFetching = true;
  });

  test('install() turns run-time fetching off', () {
    BundledFonts.install();
    expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
    BundledFonts.install(); // once is enough; a second call changes nothing
    expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
  });

  test('every family and weight the code asks for loads from the bundled files, with fetching off', () async {
    GoogleFonts.config.allowRuntimeFetching = false;
    for (final e in asked.entries) {
      for (final w in e.value) {
        final style = families[e.key]!(fontWeight: w);
        await expectLater(GoogleFonts.pendingFonts([style]), completes, reason: '${e.key} $w is not bundled');
      }
      // A call without a weight (the theme's text theme, `GoogleFonts.x().fontFamily`) is the regular file.
      await expectLater(GoogleFonts.pendingFonts([families[e.key]!()]), completes, reason: '${e.key} regular');
    }
    // The app's own two helpers and the theme's text theme, as the screens build them.
    await expectLater(
      GoogleFonts.pendingFonts([
        BergenTokens.display(28),
        BergenTokens.text(15),
        BergenTokens.text(13, weight: FontWeight.w500),
        ...GoogleFonts.plusJakartaSansTextTheme(ThemeData.light().textTheme).styles,
      ]),
      completes,
    );
  });

  test('each bundled file is one the package looks up, and each family has its licence', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final fonts = manifest.listAssets().where((a) => a.startsWith('assets/google_fonts/') && a.endsWith('.ttf')).toList()..sort();
    expect(fonts, [
      for (final w in ['Bold', 'Medium', 'Regular', 'SemiBold']) 'assets/google_fonts/IBMPlexMono/IBMPlexMono-$w.ttf',
      for (final w in ['Bold', 'ExtraBold', 'Medium', 'Regular', 'SemiBold']) 'assets/google_fonts/Inter/Inter-$w.ttf',
      for (final w in ['Medium', 'Regular']) 'assets/google_fonts/JetBrainsMono/JetBrainsMono-$w.ttf',
      for (final w in ['Bold', 'ExtraBold', 'Medium', 'Regular', 'SemiBold']) 'assets/google_fonts/PlusJakartaSans/PlusJakartaSans-$w.ttf',
    ]);
    for (final f in BundledFonts.families) {
      expect(await rootBundle.loadString('assets/google_fonts/$f/OFL.txt'), contains('SIL OPEN FONT LICENSE'), reason: f);
    }
  });

  test('the code asks for no other family, and writes no weight or style outside the bundled set', () {
    final s = kilde();
    // Families: every `GoogleFonts.<name>` in lib/ is one of the four (or their text theme / the package's own API).
    final used = RegExp(r'GoogleFonts\.(\w+)').allMatches(s).map((m) => m.group(1)!).toSet();
    expect(
      used.difference({...families.keys, 'plusJakartaSansTextTheme', 'pendingFonts', 'config'}),
      isEmpty,
      reason: 'a new Google font family: bundle its files under assets/google_fonts/ and add it to this test',
    );
    // JetBrains Mono is only ever asked for the regular or 500.
    for (final m in RegExp(r'GoogleFonts\.jetBrainsMono\(([^;]*?)\)[,;.\s]').allMatches(s)) {
      final w = RegExp(r'fontWeight:\s*([\w.]+)').firstMatch(m.group(1)!)?.group(1);
      expect(w, anyOf(isNull, 'FontWeight.w400', 'FontWeight.w500'), reason: 'JetBrains Mono ${m.group(0)}');
    }
    // Weights: 100–300 are not bundled for any family, and nothing computes a weight.
    expect(RegExp(r'FontWeight\.(w100|w200|w300|lerp|values)\b').allMatches(s).map((m) => m.group(0)).toSet(), isEmpty,
        reason: 'a light weight is not bundled: add the file, or the text falls back to the default font');
    expect(RegExp(r'FontWeight\.w900').allMatches(s).length, lessThanOrEqualTo(6),
        reason: 'w900 is only bundled as Plus Jakarta Sans ExtraBold (its heaviest); a 900 for Inter needs Inter-Black.ttf');
    // Italic: no call hands google_fonts an italic style (the three italics in lib/ slant a loaded upright file).
    expect(RegExp(r'GoogleFonts\.\w+\([^;]*?fontStyle:').hasMatch(s), isFalse,
        reason: 'an italic through google_fonts needs the family\'s Italic file bundled');
  });

  // Last: google_fonts keeps a failed load among its pending ones.
  test('a weight that is not bundled is reported, not silently replaced (the guard works)', () async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final errors = <Object>[];
    // Inter Thin (100) is not shipped and nothing asks for it. The package also throws into the zone, so catch there too.
    await runZonedGuarded(() async {
      try {
        await GoogleFonts.pendingFonts([GoogleFonts.inter(fontWeight: FontWeight.w100)]);
      } catch (e) {
        errors.add(e);
      }
    }, (e, _) => errors.add(e));
    expect(errors, isNotEmpty);
  });
}

extension on TextTheme {
  List<TextStyle> get styles => [
        displayLarge, displayMedium, displaySmall, headlineLarge, headlineMedium, headlineSmall, titleLarge, titleMedium,
        titleSmall, bodyLarge, bodyMedium, bodySmall, labelLarge, labelMedium, labelSmall,
      ].whereType<TextStyle>().toList();
}
