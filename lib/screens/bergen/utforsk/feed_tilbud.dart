import 'package:aerend_insights/aerend_insights.dart' show Insights;
import 'package:flutter/widgets.dart';

import '../../../data/feed/feed_offer.dart';
import '../../../networking/feed/feed_attribution.dart';
import '../kit/bergen_cart.dart';
import '../kit/bergen_routes.dart';
import 'utforsk_copy.dart';

/// Partner Feed Step 9 (spec §4.3, §4.5, §7): the texts of an offer post's
/// price block and end line, in Europe/Oslo, and where its taps go.
abstract final class FeedTilbud {
  /// The clock the end line reads (tests and the `feedKlokke` harness key pin it).
  static DateTime Function() klokke = DateTime.now;

  /// [t] as an Oslo wall-clock time: a UTC [DateTime] whose fields are Oslo's
  /// (so the device's own zone can never shift the day or the weekday).
  /// EU rule: summer time from the last Sunday of March 01:00 UTC to the last
  /// Sunday of October 01:00 UTC — no time-zone database needed.
  static DateTime oslo(DateTime t) {
    final u = t.toUtc();
    final start = DateTime.utc(u.year, 3, _sisteSondag(u.year, 3), 1);
    final slutt = DateTime.utc(u.year, 10, _sisteSondag(u.year, 10), 1);
    final sommer = !u.isBefore(start) && u.isBefore(slutt);
    final v = u.add(Duration(hours: sommer ? 2 : 1));
    return DateTime.utc(v.year, v.month, v.day, v.hour, v.minute, v.second);
  }

  static int _sisteSondag(int year, int month) {
    final last = DateTime.utc(year, month + 1, 0);
    return last.day - (last.weekday % 7);
  }

  static bool _sammeDag(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// An end at exactly 00:00 belongs to the day before (an offer «til søndag»
  /// ends at midnight Sunday night).
  static DateTime _sluttDag(DateTime osloSlutt) =>
      osloSlutt.hour == 0 && osloSlutt.minute == 0 ? osloSlutt.subtract(const Duration(minutes: 1)) : osloSlutt;

  static String _kl(DateTime t) {
    if (t.hour == 0 && t.minute == 0) return '24:00';
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  /// The end line under the price: «Tilbudet er over» (ended), «Gjelder 27.–29. nov»
  /// (upcoming, when the start is known), «Slutter i kveld 22:00» (ends today in
  /// Oslo), «Gjelder til søn 29. nov»; null for an offer without an end.
  static String? sluttLinje(FeedOffer o, {DateTime? naa}) {
    if (o.ended) return UtforskCopy.a1_feed_tilbud_over;
    final endsAt = o.endsAt;
    if (endsAt == null) return null;
    final slutt = oslo(endsAt);
    final dag = _sluttDag(slutt);
    final startsAt = o.startsAt;
    if (o.upcoming && startsAt != null) {
      final start = oslo(startsAt);
      if (_sammeDag(start, dag)) return UtforskCopy.a1_feed_tilbud_gjelder_til(UtforskCopy.a1_feed_tilbud_dag(dag));
      return UtforskCopy.a1_feed_tilbud_gjelder_periode(UtforskCopy.a1_feed_tilbud_periode(start, dag));
    }
    final idag = oslo(naa ?? klokke());
    if (_sammeDag(dag, idag)) return UtforskCopy.a1_feed_tilbud_slutter_i_kveld(_kl(slutt));
    return UtforskCopy.a1_feed_tilbud_gjelder_til(UtforskCopy.a1_feed_tilbud_dag(dag));
  }

  /// `149` / `151,20` — kroner from øre, øre only when there are some.
  static String krTall(int ore) {
    final kr = ore ~/ 100, rest = ore % 100;
    return rest == 0 ? '$kr' : '$kr,${rest.toString().padLeft(2, '0')}';
  }

  /// `149 kr`.
  static String kr(int ore) => UtforskCopy.a1_feed_tilbud_kr(krTall(ore));

  /// The big price: the offer price, or the ordinary price once it is over (§4.5).
  static int? prisOre(FeedOffer o) => o.ended ? (o.ordinaryPriceOre ?? o.offerPriceOre) : o.offerPriceOre;

  /// Where a tap on an offer post goes (spec §7): one product → the store's
  /// page on that product (its sheet shows the live price — the offer price);
  /// several → the store's page at its Tilbud section; an offer that is over →
  /// the product, or the store without the section.
  static ({String rute, Map<String, String> args})? maal({
    required FeedOffer offer,
    FeedProductLink? lenke,
    int? butikkId,
    String butikkNavn = '',
  }) {
    final id = lenke?.storeId ?? butikkId ?? 0;
    if (id == 0) return null;
    final produkt = offer.several ? null : lenke?.productId;
    return (
      rute: '/bergen/butikk/$id',
      args: {
        'name': butikkNavn,
        if (produkt != null) 'product_id': '$produkt',
        if (produkt == null && !offer.ended && (offer.several || (lenke?.offerSection ?? false))) 'section': seksjonTilbud,
      },
    );
  }

  /// The Butikk route argument that opens the Tilbud orb and scrolls to it.
  static const String seksjonTilbud = 'tilbud';

  /// Tests see the push without a navigator.
  @visibleForTesting
  static void Function(String rute, Map<String, String> args)? aapnetTest;

  /// Open where [maal] points. The order that follows is counted on the post
  /// (`source_post_id`, T23): the link carries [postId] into the basket the
  /// same way the card's «Legg til» does.
  static Future<void> aapne(
    BuildContext context, {
    required String postId,
    required FeedOffer offer,
    FeedProductLink? lenke,
    int? butikkId,
    String butikkNavn = '',
  }) async {
    final m = maal(offer: offer, lenke: lenke, butikkId: butikkId, butikkNavn: butikkNavn);
    if (m == null) return;
    Insights.i.track('offer.opened', <String, Object?>{'offer_id': offer.id}); // Insights v1.0 Step 7
    final storeId = int.tryParse(m.rute.split('/').last) ?? 0;
    if (!offer.ended) FeedAttribution.remember(storeId: storeId, postId: postId);
    final test = aapnetTest;
    if (test != null) {
      test(m.rute, m.args);
      return;
    }
    await BergenRoutes.push<dynamic>(context, m.rute, arguments: <String, String>{...m.args, 'from': 'feed'});
  }

  /// «Legg i kurven» on a one-product offer: into the cart as today's card
  /// does (the price at checkout is the live one — the offer price), and the
  /// post is remembered for the order once it is in.
  static Future<bool> leggI(BuildContext context, {required String postId, required int storeId, required int productId}) async {
    final ok = await BergenCart.add(context, storeId: storeId, productId: productId);
    if (ok) FeedAttribution.remember(storeId: storeId, postId: postId);
    return ok;
  }
}
