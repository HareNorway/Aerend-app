import 'dart:io';

import 'package:aerend_customer/ui/kit/kfolelse.dart';
import 'package:aerend_customer/data/feed/cloudinary_url.dart';
import 'package:aerend_customer/data/feed/feed_media.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_bilde.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_perf.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Perf plan Step 7 (C7): the pictures' disk cache, their decode size and the width in Cloudinary URLs.
void main() {
  const sky = 'https://res.cloudinary.com/aerend';

  group('cloudinaryMedBredde (the URL builder)', () {
    test('adds w_<step>,c_limit to the picture\'s own transformations', () {
      expect(cloudinaryMedBredde('$sky/image/upload/f_auto,q_auto/v1712/feed/abc.jpg', 700), '$sky/image/upload/f_auto,q_auto,w_720,c_limit/v1712/feed/abc.jpg');
      // The uploaded thumbnail: no version in the URL.
      expect(cloudinaryMedBredde('$sky/image/upload/f_auto,q_auto/thumbs/abc.jpg', 1170), '$sky/image/upload/f_auto,q_auto,w_1440,c_limit/thumbs/abc.jpg');
      // A video's still frame is a picture.
      expect(cloudinaryMedBredde('$sky/video/upload/so_0,f_auto,q_auto/v9/clip.jpg', 300), '$sky/video/upload/so_0,f_auto,q_auto,w_320,c_limit/v9/clip.jpg');
    });

    test('a URL without transformations gets its own part, before the version or the folder', () {
      expect(cloudinaryMedBredde('$sky/image/upload/v1712/feed/abc.jpg', 100), '$sky/image/upload/w_160,c_limit/v1712/feed/abc.jpg');
      expect(cloudinaryMedBredde('$sky/image/upload/abc.png', 480), '$sky/image/upload/w_480,c_limit/abc.png');
      // A folder that looks a little like a transformation (`my_…`) is a folder.
      expect(cloudinaryMedBredde('$sky/image/upload/my_folder/abc.jpg', 480), '$sky/image/upload/w_480,c_limit/my_folder/abc.jpg');
    });

    test('is idempotent: a second call, also with another width, changes nothing', () {
      for (final u in ['$sky/image/upload/f_auto,q_auto/v1712/feed/abc.jpg', '$sky/image/upload/v1712/abc.jpg', '$sky/image/upload/abc.jpg', '$sky/video/upload/so_0,f_auto,q_auto/v9/clip.jpg']) {
        final en = cloudinaryMedBredde(u, 700);
        expect(en, isNot(u));
        expect(cloudinaryMedBredde(en, 700), en);
        expect(cloudinaryMedBredde(en, 1400), en, reason: 'no second width');
        expect('w_'.allMatches(en).length, 1);
        expect('c_limit'.allMatches(en).length, 1);
      }
    });

    test('keeps what was there: a URL with its own size or crop is left alone', () {
      for (final u in [
        '$sky/image/upload/w_300,f_auto/v1/abc.jpg',
        '$sky/image/upload/c_fill,h_200/v1/abc.jpg',
        '$sky/image/upload/f_auto/ar_1.0,c_thumb/v1/abc.jpg',
        '$sky/image/upload/t_feed_card/v1/abc.jpg',
        '$sky/image/upload/dpr_2.0,q_auto/abc.jpg',
      ]) {
        expect(cloudinaryMedBredde(u, 700), u);
      }
      // Other transformations stay, in their order; the query and the fragment too.
      expect(cloudinaryMedBredde('$sky/image/upload/e_sharpen,f_auto/q_auto/v1/abc.jpg?x=1#y', 700), '$sky/image/upload/e_sharpen,f_auto,w_720,c_limit/q_auto/v1/abc.jpg?x=1#y');
    });

    test('never touches anything that is not a Cloudinary image upload URL', () {
      for (final u in [
        '',
        'abc.jpg',
        '/image/upload/abc.jpg',
        'https://commercial.ailogistics.no/storage/products/abc.jpg',
        'https://example.com/image/upload/f_auto,q_auto/v1/abc.jpg',
        'https://res.cloudinary.com.evil.example/aerend/image/upload/abc.jpg',
        // A video stream, a raw file, a fetched or private picture, a signed URL.
        '$sky/video/upload/f_auto,q_auto/v9/clip.mp4',
        '$sky/video/upload/v9/clip.m3u8',
        '$sky/raw/upload/v1/doc.pdf',
        '$sky/image/fetch/f_auto/https://example.com/a.jpg',
        '$sky/image/private/v1/abc.jpg',
        '$sky/image/upload/s--Ai4Znfl3--/f_auto/v1/abc.jpg',
        // An unknown part before the version.
        '$sky/image/upload/noe_rart/v1/abc.jpg',
        '$sky/image/upload/',
      ]) {
        expect(cloudinaryMedBredde(u, 700), u, reason: u);
      }
      expect(cloudinaryMedBredde('$sky/image/upload/abc.jpg', null), '$sky/image/upload/abc.jpg');
      expect(cloudinaryMedBredde('$sky/image/upload/abc.jpg', 0), '$sky/image/upload/abc.jpg');
      expect(cloudinaryMedBredde('$sky/image/upload/abc.jpg', double.nan), '$sky/image/upload/abc.jpg');
    });

    test('the width goes up to the next of a few steps', () {
      expect(cloudinaryBreddeTrinn, [160, 320, 480, 720, 1080, 1440, 2160]);
      expect([1, 160, 161, 320, 400, 720, 721, 1080, 1170, 1290, 1440, 1600, 5000].map(cloudinaryBreddeFor), [160, 160, 320, 320, 480, 720, 1080, 1080, 1440, 1440, 1440, 2160, 2160]);
    });

    test('the feed\'s own URLs: a picture and a poster get the width, a video stream does not', () {
      const bilde = FeedMedia(cloudinaryPublicId: 'feed/abc', cloudinaryVersion: '1712', format: 'jpg', width: 3000, height: 2000, resourceType: 'image');
      const video = FeedMedia(cloudinaryPublicId: 'feed/klipp', cloudinaryVersion: '9', format: 'mp4', width: 1080, height: 1920, resourceType: 'video');
      expect(cloudinaryMedBredde(bilde.cloudinaryUrl('aerend'), 1170), '$sky/image/upload/f_auto,q_auto,w_1440,c_limit/v1712/feed/abc.jpg');
      expect(cloudinaryMedBredde(video.posterUrl('aerend'), 1170), '$sky/video/upload/so_0,f_auto,q_auto,w_1440,c_limit/v9/feed/klipp.jpg');
      expect(cloudinaryMedBredde(video.cloudinaryUrl('aerend'), 1170), video.cloudinaryUrl('aerend'));
    });
  });

  group('BergenBilde', () {
    const url = 'https://commercial.ailogistics.no/storage/products/abc.jpg';
    tearDown(() => BergenBilde.diskCache = false);

    test('in tests the disk cache is off: the provider is the one Image.network makes', () {
      expect(BergenBilde.diskCache, isFalse);
      final gammel = Image.network(url, cacheWidth: 300).image as ResizeImage;
      final ny = BergenBilde.nett(url, cacheWidth: 300).image as ResizeImage;
      expect(ny.imageProvider, gammel.imageProvider);
      expect(ny.imageProvider, isA<NetworkImage>());
      expect((ny.width, ny.height, ny.policy, ny.allowUpscaling), (gammel.width, gammel.height, gammel.policy, gammel.allowUpscaling));
      expect(BergenBilde.nett(url).image, Image.network(url).image, reason: 'no decode size: the bare provider');
    });

    test('with the disk cache the same picture comes through cached_network_image, decoded at the same size', () {
      BergenBilde.diskCache = true;
      final p = BergenBilde.kilde(url, cacheWidth: 300) as ResizeImage;
      expect(p.imageProvider, isA<CachedNetworkImageProvider>());
      expect((p.imageProvider as CachedNetworkImageProvider).url, url);
      expect((p.width, p.height), (300, null));
      expect(BergenBilde.kilde(url), isA<CachedNetworkImageProvider>());
      // Two places that show one picture at one size share one decoded copy (the flight into the basket).
      final a = BergenBilde.kilde(url, cacheWidth: 300) as ResizeImage, b = BergenBilde.nett(url, cacheWidth: 300).image as ResizeImage;
      expect(a.imageProvider, b.imageProvider);
    });

    test('a Cloudinary picture is asked for at the width it is decoded at; any other URL is used as it is', () {
      BergenBilde.diskCache = true;
      const c = 'https://res.cloudinary.com/aerend/image/upload/f_auto,q_auto/v1/abc.jpg';
      final p = (BergenBilde.kilde(c, cacheWidth: 1170) as ResizeImage).imageProvider as CachedNetworkImageProvider;
      expect(p.url, 'https://res.cloudinary.com/aerend/image/upload/f_auto,q_auto,w_1440,c_limit/v1/abc.jpg');
      expect((BergenBilde.kilde(c) as CachedNetworkImageProvider).url, c, reason: 'no decode size, no width');
      expect(BergenBilde.url(url, 1170), url);
      expect(BergenBilde.url(c, 120), 'https://res.cloudinary.com/aerend/image/upload/f_auto,q_auto,w_160,c_limit/v1/abc.jpg');
    });

    test('the widget is Image.network\'s: fit, alignment, size, error builder, gapless, semantics', () {
      Widget feil(BuildContext c, Object e, StackTrace? s) => const SizedBox();
      final i = BergenBilde.nett(url, fit: BoxFit.contain, alignment: const Alignment(0, -.2), width: 28, height: 64, errorBuilder: feil, gaplessPlayback: true, semanticLabel: 'Logo', excludeFromSemantics: true);
      expect((i.fit, i.alignment, i.width, i.height, i.errorBuilder, i.gaplessPlayback, i.semanticLabel, i.excludeFromSemantics), (BoxFit.contain, const Alignment(0, -.2), 28.0, 64.0, feil, true, 'Logo', true));
      final n = Image.network(url), b = BergenBilde.nett(url);
      expect((b.fit, b.alignment, b.repeat, b.filterQuality, b.gaplessPlayback, b.isAntiAlias, b.matchTextDirection, b.excludeFromSemantics, b.loadingBuilder),
          (n.fit, n.alignment, n.repeat, n.filterQuality, n.gaplessPlayback, n.isAntiAlias, n.matchTextDirection, n.excludeFromSemantics, n.loadingBuilder),
          reason: 'the defaults are Image.network\'s: no placeholder');
      // V3-P2: the one difference is the 300 ms fade-in (P2 off: none, as Image.network).
      expect(b.frameBuilder, BergenBilde.inn);
      KFolelse.sett(const {'folP2': false}, ombygg: false);
      final av = BergenBilde.nett(url);
      KFolelse.sett(const {}, ombygg: false);
      expect(av.frameBuilder, n.frameBuilder);
    });

    testWidgets('a picture that cannot be read shows the place\'s own fallback, as before', (t) async {
      await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: BergenBilde.nett(url, cacheWidth: 300, errorBuilder: (_, _, _) => const Text('reserve')),
      ));
      await t.pumpAndSettle();
      expect(find.text('reserve'), findsOneWidget);
    });

    testWidgets('bredde: a sized picture is decoded at its own size, in steps, never above the old value', (t) async {
      t.view.physicalSize = const Size(1170, 2532);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      late BuildContext c;
      await t.pumpWidget(Builder(builder: (context) {
        c = context;
        return const SizedBox();
      }));
      final gammel = BergenPerf.decodeWidth;
      expect(gammel, inInclusiveRange(1080, 1600), reason: 'the width of the screen in device pixels');
      expect(BergenBilde.bredde(c, 28), 320, reason: 'a 28 px logo: 28 × 2 (a wide photo covering a square) × 3 = 168 → 320');
      expect(BergenBilde.bredde(c, 52), 320);
      expect(BergenBilde.bredde(c, 64), 480);
      expect(BergenBilde.bredde(c, 82, h: 64), 480);
      expect(BergenBilde.bredde(c, 170, h: 127.5), 1080, reason: 'a 4:3 tile, cover');
      expect(BergenBilde.bredde(c, 100, contain: true), 320, reason: 'contain: the box\'s own width');
      expect(BergenBilde.bredde(c, 390), gammel, reason: 'never more than before');
      expect(BergenBilde.bredde(c, double.infinity), gammel, reason: 'an unknown size is the old value');
      expect(BergenBilde.bredde(c, 0), gammel);
    });
  });

  test('no Bergen screen reads a picture straight from the network', () {
    final funn = <String>[];
    for (final dir in ['lib/screens/bergen', 'lib/screens/common/home/bergen']) {
      for (final f in Directory(dir).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final sti = f.path.replaceAll('\\', '/');
        if (sti.endsWith('kit/bergen_bilde.dart')) continue;
        final linjer = f.readAsLinesSync();
        for (var i = 0; i < linjer.length; i++) {
          final l = linjer[i];
          if (l.trimLeft().startsWith('//')) continue;
          if (RegExp(r'(?<![\w.])Image\.network\(|(?<![\w.])NetworkImage\(').hasMatch(l)) funn.add('$sti:${i + 1}');
        }
      }
    }
    expect(funn, isEmpty, reason: 'use BergenBilde.nett / BergenBilde.kilde (the disk cache)');
  });
}
