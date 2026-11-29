import '../../../data/feed/feed_post.dart';
import '../../../data/feed/feed_tab_item.dart';
import 'feed_tilbud.dart';

/// Debug harness only (`kunde_state.json` key `feedFikse`, Partner Feed
/// Step 9): offer posts as the feed would send them, for the states real data
/// cannot reach on demand — built through `FeedTabItem.fromJson`, so they go
/// through the same parsing as the server's.
///
/// Names: `t1` one product with a before-price · `t2` six products, four
/// pictures, «fra» · `t4` no before-price · `siste` last day («Slutter i kveld»)
/// · `kommende` upcoming («Gjelder 2.–4. des») · `over` ended («Tilbudet er
/// over», only in the post page — the stream never shows it).
abstract final class FeedTilbudFikse {
  static const List<String> alle = ['t1', 't2', 't4', 'siste', 'kommende', 'over'];

  static FeedTabItem item(
    String navn, {
    int butikkId = 95,
    String butikkNavn = 'Red Sun (Test)',
    int? produktId,
    List<String> bilder = const [],
    DateTime? naa,
  }) =>
      FeedTabItem.fromJson(json(navn, butikkId: butikkId, butikkNavn: butikkNavn, produktId: produktId, bilder: bilder, naa: naa));

  static FeedPost post(
    String navn, {
    int butikkId = 95,
    String butikkNavn = 'Red Sun (Test)',
    int? produktId,
    List<String> bilder = const [],
    DateTime? naa,
  }) =>
      FeedPost.fromJson(json(navn, butikkId: butikkId, butikkNavn: butikkNavn, produktId: produktId, bilder: bilder, naa: naa));

  /// An Oslo wall-clock time as UTC.
  static DateTime _osloUtc(DateTime naa, int dager, int time, int min) {
    final o = FeedTilbud.oslo(naa);
    final offset = DateTime.utc(o.year, o.month, o.day, o.hour, o.minute, o.second).difference(naa.toUtc());
    final d = DateTime.utc(o.year, o.month, o.day + dager, time, min);
    return d.subtract(Duration(minutes: (offset.inSeconds / 60).round()));
  }

  static Map<String, dynamic> json(
    String navn, {
    int butikkId = 95,
    String butikkNavn = 'Red Sun (Test)',
    int? produktId,
    List<String> bilder = const [],
    DateTime? naa,
  }) {
    final n = naa ?? FeedTilbud.klokke();
    final o = FeedTilbud.oslo(n);
    final (tittel, tekst, antall, pris, foer, pst, ordinaer, state) = switch (navn) {
      't2' => ('Favorittuke', 'Seks favoritter til lavere pris hele uka.', 6, 11900, null, null, 14900, 'active'),
      't4' => ('Laks teriyaki', 'Glasert laks med ris og sesam.', 1, 12900, null, null, 14900, 'active'),
      'siste' => ('Maki-miks 12 biter', 'Siste sjanse i dag.', 1, 9900, 12900, 23, 12900, 'active'),
      'kommende' => ('Helgemeny', 'Fra fredag: helgemenyen til ny pris.', 1, 15900, 19900, 20, 19900, 'upcoming'),
      'over' => ('Skrei-filet 400 g', 'Fersk skrei fra Lofoten.', 1, 14900, 18900, 21, 18900, 'ended'),
      _ => ('Skrei-filet 400 g', 'Fersk skrei fra Lofoten.', 1, 14900, 18900, 21, 18900, 'active'),
    };
    final DateTime? start;
    final DateTime slutt;
    switch (navn) {
      case 'siste':
        start = null;
        slutt = o.hour < 21 ? _osloUtc(n, 0, 22, 0) : _osloUtc(n, 0, 23, 30);
      case 'kommende':
        start = _osloUtc(n, 3, 16, 0);
        slutt = _osloUtc(n, 5, 22, 0);
      case 'over':
        start = null;
        slutt = n.toUtc().subtract(const Duration(hours: 2));
      default:
        start = null;
        slutt = _osloUtc(n, 4, 22, 0);
    }
    final vist = navn == 't2' ? bilder.take(4).toList() : bilder.take(1).toList();
    final media = [
      for (var i = 0; i < vist.length; i++)
        {'position': i, 'url': vist[i], 'resource_type': 'image', 'width': null, 'height': null, 'duration_ms': null},
    ];
    final id = 'fikse-$navn';
    return {
      'id': id,
      'publisher': {'type': 'store', 'name': butikkNavn, 'logo_url': null},
      'store': {'id': '$butikkId', 'name': butikkNavn, 'slug': 'butikk-$butikkId', 'is_following': false},
      'post_type': 'tilbud',
      'category': 'restaurant',
      'headline': tittel,
      'caption': tekst,
      'bydel': 'Bryggen',
      'media': {
        'cloudinary_public_id': '',
        'cloudinary_version': '',
        'format': 'jpg',
        'width': 0,
        'height': 0,
        'resource_type': 'image',
        'duration_ms': null,
        'thumbnail_public_id': null,
      },
      'like_count': 4,
      'comment_count': 0,
      'is_liked': false,
      'published_at': n.toUtc().subtract(const Duration(minutes: 40)).toIso8601String(),
      'store_product_id': null,
      'price_ore': null,
      'kind': 'offer',
      'offer': {
        'id': 'fikse-$navn',
        'title': tittel,
        'offer_price_ore': pris,
        'reference_price_ore': foer,
        'percent': pst,
        if (start != null) 'starts_at': start.toIso8601String(),
        'ends_at': slutt.toIso8601String(),
        'product_count': antall,
        'state': state,
        'ordinary_price_ore': ordinaer,
      },
      'media_items': media,
      'product_link': {
        'store_id': '$butikkId',
        'product_id': antall == 1 && produktId != null ? '$produktId' : null,
        'offer_section': antall > 1,
      },
    };
  }
}
