import 'feed_media.dart';

/// Partner Feed Step 9 (spec §4.3 / §7, contracts §4b): what a feed item
/// gains when the app announces `X-Feed-Features: offer_posts` — the post's
/// kind, the offer's live price block, every picture and where a tap goes.
/// Every field is optional: a feed without them parses as a product post.

/// One picture (or video) of a post, ready to load.
class FeedMediaItem {
  const FeedMediaItem({
    required this.position,
    this.url,
    this.resourceType = 'image',
    this.width,
    this.height,
    this.durationMs,
  });

  final int position;

  /// Null when the feed could not build one (the card keeps its tint).
  final String? url;
  final String resourceType;
  final int? width;
  final int? height;
  final int? durationMs;

  bool get isVideo => resourceType == 'video';

  static FeedMediaItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final url = json['url'];
    return FeedMediaItem(
      position: _int(json['position']) ?? 0,
      url: url is String && url.trim().isNotEmpty ? url.trim() : null,
      resourceType: '${json['resource_type'] ?? 'image'}',
      width: _int(json['width']),
      height: _int(json['height']),
      durationMs: _int(json['duration_ms']),
    );
  }
}

/// The offer behind an offer post, as the feed reads it at load time.
class FeedOffer {
  const FeedOffer({
    required this.id,
    this.title = '',
    this.offerPriceOre,
    this.referencePriceOre,
    this.percent,
    this.startsAt,
    this.endsAt,
    this.productCount = 1,
    this.state = stateActive,
    this.ordinaryPriceOre,
  });

  static const String stateUpcoming = 'upcoming';
  static const String stateActive = 'active';
  static const String statePaused = 'paused';
  static const String stateEnded = 'ended';

  final String id;

  /// The store's own name for the offer (for a one-product offer made in the
  /// Partner app, the product's name).
  final String title;

  /// The lowest offer price («fra» it when there are several products).
  final int? offerPriceOre;

  /// The before-price (spec §4.3) — only when every shown product has one.
  final int? referencePriceOre;

  /// Whole per cent off the before-price, rounded down; null without one.
  final int? percent;

  /// Not in the feed payload today (contracts §4b); read when it comes.
  final DateTime? startsAt;
  final DateTime? endsAt;
  final int productCount;

  /// upcoming | active | paused | ended.
  final String state;

  /// The lowest ordinary price: what «Tilbudet er over» shows.
  final int? ordinaryPriceOre;

  bool get several => productCount > 1;
  bool get ended => state == stateEnded;
  bool get upcoming => state == stateUpcoming;

  /// The struck before-price and the percentage are shown only together, and
  /// only when the before-price is higher than the offer price (§4.3).
  bool get showsBefore {
    final ref = referencePriceOre, price = offerPriceOre;
    return ref != null && price != null && ref > price;
  }

  /// The `−21 %` pill: with the before-price, and never `−0 %` (the
  /// percentage is rounded down, so a small saving can floor to 0).
  bool get showsPercent => showsBefore && percent != null && percent! > 0;

  static FeedOffer? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = '${json['id'] ?? ''}';
    if (id.isEmpty) return null;
    return FeedOffer(
      id: id,
      title: '${json['title'] ?? ''}',
      offerPriceOre: _int(json['offer_price_ore']),
      referencePriceOre: _int(json['reference_price_ore']),
      percent: _int(json['percent']),
      startsAt: _date(json['starts_at']),
      endsAt: _date(json['ends_at']),
      productCount: _int(json['product_count']) ?? 1,
      state: '${json['state'] ?? stateActive}',
      ordinaryPriceOre: _int(json['ordinary_price_ore']),
    );
  }
}

/// Where a tap on the post goes: the product, or the store's offer section.
class FeedProductLink {
  const FeedProductLink({required this.storeId, this.productId, this.offerSection = false});

  final int storeId;
  final int? productId;
  final bool offerSection;

  static FeedProductLink? fromJson(Object? json) {
    if (json is! Map) return null;
    final store = int.tryParse('${json['store_id'] ?? ''}') ?? 0;
    if (store == 0) return null;
    final product = int.tryParse('${json['product_id'] ?? ''}');
    return FeedProductLink(
      storeId: store,
      productId: product != null && product > 0 ? product : null,
      offerSection: json['offer_section'] == true,
    );
  }
}

/// The four fields together, shared by [FeedTabItem] and [FeedPost].
class FeedPostExtras {
  const FeedPostExtras({this.kind = kindProduct, this.offer, this.mediaItems = const [], this.productLink});

  static const String kindProduct = 'product';
  static const String kindOffer = 'offer';
  static const FeedPostExtras none = FeedPostExtras();

  final String kind;
  final FeedOffer? offer;

  /// At most four, in order.
  final List<FeedMediaItem> mediaItems;
  final FeedProductLink? productLink;

  /// A post from an offer that the app can draw (it has its offer).
  bool get isOffer => kind == kindOffer && offer != null;

  factory FeedPostExtras.fromJson(Map<String, dynamic> json) {
    final raw = json['media_items'];
    final items = <FeedMediaItem>[
      if (raw is List)
        for (final m in raw)
          if (FeedMediaItem.fromJson(m) case final item?) item,
    ]..sort((a, b) => a.position.compareTo(b.position));
    return FeedPostExtras(
      kind: json['kind'] == kindOffer ? kindOffer : kindProduct,
      offer: FeedOffer.fromJson(json['offer']),
      mediaItems: items.take(4).toList(growable: false),
      productLink: FeedProductLink.fromJson(json['product_link']),
    );
  }

  /// The picture a one-picture surface shows: the old `media` when it has
  /// one, else the first of [mediaItems] (an offer's picture that is not one
  /// of the app's Cloudinary assets leaves `media` empty).
  String? coverUrl(FeedMedia media, String cloudName) {
    if (media.cloudinaryPublicId.isNotEmpty) {
      return media.isVideo ? media.posterUrl(cloudName) : media.cloudinaryUrl(cloudName);
    }
    for (final m in mediaItems) {
      if (m.url != null && !m.isVideo) return m.url;
    }
    return null;
  }
}

/// A bad date is no date: one odd item must not fail the whole page.
DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v'.trim());

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
