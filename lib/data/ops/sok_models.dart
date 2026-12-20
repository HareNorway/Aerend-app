/// Search results for the Bergen Søk screen (AGIL-1 v2 Phase 3), mapped from
/// the app's existing `search-store` / `search-product` endpoints.
class SokButikk {
  const SokButikk({
    required this.id,
    required this.name,
    this.category,
    this.etaMinutes,
    this.rating,
    this.feeText,
    this.bannerUrl,
    this.open = true,
    this.paused = false,
    this.reopensAt,
  });

  final int id;
  final String name;
  final String? category;
  final int? etaMinutes;
  final String? rating;
  final String? feeText;
  final String? bannerUrl;
  final bool open;

  /// T1 ORD-12: paused in ops (`ops_availability`); [open] is false then too.
  final bool paused;

  /// «HH:MM» when the pause ends (`reopens_at`), else null.
  final String? reopensAt;
}

class SokProdukt {
  const SokProdukt({
    required this.id,
    required this.name,
    required this.storeId,
    required this.storeName,
    required this.price,
    this.imageUrl,
    this.wasPrice,
  });

  final int id;
  final String name;
  final int storeId;
  final String storeName;
  final double price;
  final String? imageUrl;
  final double? wasPrice;
}

class SokTreff {
  const SokTreff({
    this.butikker = const [],
    this.produkter = const [],
    this.feilet = false,
  });

  final List<SokButikk> butikker;
  final List<SokProdukt> produkter;

  /// V3-P9-02: the server never answered (both halves failed). Empty, but
  /// not «Ingen treff»: Søk says it could not search and offers a retry.
  final bool feilet;

  int get total => butikker.length + produkter.length;
  bool get isEmpty => total == 0;

  /// The hits of a wish's words in one list (design `sokVals`): the first
  /// word's hits first, each shop or product once, 4 shops and 6 products.
  static SokTreff flett(List<SokTreff> deler) {
    final b = <int>{}, p = <int>{};
    return SokTreff(
      feilet: deler.isNotEmpty && deler.every((d) => d.feilet),
      butikker: [
        for (final d in deler)
          for (final x in d.butikker)
            if (b.add(x.id)) x,
      ].take(4).toList(),
      produkter: [
        for (final d in deler)
          for (final x in d.produkter)
            if (p.add(x.id)) x,
      ].take(6).toList(),
    );
  }
}

/// One "Populært nå" row: the term and how many were ordered this week
/// (null when the backend only sent the term).
class SokTrend {
  const SokTrend(this.term, [this.count]);

  final String term;
  final int? count;
}
