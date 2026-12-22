import 'package:aerend_insights/aerend_insights.dart' show InsightsImpression;
import 'dart:async';

import 'dart:math' as math;

import '../aegil/aegil_guide.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../common/home/bergen/bergen_copy.dart' show BergenCopy;
import '../../../networking/ops/ops_butikk_api.dart';
import '../../../networking/ops/ops_customer_api.dart';
import '../../../data/points/points_rules.dart';
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../../../utils/utils.dart';
import '../../common/auth/launch/lf_css.dart' show CssShadow;
import '../../common/auth/onboarding_kit.dart';
import '../../common/home/bergen/bergen_home.dart';
import '../../common/home/bergen/bergen_kit.dart';
import '../../deliveryService/home/ds_home_store_list_pojo.dart';
import '../aegil/aegil_entry.dart';
import '../hjem/hjem_harness.dart';
import '../hjem/hjem_hjul.dart' show hjemHjulIkon;
import '../hjem/hjem_snart.dart' show kHjemKatNavn;
import '../kit/bergen_css.dart';
import '../kit/bergen_faner.dart';
import '../kit/bergen_kit.dart';
import '../kit/bergen_motion.dart';
import '../sok/sok_oversikt.dart' show SokIkon;
import 'kategori_kort.dart';
import 'kategori_modul.dart';
import 'kategori_produkt.dart';
import '../../../networking/ops/ops_kasse_api.dart';
import '../../../data/ops/kasse_models.dart';
import '../kit/bergen_cart.dart';
import 'kategori_utstilling.dart';
import 'klede_sheet.dart';
import 'produkt_sheet.dart';
import '../../../data/ops/butikk_models.dart';
import '../kit/laster_skjerm.dart';
import '../kit/laster_dra.dart';
import '../onboarding/onb_tips.dart';
import '../../../ui/kit/ae_haptic.dart';
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';

/// Copy for the Kategori screen (L5910–6135), NO and EN.
abstract final class KatCopy {
  static bool get _en => resolveSelectedLanguage() == 'en';
  static String _t(String no, String en) => _en ? en : no;

  static String apne(String n) => _t('$n åpne nå · Bergen', '$n open now · Bergen');
  static String get butikker => _t('Butikker', 'Stores');
  static String get produkter => _t('Produkter', 'Products');
  static String get bilde => _t('Bestill fra bilde', 'Order from a photo');
  static String get fApen => _t('Åpen nå', 'Open now');
  static String get fGratis => _t('Gratis levering', 'Free delivery');
  static String get fRask => _t('Under 30 min', 'Under 30 min');
  static String get fTopp => _t('Topprangert', 'Top rated');
  static String sokI(String kat) => _t('Søk i $kat', 'Search $kat');
  static String minutter(int m) => _t('$m min', '$m min');
  static String get populaer => _t('POPULÆR NÅ', 'POPULAR NOW');
  static String get mestKjopt => _t('Mest kjøpt', 'Most bought');
  static String get tilbud => _t('Tilbud', 'Offer');
  static String get ny => _t('Ny', 'New');
  static String get tomt => _t('Ingen butikker her ennå.', 'No stores here yet.');
  static String get tomtSok => _t('Ingen treff.', 'No matches.');
  static String get tomtProdukter =>
      _t('Ingen produkter her ennå.', 'No products here yet.');

  /// `katUnder` for the wheel's five slots.
  static String under(int k) => [
    _t('Bergens beste kjøkken — levert varmt til døra.', 'Bergen’s best kitchens — delivered hot to your door.'),
    _t('Fersk fangst fra Torget og skalldyr fra Nordnes.', 'Fresh catch from the Torget and shellfish from Nordnes.'),
    _t('Skandinavisk skreddersøm og vestlandsk ull.', 'Scandinavian tailoring and west-coast wool.'),
    _t('Ting som gjør stua til din — fra byens verksteder.', 'Things that make the living room yours — from the city’s workshops.'),
    _t('Gaver med mening, pakket inn og levert i kveld.', 'Gifts that mean something, wrapped and delivered tonight.'),
  ][k];

  /// `UNDER` — the sub-category names per slot.
  static List<String> underKat(int k) => [
    [_t('Alle', 'All'), 'Pizza', 'Sushi', 'Burger', _t('Asiatisk', 'Asian'), _t('Bakeri', 'Bakery')],
    [_t('Alle', 'All'), _t('Fisk', 'Fish'), _t('Skalldyr', 'Shellfish'), _t('Grønt', 'Greens'), _t('Bakeri', 'Bakery'), _t('Kolonial', 'Grocery')],
    [_t('Alle', 'All'), _t('Klær', 'Clothes'), _t('Sko', 'Shoes'), _t('Vesker', 'Bags'), 'Vintage', 'Sport'],
    [_t('Alle', 'All'), _t('Møbler', 'Furniture'), _t('Lys', 'Lights'), _t('Tekstil', 'Textiles'), _t('Planter', 'Plants'), _t('Kjøkken', 'Kitchen')],
    [_t('Alle', 'All'), _t('Blomster', 'Flowers'), _t('Sjokolade', 'Chocolate'), _t('Bøker', 'Books'), _t('Smykker', 'Jewellery'), _t('Kort', 'Cards')],
  ][k];
}

/// `kategori` (L5910–6135 in `Ærend Kunde Launch.dc.html`) at
/// `/bergen/kategori/{slug}` (arguments: `slug`, and `id` / `name` / `fane`
/// when the caller knows them).
///
/// The category's tint over the teal page, "{n} åpne nå · Bergen", the title
/// with its sticker slapped on (`klask`), Butikker / Produkter, the
/// sub-category orbs and, below, the floating 3D cards. Scrolling folds the
/// hero away and slides the tabs up under the back button (`katKollaps`).
/// At the bottom: the filter chips and the orb that turns them into a search
/// field. Mote adds the week's exhibition above its shops; Gaver has its
/// own page (`Gaver-kategori`).
class KategoriScreen extends StatefulWidget {
  const KategoriScreen({
    super.key,
    this.slug,
    this.categoryId,
    this.name,
    this.api,
    this.customerApi,
  });

  final String? slug;
  final int? categoryId;
  final String? name;
  final OpsButikkApi? api;
  final OpsCustomerApi? customerApi;

  static const String filterOpen = 'apen';
  static const String filterFree = 'gratis';
  static const String filterFast = 'rask';
  static const String filterTop = 'topp';

  @override
  State<KategoriScreen> createState() => _KategoriScreenState();
}

/// The sub-category icons (`#g-…`), 24-unit paths.
final List<List<String>> _kUnderIkon = [
  [_gAlle, _gPizza, _gFisk, _gAlle, _gBlad, _gBok],
  [_gAlle, _gFisk, _gVintage, _gBlad, _gBok, _gVeske],
  [_gAlle, _gPlagg, _gSko, _gVeske, _gVintage, _gSport],
  [_gAlle, _gMobel, _gLys, _gPlagg, _gBlad, _gAlle],
  [_gAlle, _gBlomst, _gVeske, _gBok, _gVintage, _gBok],
];

/// What each sub-category looks for in a shop's or product's name.
const List<List<List<String>>> _kUnderOrd = [
  [[], ['pizza'], ['sushi'], ['burger'], ['thai', 'wok', 'asia', 'china', 'bangkok', 'nudel', 'sushi'], ['bakeri', 'bakst', 'kake', 'bolle', 'café', 'cafe']],
  [[], ['fisk'], ['skalldyr', 'reke', 'krabbe'], ['grønt', 'frukt'], ['bakeri', 'brød'], ['kolonial', 'dagligvare']],
  [[], ['klær', 'skjorte', 'jakke', 'genser'], ['sko'], ['veske'], ['vintage'], ['sport']],
  [[], ['møbel'], ['lys', 'lampe'], ['tekstil', 'pledd'], ['plante'], ['kjøkken']],
  [[], ['blomst'], ['sjokolade'], ['bok', 'bøker'], ['smykke'], ['kort']],
];

String _rekt(double x, double y, double w, double h, double r) =>
    'M${x + r} ${y}h${w - 2 * r}a$r $r 0 0 1 $r ${r}v${h - 2 * r}a$r $r 0 0 1 ${-r} ${r}h${-(w - 2 * r)}a$r $r 0 0 1 ${-r} ${-r}v${-(h - 2 * r)}a$r $r 0 0 1 $r ${-r}z';

final String _gAlle = _rekt(3.5, 3.5, 7, 7, 2) + _rekt(13.5, 3.5, 7, 7, 2) + _rekt(3.5, 13.5, 7, 7, 2) + _rekt(13.5, 13.5, 7, 7, 2);
final String _gPizza = 'M12 4l8 15H4z${SokIkon.sirkel(10, 13, 1.2)}${SokIkon.sirkel(14, 15.5, 1.2)}';
const String _gFisk = 'M4 12c4-5 10-6 13-3 1 1 2 2 3 3-1 1-2 2-3 3-3 3-9 2-13-3zM20 12l2.5-2.5v5z';
const String _gBlad = 'M19 5C11 5 5 9 5 16c0 2 1 3 3 3 7 0 11-6 11-14zM8 18C10 13 13 10 17 8';
const String _gBok = 'M4 5h7a2 2 0 0 1 2 2v13H6a2 2 0 0 1-2-2zM20 5h-7a2 2 0 0 0-2 2v13h7a2 2 0 0 0 2-2z';
const String _gVintage = 'M12 3l2.6 5.6 6 .8-4.4 4.2 1.1 6L12 16.8 6.7 19.6l1.1-6L3.4 9.4l6-.8z';
const String _gVeske = 'M5 8h14l-1 12H6zM9 8V6a3 3 0 0 1 6 0v2';
const String _gPlagg = 'M9 4l3 2 3-2 5 3-2 4-2-1v10H8V10L6 11 4 7z';
const String _gSko = 'M3 16h10l3-3 5 2v3H3zM6 16v-3M10 16v-4';
final String _gSport = '${SokIkon.sirkel(12, 12, 8.5)}M12 3.5v17M3.5 12h17';
final String _gMobel = 'M6 4v14M6 11h9M15 12v6${_rekt(7, 7, 7, 4, 2)}';
final String _gLys = '${_rekt(9, 9, 6, 11, 2)}M12 9V6M12 5c1.5-1.5 0-3 0-3s-1.5 1.5 0 3z';
const String _gBlomst = 'M12 12c0-3 2-4 3-3s0 3-3 3zM12 12c-3 0-4-2-3-3s3 0 3 3zM12 12c0 3-2 4-3 3s0-3 3-3zM12 12c3 0 4 2 3 3s-3 0-3-3zM12 15v5';

/// `katTint` per slot.
const List<Color> _kTint = [
  Color.fromRGBO(242, 109, 61, .16),
  Color.fromRGBO(30, 79, 92, .14),
  Color.fromRGBO(122, 78, 126, .15),
  Color.fromRGBO(63, 143, 95, .14),
  Color.fromRGBO(201, 150, 59, .16),
];

const List<String> _kStk = ['restaurant', 'fisk', 'mote', 'interior', 'gaver'];

/// `APNE` — shown until the category's pulse answers.
const List<String> _kApne = ['12', '8', '6', '5', '9'];

class _KategoriScreenState extends State<KategoriScreen> {
  late String _slug;
  int? _id;
  String? _name;
  bool _routeRead = false;
  bool _produkter = false;
  String _filter = KategoriScreen.filterOpen;
  int _under = 0;
  bool _sok = false;
  final TextEditingController _sokTekst = TextEditingController();
  final FocusNode _sokFokus = FocusNode();
  List<StoreListItem>? _stores;
  List<Map<String, dynamic>>? _products;

  /// Onboarding Step 5 (D7): each store's rail (`products?kind=butikk`),
  /// loaded for the first eight modules, kept for the app run.
  static final Map<int, ({List<Map<String, dynamic>> varer, int antall})> _varerCache = {};

  /// Stores the customer has ordered from («PRØVD»), from `ops/customer/orders`.
  Set<int> _provd = const {};

  /// Onboarding Step 6: the cart's lines by product (the stepper's count).
  Map<int, KurvLine> _kurv = const {};
  final OpsKasseApi _kasse = OpsKasseApi();
  Map<String, dynamic>? _pulse;

  /// `katKollaps`: how far the hero has folded (0–1, before easing).
  final ValueNotifier<double> _kollaps = ValueNotifier(0);
  final ScrollController _liste = ScrollController();
  final GlobalKey _heroKey = GlobalKey();
  final GlobalKey _fanerKey = GlobalKey();
  final GlobalKey _rotKey = GlobalKey();

  /// Measured in design px after the first layout (defaults: Restaurant).
  double _h = 110, _k = 226;

  OpsButikkApi get _api => widget.api ?? OpsButikkApi();
  OpsCustomerApi get _customer => widget.customerApi ?? OpsCustomerApi();

  /// The wheel slot (0 Restaurant … 4 Gaver) this category sits in.
  int get _slot => hjemHjulIkon(_name ?? _slug).clamp(0, 4);

  @override
  void initState() {
    super.initState();
    _liste.addListener(_onScroll);
    // Onboarding Step 4: the `gaver` mark's «La Ægil finne en gave».
    OnbTips.instance.handlinger['gaver'] = () => _askAegil('gift');
    _sokTekst.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeRead) return;
    _routeRead = true;
    final args = BergenRoutes.argsOf(context);
    _slug = widget.slug ?? args['slug'] ?? 'kategori';
    _id = widget.categoryId ?? int.tryParse(args['id'] ?? '');
    _name = widget.name ?? args['name'];
    _produkter = args['fane'] == 'produkter';
    _load();
    _lastRegler();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maal());
    if (kDebugMode && HjemHarness.katScroll != null) {
      // Twice: Gaver / Mote grow when their showcase arrives.
      for (final ms in const [2500, 5000]) {
        Future.delayed(Duration(milliseconds: ms), () {
          if (mounted && _liste.hasClients) {
            _liste.jumpTo(HjemHarness.katScroll! * context.bs);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    OnbTips.instance.handlinger.remove('gaver');
    OnbTips.instance.sett('kategori', null);
    _liste.dispose();
    _kollaps.dispose();
    _sokTekst.dispose();
    _sokFokus.dispose();
    super.dispose();
  }

  /// `GET /api/points/rules` (backend plan Step 3): the product coins.
  PointsRules? _regler;

  /// Store id → `{viewers_now, typical_order_ore}` (backend plan Step 8).
  Map<int, Map<String, dynamic>> _presence = const {};

  Future<void> _lastRegler() async {
    final r = await _customer.rules();
    if (mounted && r != null) setState(() => _regler = r);
  }

  Future<void> _load() async {
    if (_id == null) {
      final cats = await _api.categories();
      for (final c in cats) {
        if (BergenHomeSlug.of(c.serviceCategoryName) == _slug) {
          _id = c.serviceCategoryId;
          _name ??= c.serviceCategoryName;
          break;
        }
      }
    }
    if (!mounted) return;
    setState(() {});
    final pulse = _customer.categoryPulse(_slug);
    final id = _id;
    if (id != null) {
      final products = _customer.populaert(id);
      final stores = await _api.storesInCategory(id);
      if (!mounted) return;
      setState(() => _stores = stores);
      unawaited(_lastVarer(stores));
      unawaited(_lastProvd());
      // «N nå» and each shop's typical order in one call (backend plan Step 8).
      unawaited(_customer.storesPresence([for (final s in stores) if (s.storeId != null) s.storeId!]).then((m) {
        if (mounted && m.isNotEmpty) setState(() => _presence = m);
      }));
      final p = await products;
      if (!mounted) return;
      setState(() => _products = p);
      unawaited(_lastKurv());
      if (kDebugMode && HjemHarness.katLegg && p.isNotEmpty) {
        Future<void>.delayed(const Duration(milliseconds: 1800), () {
          if (mounted) _leggProdukt(_produktVis(p.first, 0));
        });
      }
    } else {
      setState(() {
        _stores = const [];
        _products = const [];
      });
    }
    final p = await pulse;
    if (!mounted) return;
    setState(() => _pulse = p);
  }

  /// `katKollaps`'s H and K from the laid-out hero and tabs.
  void _maal() {
    if (!mounted) return;
    final s = context.bs;
    final rot = _rotKey.currentContext?.findRenderObject() as RenderBox?;
    final hero = _heroKey.currentContext?.findRenderObject() as RenderBox?;
    final faner = _fanerKey.currentContext?.findRenderObject() as RenderBox?;
    if (rot == null || hero == null || faner == null) return;
    final dy = MediaQuery.paddingOf(context).top;
    final fanerBunn =
        (faner.localToGlobal(Offset(0, faner.size.height), ancestor: rot).dy - dy) / s;
    _h = hero.size.height / s + 14;
    _k = math.max(0, 334 - (fanerBunn - _h + 6));
    _onScroll();
  }

  void _onScroll() {
    if (!_liste.hasClients || _k <= 0) return;
    final c = (_liste.offset / context.bs).clamp(0.0, _k);
    _kollaps.value = c / _k;
  }

  static double _e(double p) =>
      p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;

  // ── Data → cards ────────────────────────────────────────────────────────

  bool _treffer(String tekst) {
    final ord = _kUnderOrd[_slot][_under];
    final t = tekst.toLowerCase();
    return ord.any(t.contains);
  }

  List<StoreListItem> get _butikker {
    final alle = _stores ?? const <StoreListItem>[];
    final q = _sokTekst.text.trim().toLowerCase();
    var list = [
      for (final s in alle)
        if (q.isEmpty || (s.storeName ?? '').toLowerCase().contains(q)) s,
    ];
    final filtrert = [
      for (final s in list)
        if (switch (_filter) {
          KategoriScreen.filterOpen => (s.storeStatus ?? 1) == 1,
          // The store list carries no fee; an offer line is the nearest
          // real signal for "free delivery".
          KategoriScreen.filterFree => (s.offer ?? '').isNotEmpty,
          KategoriScreen.filterFast => (s.orderDeliveryTime ?? 999) <= 30,
          _ => (double.tryParse('${s.averageRatings ?? 0}') ?? 0) >= 4.5,
        })
          s,
    ];
    // A filter that would empty the page leaves it as it was.
    if (filtrert.isNotEmpty || q.isNotEmpty) list = filtrert;
    if (_under > 0) {
      // The sub-category brings its own shops to the front.
      final ja = [for (final s in list) if (_treffer('${s.storeName} ${s.storeProducts} ${s.description}')) s];
      list = [...ja, for (final s in list) if (!ja.contains(s)) s];
    }
    return list;
  }

  List<Map<String, dynamic>> get _produktliste {
    final alle = _products ?? const <Map<String, dynamic>>[];
    final q = _sokTekst.text.trim().toLowerCase();
    var list = [
      for (final p in alle)
        if (q.isEmpty || '${p['name']} ${p['store_name']}'.toLowerCase().contains(q)) p,
    ];
    if (_under > 0) {
      final ja = [for (final p in list) if (_treffer('${p['name']}')) p];
      list = [...ja, for (final p in list) if (!ja.contains(p)) p];
    }
    return list;
  }

  static String _kr(int ore) {
    final kr = (ore / 100).round();
    final t = '$kr';
    final b = StringBuffer();
    for (var i = 0; i < t.length; i++) {
      if (i > 0 && (t.length - i) % 3 == 0) b.write(' ');
      b.write(t[i]);
    }
    return '$b kr';
  }

  static String? _rating(dynamic r) {
    final v = double.tryParse('${r ?? ''}') ?? 0;
    return v > 0 ? '★ ${v.toStringAsFixed(1).replaceAll('.', ',')}' : null;
  }

  int? _live(int? storeId) {
    final n = (_presence[storeId]?['viewers_now'] as num?)?.toInt() ?? 0;
    return n > 0 ? n : null;
  }

  int? _butikkPoeng(int? storeId) {
    final ore = (_presence[storeId]?['typical_order_ore'] as num?)?.toInt();
    final n = ore == null ? 0 : (_regler?.pointsForOre(ore) ?? 0);
    return n > 0 ? n : null;
  }

  KatButikkVis _butikkVis(StoreListItem s, int n, int? populaerId) {
    final sub = (s.description ?? '').trim().isNotEmpty
        ? s.description!.trim()
        : (s.storeProducts ?? '');
    return KatButikkVis(
      id: s.storeId ?? 0,
      navn: s.storeName ?? '',
      sub: sub,
      nr: n,
      bannerUrl: s.storeBanner,
      logoUrl: s.storeLogo,
      eta: (s.orderDeliveryTime ?? 0) > 0
          ? KatCopy.minutter(s.orderDeliveryTime!)
          : null,
      midt: _rating(s.averageRatings),
      // How many are following an order from the shop right now, and what a
      // typical order there earns (backend plan Step 8). Hidden without data.
      live: _live(s.storeId),
      poeng: _butikkPoeng(s.storeId),
      tag: s.storeId != null && s.storeId == populaerId ? KatCopy.populaer : null,
    );
  }

  Future<void> _lastVarer(List<StoreListItem> stores) async {
    final ids = [for (final s in stores.take(8)) if (s.storeId != null && !_varerCache.containsKey(s.storeId)) s.storeId!];
    if (ids.isEmpty) return;
    await Future.wait([
      for (final id in ids)
        _customer.butikkProdukter(id).then((r) {
          if (r != null) _varerCache[id] = r;
        }),
    ]);
    if (mounted) setState(() {});
  }

  Future<void> _lastProvd() async {
    if (OpsCustomerApi.authParams() == null) return;
    final o = await _customer.orders(limit: 50);
    final ids = <int>{for (final x in o) if (x['store'] is Map) int.tryParse('${(x['store'] as Map)['id']}') ?? 0}..remove(0);
    if (mounted && ids.isNotEmpty) setState(() => _provd = ids);
  }

  Future<void> _lastKurv() async {
    try {
      final c = await _kasse.cart();
      if (mounted) setState(() => _kurv = {for (final l in c.lines) l.productId: l});
    } catch (_) {}
  }

  /// The card's «+» (`leggTil`): a real line, then the count from the cart.
  Future<void> _leggProdukt(KatProduktVis p) async {
    if (p.storeId == 0 || p.id == 0) return;
    // Owner 2026-12-22: the first one of a product with something to choose goes through its sheet (one more of a
    // line already in the basket is the stepper's).
    if (!_kurv.containsKey(p.id) && await _api.trengerArk(p.id)) {
      if (mounted) await _visVare(p.storeId, p.id, p.butikk);
      if (mounted) await _lastKurv();
      return;
    }
    if (!mounted) return;
    final ok = await BergenCart.add(context, storeId: p.storeId, productId: p.id, stille: _kurv.containsKey(p.id));
    if (ok) await _lastKurv();
  }

  /// The stepper's «−» (`linjeEndre −1`).
  Future<void> _minusProdukt(KatProduktVis p) async {
    final l = _kurv[p.id];
    if (l == null) return;
    final ok = l.quantity <= 1 ? await _kasse.remove(l.cartId) : await _kasse.changeQuantity(l.cartId, l.quantity - 1);
    if (!ok) return;
    if (l.quantity <= 1) {
      prefSetInt(prefCartCount, (prefGetInt(prefCartCount) - 1).clamp(0, 999));
      if (mounted) BergenCart.syncBadge(context);
    }
    await _lastKurv();
  }

  List<KatModulVare> _varerFor(int storeId) {
    final r = _varerCache[storeId];
    if (r == null) return const [];
    return [for (var i = 0; i < r.varer.length; i++) _vare(r.varer[i], storeId, i)];
  }

  KatModulVare _vare(Map<String, dynamic> p, int storeId, int i) {
    final ore = (p['price_ore'] as num?)?.toInt() ?? 0;
    final was = (p['was_price_ore'] as num?)?.toInt() ?? 0;
    final navn = '${p['name'] ?? ''}';
    final bilde = '${p['image'] ?? ''}';
    final ikon = katVareIkon(navn, _slot);
    return KatModulVare(
      id: int.tryParse('${p['id']}') ?? 0,
      storeId: storeId,
      navn: navn,
      prisTx: _kr(ore),
      forTx: was > ore ? _kr(was) : null,
      bildeUrl: bilde.isEmpty ? null : bilde,
      ikon: ikon,
      tint: katVareTint(ikon, i),
    );
  }

  /// The rail's «+»: a real cart line (the design's `leggTil`) — or, for a product with something to choose, its sheet
  /// (owner 2026-12-22; false = no «lagt» tick, the sheet says it).
  Future<bool> _leggModul(KatModulVare v) async {
    if (await _api.trengerArk(v.id)) {
      if (mounted) await _visVare(v.storeId, v.id, _butikkInfo[v.storeId]?.name ?? '');
      return false;
    }
    if (!mounted) return false;
    return BergenCart.add(context, storeId: v.storeId, productId: v.id);
  }

  static String? _ratingKort(dynamic r) {
    final v = double.tryParse('${r ?? ''}') ?? 0;
    return v > 0 ? v.toStringAsFixed(1).replaceAll('.', ',') : null;
  }

  KatProduktVis _produktVis(Map<String, dynamic> p, int n) {
    final storeId = int.tryParse('${p['store_id']}') ?? 0;
    final stores = _stores ?? const <StoreListItem>[];
    final si = stores.indexWhere((s) => s.storeId == storeId);
    final store = si >= 0 ? stores[si] : null;
    final ore = (p['price_ore'] as num?)?.toInt() ?? 0;
    final was = (p['was_price_ore'] as num?)?.toInt() ?? 0;
    final solgt = (p['ordered_7d'] as num?)?.toInt() ?? 0;
    return KatProduktVis(
      id: int.tryParse('${p['id']}') ?? 0,
      storeId: storeId,
      navn: '${p['name'] ?? ''}',
      butikk: '${p['store_name'] ?? store?.storeName ?? ''}',
      pris: _kr(ore),
      nr: n,
      fargeNr: si >= 0 ? si : n,
      bildeUrl: '${p['image'] ?? ''}',
      logoUrl: store?.storeLogo,
      eta: (store?.orderDeliveryTime ?? 0) > 0
          ? KatCopy.minutter(store!.orderDeliveryTime!)
          : null,
      // Ærend-kroner for the product: what KjopRule pays for its price
      // (`points/rules` kjop_per_10kr). Hidden without rules or below 10 kr.
      kroner: () {
        final n = _regler?.pointsForOre(ore) ?? 0;
        return n > 0 ? n : null;
      }(),
      tag: n == 0 && solgt > 0
          ? KatCopy.mestKjopt
          : (was > ore ? KatCopy.tilbud : null),
      besk: '${p['description'] ?? ''}'.trim().isEmpty ? null : '${p['description']}'.trim(),
      ikon: katVareIkon('${p['name'] ?? ''}', _slot),
    );
  }

  /// The store with the most of the category's popular products.
  int? get _populaerId {
    final teller = <int, int>{};
    for (final p in _products ?? const <Map<String, dynamic>>[]) {
      final id = int.tryParse('${p['store_id']}');
      if (id != null) teller[id] = (teller[id] ?? 0) + 1;
    }
    if (teller.isEmpty) return null;
    return (teller.entries.toList()..sort((a, b) => b.value - a.value)).first.key;
  }

  // ── Ukens utstilling (Step 12) ──────────────────────────────────────────

  /// `catalog/showcase` per key (`mote`, `gaver`), loaded once on first build.
  final Map<String, KatUtstilling?> _utstillinger = {};
  final Set<String> _utstillingLaster = {};

  KatUtstilling? _utstillingFor(BuildContext context, String key) {
    if (!_utstillinger.containsKey(key) && _utstillingLaster.add(key)) {
      _customer.showcase(key).then((j) {
        if (mounted) setState(() => _utstillinger[key] = KatUtstilling.fraJson(j));
      });
    }
    return _utstillinger[key];
  }

  void _openButikk(int id) => _openStore(id, '');

  // ── Actions ─────────────────────────────────────────────────────────────

  void _openStore(int id, String name) {
    if (id == 0) return;
    BergenRoutes.pushOr(
      context,
      '/bergen/butikk/$id',
      arguments: {'name': name, 'from': 'category'},
      orElse: () => showBergenToast(context, BergenRoutes.kommerSnart),
    );
  }

  /// A product (the Produkter tab) opens its sheet here, over the category (owner, phone test 2026-12-22).
  void _openProduct(KatProduktVis p) => unawaited(_visVare(p.storeId, p.id, p.butikk));

  /// The stores read for a product sheet on this page (the menu, the kind, the delivery minutes).
  final Map<int, BergenStoreInfo> _butikkInfo = {};
  bool _aapnerVare = false;

  /// Owner, phone test 2026-12-22: a product in a store's preview (or on the Produkter tab) opens the product sheet
  /// right here — the store page's own sheet (`showProduktSheet`, the Klede sheet for a fashion store) — instead of
  /// jumping to the store. The store's logo and header still open the store. A store that cannot be read falls back to
  /// the old way: the store with the product's sheet on top.
  Future<void> _visVare(int storeId, int productId, String storeName) async {
    if (storeId == 0 || _aapnerVare) return;
    _aapnerVare = true;
    try {
      final store = _butikkInfo[storeId] ?? await _api.store(storeId, categoryHint: _slug);
      if (!mounted) return;
      final item = store?.allItems.where((i) => i.id == productId).firstOrNull;
      if (store == null || item == null) {
        BergenRoutes.pushOr(
          context,
          '/bergen/butikk/$storeId',
          arguments: {'name': storeName, 'product_id': '$productId', 'from': 'category'},
          orElse: () => showBergenToast(context, BergenRoutes.kommerSnart),
        );
        return;
      }
      _butikkInfo[storeId] = store;
      if (store.kind == BergenStoreKind.fashion) {
        await showKledeSheet(context, item: item, api: _api, brand: item.categoryName);
      } else {
        await showProduktSheet(
          context,
          item: item,
          api: _api,
          customerApi: _customer,
          readyMinutes: store.deliveryMinutes,
          storeName: store.name,
          leveringMin: store.deliveryMinutes,
          from: 'category',
        );
      }
    } finally {
      _aapnerVare = false;
    }
  }

  void _askAegil(String intent) {
    BergenRoutes.push<void>(context, kAegilRoute, arguments: {'intent': intent, 'category': _name ?? _slug});
  }

  void _toggleSok() {
    AeHaptikk.tikk();
    setState(() {
      _sok = !_sok;
      _sokTekst.clear();
    });
    // Focus at once: the keyboard starts rising with the field, not after it.
    if (_sok) {
      _sokFokus.requestFocus();
    } else {
      _sokFokus.unfocus();
    }
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => BergenSkjermLaster(aktiv: _stores == null, navn: 'Kategori', child: _bygg(context));

  Widget _bygg(BuildContext context) {
    final s = context.bs;
    final dy = MediaQuery.paddingOf(context).top;
    final k = _slot;
    final navn = kHjemKatNavn[k];
    OnbTips.instance.sett('kategori', k);
    final lys = context.lys;
    return Scaffold(
      // Lys (`.mk5u`): the page is `--lys-ull`.
      backgroundColor: lys ? LysPalett.ull : const Color(0xFF173E48),
      resizeToAvoidBottomInset: false,
      body: BergenOnce(
        durationMs: 340,
        builder: (context, p, child) {
          // `skjermInn .34s cubic-bezier(.2,.9,.3,1)`.
          final e = kSkjermInn.transform(p);
          return Opacity(
            opacity: (p / .55).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, 14 * (1 - e)),
              child: Transform.scale(scale: .978 + .022 * e, child: child),
            ),
          );
        },
        child: DecoratedBox(
          key: _rotKey,
          decoration: BoxDecoration(
            // `.mk5u` light: `background: var(--lys-ull)` (both layers go).
            gradient: lys
                ? cssLinear(180, const [LysPalett.ull, LysPalett.ull, LysPalett.ull], const [0, .42, 1])
                : cssLinear(
                    180,
                    const [Color(0xFF2A6272), Color(0xFF1E4F5C), Color(0xFF173E48)],
                    const [0, .42, 1],
                  ),
          ),
          child: Stack(
            children: [
              // `radial-gradient(80% 50% at 14% 0%, rgba(255,255,255,.2), …)`.
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-.72, -1),
                        radius: 1,
                        colors: lys
                            ? const [Color.fromRGBO(255, 255, 255, 0), Color.fromRGBO(255, 255, 255, 0)]
                            : const [Color.fromRGBO(255, 255, 255, .2), Color.fromRGBO(255, 255, 255, 0)],
                        stops: const [0, .6],
                        transform: const _CssEllipse(.8, .5),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: dy + 232 * s,
                child: _tint(context, k),
              ),
              _listeLag(context, dy),
              _rad(context, dy, k),
              Positioned(
                top: dy + 14 * s,
                left: 16 * s,
                right: 16 * s,
                child: _topp(context, k, navn),
              ),
              _bunnlinje(context, navn),
              // The Ægil-guide (L9495).
              Positioned.fill(child: AegilGuide(skjerm: 'kategori', tips: aegilGuideTips('kategori'), nav: false)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tint(BuildContext context, int k) {
    final s = context.bs;
    return IgnorePointer(
      child: ValueListenableBuilder<double>(
        valueListenable: _kollaps,
        builder: (context, p, child) =>
            Opacity(opacity: .35 * (1 - _e(p) * .6), child: child),
        child: ClipRect(
          child: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      // `.mk5v` `--v0`: the fade's end colour per mode.
                      colors: [_kTint[k], context.aeM(const Color.fromRGBO(30, 79, 92, 0), const Color.fromRGBO(247, 251, 253, 0))],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: -60 * s,
                top: -80 * s,
                width: 260 * s,
                height: 260 * s,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [rgba(255, 255, 255, .4), rgba(255, 255, 255, 0)],
                      stops: const [0, .68],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -70 * s,
                top: 40 * s,
                width: 240 * s,
                height: 240 * s,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [rgba(255, 255, 255, .25), rgba(255, 255, 255, 0)],
                      stops: const [0, .68],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Back key, the live pill, the folded title; the hero; the tabs.
  Widget _topp(BuildContext context, int k, String navn) {
    final s = context.bs;
    final apne = (_pulse?['stores_open'] as num?)?.toInt() ??
        _stores?.where((e) => (e.storeStatus ?? 1) == 1).length;
    return ValueListenableBuilder<double>(
      valueListenable: _kollaps,
      builder: (context, p, _) {
        final e = _e(p);
        final mini = math.max(0.0, (p - .55) / .45);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _GlassKnapp(
                  onTap: () => Navigator.of(context).maybePop(),
                  child: SokIkon(
                    'M15 6l-6 6 6 6',
                    size: 16 * s,
                    // `.mku` light: `stroke:#1E4F5C`.
                    color: context.aeM(Colors.white, LysPalett.fjord),
                    stroke: 2.4,
                  ),
                ),
                SizedBox(width: 12 * s),
                _LivePille(tekst: KatCopy.apne(apne == null ? _kApne[k] : '$apne')),
                SizedBox(width: 12 * s),
                Expanded(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: mini.clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, (1 - mini) * 6 * s),
                        child: Text(
                          navn,
                          key: const Key('a1_kat_mini'),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          // `.mkb`: `--lys-tittel` in Lys.
                          style: bDisplay(context, 19, letterSpacingEm: -.02, color: context.aeM(Colors.white, LysPalett.tittel)),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 14 * s),
            IgnorePointer(
              ignoring: p > .5,
              child: Opacity(
                opacity: math.max(0.0, 1 - p * 1.7),
                child: Transform(
                  alignment: Alignment.topLeft,
                  transform: Matrix4.translationValues(0, -e * _h * .45 * s, 0)
                    ..scaleByDouble(1 - e * .08, 1 - e * .08, 1, 1),
                  child: KeyedSubtree(key: _heroKey, child: _hero(context, k, navn)),
                ),
              ),
            ),
            SizedBox(height: 2 * s),
            Transform.translate(
              offset: Offset(0, -e * _h * s),
              child: KeyedSubtree(key: _fanerKey, child: _faner(context)),
            ),
          ],
        );
      },
    );
  }

  Widget _hero(BuildContext context, int k, String navn) {
    final s = context.bs;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: 96 * s),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                navn,
                key: const Key('a1_kat_title'),
                // `.mk5y` light: `color:var(--lys-tittel);text-shadow:none`.
                style: bDisplay(
                  context,
                  34,
                  letterSpacingEm: -.03,
                  height: 1,
                  color: context.aeM(Colors.white, LysPalett.tittel),
                  shadows: [
                    Shadow(
                      color: context.aeM(rgba(4, 18, 26, .4), rgba(4, 18, 26, 0)),
                      offset: Offset(0, 2 * s),
                      blurRadius: 12 * s,
                    ),
                  ],
                ),
              ),
              SizedBox(height: 6 * s),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 220 * s),
                child: Text(
                  KatCopy.under(k),
                  style: bText(
                    context,
                    12.5,
                    weight: FontWeight.w700,
                    height: 1.35,
                    // `.mk14`: `--lys-sekundar` in Lys.
                    color: context.aeM(rgba(255, 255, 255, .72), LysPalett.sekundar),
                  ),
                ),
              ),
              // `katErMat`: Mat & fisk can be ordered from a photo (C3).
              if (k == 1)
                Padding(
                  padding: EdgeInsets.only(top: 10 * s),
                  child: OnbPressable(
                    key: const Key('a1_kat_bilde'),
                    onTap: () => _askAegil('photo'),
                    pressDy: 0,
                    pressScale: .97,
                    child: Container(
                      height: 44 * s,
                      padding: EdgeInsets.symmetric(horizontal: 13 * s),
                      decoration: BoxDecoration(
                        color: const Color(0xFF23201D),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: rgba(35, 32, 29, .9),
                            offset: Offset(0, 8 * s),
                            blurRadius: onbBlur(14 * s),
                            spreadRadius: -9 * s,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SokIkon(
                            'M4 8a2 2 0 0 1 2-2h2l1.5-2h5L16 6h2a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z${SokIkon.sirkel(12, 12.5, 3)}',
                            size: 14 * s,
                            color: Colors.white,
                            stroke: 2,
                          ),
                          SizedBox(width: 6 * s),
                          Text(
                            KatCopy.bilde,
                            style: bText(context, 12, weight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          // The sticker slapped on (`klask .55s .1s`), rotated 7°.
          Positioned(
            right: -6 * s,
            top: -14 * s,
            child: BergenOnce(
              durationMs: 550,
              delayMs: 100,
              builder: (context, p, child) {
                const c = Cubic(.3, 1.3, .5, 1);
                final r = kf(p, const [0, .6, 1], const [-5, -7, -5], c);
                final sc = kf(p, const [0, .6, 1], const [1.15, .98, 1], c);
                final o = kf(p, const [0, .6, 1], const [0, 1, 1], c);
                return Opacity(
                  opacity: o.clamp(0.0, 1.0),
                  child: Transform.rotate(
                    angle: (7 + r + 5) * math.pi / 180,
                    child: Transform.scale(scale: sc, child: child),
                  ),
                );
              },
              child: Image.asset(
                'assets/images/dashboard/sok_stk_${_kStk[k]}.png',
                width: 118 * s,
                height: 118 * s,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _faner(BuildContext context) {
    final s = context.bs;
    final lys = context.lys;
    BergenFane fane(bool produkter, String tekst, String ikon, int? antall) => BergenFane(
          key: Key(produkter ? 'a1_kat_tab_produkter' : 'a1_kat_tab_butikker'),
          bygg: (context, t) {
            // renderVals L25860 `kfBfarge`: off `--lys-sekundar`, on white.
            final fg = BergenFaner.farge(t, lys: lys);
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SokIkon(ikon, size: 14 * s, color: fg, stroke: 2.3),
                SizedBox(width: 7 * s),
                Text(
                  tekst,
                  style: bText(context, 12.5, weight: FontWeight.w800, color: fg),
                ),
                if (antall != null) ...[
                  SizedBox(width: 7 * s),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 7 * s, vertical: 1 * s),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      // renderVals L25862 `kfBtall`: off rgba(31,82,95,.09), on rgba(255,255,255,.2).
                      color: lys
                          ? Color.lerp(const Color.fromRGBO(31, 82, 95, .09), const Color.fromRGBO(255, 255, 255, .2), t)!
                          : rgba(255, 255, 255, .1 + .18 * t),
                    ),
                    child: Text(
                      '$antall',
                      style: bText(context, 10.5, weight: FontWeight.w800, color: fg),
                    ),
                  ),
                ],
              ],
            );
          },
        );

    return BergenFaner(
      kft: true,
      scale: s,
      valgt: _produkter ? 1 : 0,
      onValg: (i) {
        AeHaptikk.tikk();
        setState(() => _produkter = i == 1);
        if (_liste.hasClients) _liste.jumpTo(0);
      },
      faner: [
        fane(false, KatCopy.butikker, 'M4 10l1.2-5h13.6L20 10M4 10h16v10H4zM10 20v-5h4v5', _stores?.length),
        fane(true, KatCopy.produkter, 'M6 8h12l1 13H5zM9 8V6a3 3 0 0 1 6 0v2', _products?.length),
      ],
    );
  }

  /// The sub-category orbs (`data-kc="rad"`, top 224).
  Widget _rad(BuildContext context, double dy, int k) {
    final s = context.bs;
    final navn = KatCopy.underKat(k);
    return Positioned(
      left: 0,
      right: 0,
      top: dy + 224 * s,
      child: ValueListenableBuilder<double>(
        valueListenable: _kollaps,
        builder: (context, p, child) {
          final e = _e(p);
          return IgnorePointer(
            ignoring: p > .5,
            child: Opacity(
              opacity: math.max(0.0, 1 - p * 1.6),
              child: Transform(
                alignment: Alignment.topCenter,
                transform: Matrix4.translationValues(0, -e * _h * s, 0)
                  ..scaleByDouble(1 - e * .25, 1 - e * .25, 1, 1),
                child: child,
              ),
            ),
          );
        },
        child: ShaderMask(
          // `mask-image: linear-gradient(90deg,#000 92%,transparent)`.
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            colors: [Colors.black, Colors.black, Colors.transparent],
            stops: [0, .92, 1],
          ).createShader(r),
          child: SingleChildScrollView(
            key: const Key('a1_kat_under'),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(14 * s, 16 * s, 14 * s, 4 * s),
            clipBehavior: Clip.none,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var n = 0; n < navn.length; n++) ...[
                  if (n > 0) SizedBox(width: 6 * s),
                  _UnderOrb(
                    navn: navn[n],
                    ikon: _kUnderIkon[k][n],
                    valgt: n == _under,
                    onTap: () {
                      AeHaptikk.tikk();
                      setState(() => _under = n);
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _listeLag(BuildContext context, double dy) {
    final s = context.bs;
    final bunn = math.max(MediaQuery.paddingOf(context).bottom, 16 * s);
    final k = _slot;
    final gaver = k == 4 && !_produkter;
    final mote = k == 2 && !_produkter;
    final liste = ShaderMask(
      // `mask-image: linear-gradient(180deg, transparent 0, #000 14px,
      // #000 calc(100% - 96px), transparent calc(100% - 8px))`.
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
        stops: [
          0,
          (14 * s / r.height).clamp(0.0, 1.0),
          ((r.height - 96 * s) / r.height).clamp(0.0, 1.0),
          ((r.height - 8 * s) / r.height).clamp(0.0, 1.0),
        ],
      ).createShader(r),
      child: BergenDraLaster(
        onRefresh: _load,
        child: ListView(
        physics: BergenDraLaster.physics,
        key: const Key('a1_kat_liste'),
        controller: _liste,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(16 * s, 12 * s, 16 * s, 96 * s + bunn),
        clipBehavior: Clip.hardEdge,
        children: [
          if (gaver)
            KatGaverSide(
              utstilling: _utstillingFor(context, 'gaver'),
              onAegil: () => _askAegil('gift'),
              onButikk: _openButikk,
            )
          else ...[
            if (mote)
              KatMoteUtstilling(
                utstilling: _utstillingFor(context, 'mote'),
                onButikk: _openButikk,
              ),
            if (_produkter) _produktGrid(context) else ..._butikkKort(context),
          ],
        ],
      )),
    );
    return ValueListenableBuilder<double>(
      valueListenable: _kollaps,
      child: liste,
      builder: (context, p, child) => Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        top: dy + (334 - _e(p) * _k) * s,
        child: child!,
      ),
    );
  }

  List<Widget> _butikkKort(BuildContext context) {
    final s = context.bs;
    if (_stores == null) return const [];
    final list = _butikker;
    if (list.isEmpty) {
      return [_Tomt(tekst: _sokTekst.text.trim().isEmpty ? KatCopy.tomt : KatCopy.tomtSok)];
    }
    final pop = _populaerId;
    return [
      for (var n = 0; n < list.length; n++)
        Padding(
          key: ValueKey('kb-${list[n].storeId}'),
          // Onboarding Step 5: the store module (`margin-bottom: 26px`).
          padding: EdgeInsets.only(bottom: 26 * s),
          child: KatKortStag(
            durationMs: 550,
            delayMs: (0.05 + math.min(n, 6) * 0.07) * 1000,
            // Insights v1.0 (spec §3.4): a store on the category list is an impression on the list «category».
            child: InsightsImpression(
              list: 'category',
              itemType: 'store',
              itemId: '${list[n].storeId ?? 0}',
              position: n,
              child: KatButikkModul(
              b: _butikkVis(list[n], n, pop),
              varer: _varerFor(list[n].storeId ?? 0),
              antall: _varerCache[list[n].storeId ?? 0]?.antall,
              enhet: _slot == 0 ? KatModulCopy.enhetRetter : KatModulCopy.enhetVarer,
              provd: _provd.contains(list[n].storeId ?? 0),
              ratingKort: _ratingKort(list[n].averageRatings),
              seHeleMenyen: _slot == 0 ? KatModulCopy.seHeleMenyen : KatModulCopy.seAlleVarer,
              onTap: () => _openStore(list[n].storeId ?? 0, list[n].storeName ?? ''),
              onLegg: _leggModul,
              onVare: (v) => unawaited(_visVare(v.storeId, v.id, list[n].storeName ?? '')),
            ),
            ),
          ),
        ),
    ];
  }

  Widget _produktGrid(BuildContext context) {
    final s = context.bs;
    if (_products == null) return const SizedBox.shrink();
    final list = _produktliste;
    if (list.isEmpty) {
      return _Tomt(tekst: _sokTekst.text.trim().isEmpty ? KatCopy.tomtProdukter : KatCopy.tomtSok);
    }
    final vis = [for (var n = 0; n < list.length; n++) _produktVis(list[n], n)];
    // Onboarding Step 6: the hero spans both columns, the rest go in pairs
    // (`grid gap 14px 12px`, `padding-top: 14px`).
    Widget kort(KatProduktVis p, {required bool hero}) => KatProduktKortNy(
      key: ValueKey('kp-${p.id}'),
      p: p,
      hero: hero,
      ant: _kurv[p.id]?.quantity ?? 0,
      onTap: () => _openProduct(p),
      onLegg: () => _leggProdukt(p),
      onMinus: () => _minusProdukt(p),
      tilbud: KatCopy.tilbud,
      ny: KatCopy.ny,
    );
    final rader = katProduktRader(vis.length);
    return Padding(
      padding: EdgeInsets.only(top: 14 * s),
      child: Column(
        children: [
          for (var r = 0; r < rader.length; r++)
            Padding(
              padding: EdgeInsets.only(bottom: 14 * s),
              child: r == 0
                  ? kort(vis[0], hero: true)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: kort(vis[rader[r][0]], hero: false)),
                        SizedBox(width: 12 * s),
                        Expanded(child: rader[r].length > 1 ? kort(vis[rader[r][1]], hero: false) : const SizedBox.shrink()),
                      ],
                    ),
            ),
        ],
      ),
    );
  }

  /// The filter chips / the search field, and the orb that swaps them.
  Widget _bunnlinje(BuildContext context, String navn) {
    final s = context.bs;
    final bunn = math.max(MediaQuery.paddingOf(context).bottom, 16 * s);
    final tastatur = MediaQuery.viewInsetsOf(context).bottom;
    final y = math.max(bunn, tastatur + 12 * s);
    final lys = context.lys;
    // katFilterVals L20891–20892, Lys: on `#27606F → #1E4F5C` (sampled at
    // the dark fill's 56 % stop), no edge, `0 4px 8px -5px rgba(23,62,72,.5)`;
    // off `#E7F5FA`, `--lys-kant-farge` edge, `--lys-brod`, no shadow.
    const lysPaa = Color(0xFF27606F), lysPaaBunn = Color(0xFF1E4F5C);
    final lysPaaMidt = Color.lerp(lysPaa, lysPaaBunn, .56)!;
    Widget chip(String id, String tekst, {bool hake = false}) {
      final paa = _filter == id;
      return OnbPressable(
        key: Key('a1_kat_f_$id'),
        onTap: () {
          AeHaptikk.tikk();
          setState(() => _filter = id);
        },
        pressDy: 0,
        pressScale: .95,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          padding: EdgeInsets.symmetric(horizontal: 13 * s, vertical: 9 * s),
          decoration: CssDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: lys
                  ? (paa ? [lysPaa, lysPaaMidt, lysPaaBunn] : const [LysPalett.dis, LysPalett.dis, LysPalett.dis])
                  : paa
                  ? const [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)]
                  : [rgba(255, 255, 255, .06), rgba(255, 255, 255, .06), rgba(255, 255, 255, .06)],
              stops: const [0, .56, 1],
            ),
            border: Border.all(
              color: lys
                  ? (paa ? const Color.fromRGBO(30, 79, 92, 0) : LysPalett.kantFarge)
                  : paa ? rgba(255, 255, 255, .55) : rgba(255, 255, 255, .22),
            ),
            boxShadow: paa
                ? lys
                    ? [BoxShadow(color: rgba(23, 62, 72, .5), offset: Offset(0, 4 * s), blurRadius: onbBlur(8 * s), spreadRadius: -5 * s)]
                    : [
                    BoxShadow(color: const Color(0xFFC4491A), offset: Offset(0, 1.5 * s)),
                    BoxShadow(color: rgba(120, 45, 15, .4), offset: Offset(0, 3 * s)),
                    BoxShadow(
                      color: rgba(200, 70, 25, .85),
                      offset: Offset(0, 10 * s),
                      blurRadius: onbBlur(16 * s),
                      spreadRadius: -8 * s,
                    ),
                  ]
                : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              bergenInsetTop(
                radius: 999,
                height: (paa ? 1.5 : 1) * s,
                alpha: lys ? 0 : paa ? .4 : .18,
                pad: EdgeInsets.symmetric(horizontal: 13 * s, vertical: 9 * s),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hake) ...[
                    SokIkon(
                      'M4.5 12.5l5 5 10-11',
                      size: 12 * s,
                      color: paa ? Colors.white : context.aeM(rgba(255, 255, 255, .82), LysPalett.brod),
                      stroke: 3,
                    ),
                    SizedBox(width: 5 * s),
                  ],
                  Text(
                    tekst,
                    style: bText(
                      context,
                      12.5,
                      weight: FontWeight.w800,
                      color: paa ? Colors.white : context.aeM(rgba(255, 255, 255, .82), LysPalett.brod),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    // Not animated: the keyboard inset already moves every frame, and a
    // tween on it restarts each frame and trails the keyboard.
    return Positioned(
      left: 0,
      right: 0,
      bottom: y,
      height: 58 * s,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 14 * s,
            right: 86 * s,
            top: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 8 * s),
              // `.mk6x` light: `--lys-hvit`, `--lys-kant-farge` edge, `--lys-kortskygge`.
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: lys ? const [LysPalett.hvit, LysPalett.hvit] : const [Color(0xFF2B5F6E), Color(0xFF1E4F5C)],
                ),
                border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, .28)),
                boxShadow: lys
                    ? _lysSkygge(LysPalett.kortskygge, s)
                    : [
                  BoxShadow(
                    color: rgba(4, 18, 26, .9),
                    offset: Offset(0, 18 * s),
                    blurRadius: onbBlur(30 * s),
                    spreadRadius: -16 * s,
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  bergenInsetTop(
                    radius: 999,
                    height: 1.5 * s,
                    alpha: lys ? 0 : .3,
                    pad: EdgeInsets.symmetric(horizontal: 8 * s),
                  ),
                  SizedBox(
                    height: 42 * s,
                    child: Stack(
                      children: [
                        // The search field (`kFeltOp` / `kFeltSc`).
                        Positioned.fill(
                          child: IgnorePointer(
                            ignoring: !_sok,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 150),
                              opacity: _sok ? 1 : 0,
                              child: AnimatedScale(
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeOutCubic,
                                alignment: Alignment.centerLeft,
                                scale: _sok ? 1 : .96,
                                child: _SokFelt(
                                  controller: _sokTekst,
                                  fokus: _sokFokus,
                                  hint: KatCopy.sokI(navn),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // The filter chips (`kChipOp` / `kChipSc`).
                        Positioned.fill(
                          child: IgnorePointer(
                            ignoring: _sok,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 150),
                              opacity: _sok ? 0 : 1,
                              child: AnimatedScale(
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeOutCubic,
                                alignment: Alignment.centerLeft,
                                scale: _sok ? .96 : 1,
                                child: ShaderMask(
                                  blendMode: BlendMode.dstIn,
                                  shaderCallback: (r) => const LinearGradient(
                                    colors: [Colors.black, Colors.black, Colors.transparent],
                                    stops: [0, .88, 1],
                                  ).createShader(r),
                                  child: SingleChildScrollView(
                                    key: const Key('a1_kat_filters'),
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        chip(KategoriScreen.filterOpen, KatCopy.fApen, hake: true),
                                        SizedBox(width: 4 * s),
                                        chip(KategoriScreen.filterFree, KatCopy.fGratis),
                                        SizedBox(width: 4 * s),
                                        chip(KategoriScreen.filterFast, KatCopy.fRask),
                                        SizedBox(width: 4 * s),
                                        chip(KategoriScreen.filterTop, KatCopy.fTopp),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 14 * s,
            top: 0,
            child: _SokOrb(apen: _sok, onTap: _toggleSok),
          ),
        ],
      ),
    );
  }
}

/// Lys plan: a design shadow list (`--lys-kortskygge` …) as Flutter shadows,
/// scaled (CSS paints the first on top, Flutter the last).
List<BoxShadow> _lysSkygge(List<CssShadow> l, double s) => [
  for (final c in l.reversed)
    if (!c.inset)
      BoxShadow(
        color: c.color,
        offset: Offset(c.dx * s, c.dy * s),
        blurRadius: onbBlur(c.blur * s),
        spreadRadius: c.spread * s,
      ),
];

/// CSS `radial-gradient(<rx>% <ry>% at …)` — Flutter's radial is a circle
/// on the box's shortest side; this stretches it to the ellipse.
class _CssEllipse extends GradientTransform {
  const _CssEllipse(this.rx, this.ry);

  final double rx;
  final double ry;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final short = math.min(bounds.width, bounds.height) / 2;
    final c = Offset(bounds.left + bounds.width * .14, bounds.top);
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(rx * bounds.width / short, ry * bounds.height / short, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }
}

/// The 42px glass back key.
class _GlassKnapp extends StatelessWidget {
  const _GlassKnapp({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final lys = context.lys;
    // V1-SW-01: VoiceOver read an empty button.
    return Semantics(
      container: true,
      button: true,
      label: BergenCopy.tilbake,
      child: OnbPressable(
      key: const Key('a1_kat_tilbake'),
      onTap: onTap,
      pressDy: 0,
      pressScale: .94,
      child: Container(
        width: 42 * s,
        height: 42 * s,
        // `.mk5w` light: `--lys-hvit`, `--lys-kant-farge` edge, `box-shadow:none`.
        decoration: CssDecoration(
          borderRadius: BorderRadius.circular(15 * s),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: lys ? const [LysPalett.hvit, LysPalett.hvit] : [rgba(255, 255, 255, .16), rgba(255, 255, 255, .07)],
          ),
          border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, .26)),
          boxShadow: [
            BoxShadow(
              color: lys ? rgba(4, 18, 26, 0) : rgba(4, 18, 26, .8),
              offset: Offset(0, 12 * s),
              blurRadius: onbBlur(22 * s),
              spreadRadius: -12 * s,
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            bergenInsetTop(radius: 15 * s, height: 1.5 * s, alpha: lys ? 0 : .34),
            child,
          ],
        ),
      ),
    ),
    );
  }
}

/// "12 åpne nå · Bergen" with the breathing mint dot (`livePuls 1.8s`).
class _LivePille extends StatelessWidget {
  const _LivePille({required this.tekst});

  final String tekst;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final lys = context.lys;
    return Container(
      key: const Key('a1_kat_apne'),
      padding: EdgeInsets.fromLTRB(8 * s, 6 * s, 11 * s, 6 * s),
      // `.mk5x` light: `--lys-hvit`, `--lys-kant-farge` edge, no shadow, `--lys-tittel`.
      decoration: CssDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: lys ? const [LysPalett.hvit, LysPalett.hvit] : [rgba(255, 255, 255, .16), rgba(255, 255, 255, .07)],
        ),
        border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, .26)),
        boxShadow: [
          BoxShadow(
            color: lys ? rgba(4, 18, 26, 0) : rgba(4, 18, 26, .8),
            offset: Offset(0, 8 * s),
            blurRadius: onbBlur(14 * s),
            spreadRadius: -10 * s,
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -8 * s,
            right: -11 * s,
            top: -6 * s,
            bottom: -6 * s,
            child: Stack(children: [bergenInsetTop(radius: 999, height: 1.5 * s, alpha: lys ? 0 : .34)]),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 7 * s,
                height: 7 * s,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: BergenColors.mint,
                          boxShadow: [
                            BoxShadow(color: BergenColors.mint, blurRadius: onbBlur(8 * s)),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: -3 * s,
                      top: -3 * s,
                      right: -3 * s,
                      bottom: -3 * s,
                      child: RepaintBoundary(
                        child: KatLoop(
                          durationMs: 1800,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: rgba(92, 224, 184, .7), width: 1.5 * s),
                            ),
                          ),
                          builder: (context, p, child) {
                            final e = Curves.easeOut.transform(p);
                            return Opacity(
                              opacity: (.9 * (1 - e)).clamp(0.0, 1.0),
                              child: Transform.scale(scale: .6 + 1.3 * e, child: child),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 6 * s),
              Text(tekst, style: bText(context, 11, weight: FontWeight.w800, color: lys ? LysPalett.tittel : Colors.white)),
            ],
          ),
        ],
      ),
    );
  }
}

/// One sub-category orb (50px) with its label; the chosen one lifts.
class _UnderOrb extends StatelessWidget {
  const _UnderOrb({
    required this.navn,
    required this.ikon,
    required this.valgt,
    required this.onTap,
  });

  final String navn;
  final String ikon;
  final bool valgt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    const c = Cubic(.3, 1.3, .5, 1);
    final lys = context.lys;
    // CSS lists the top shadow first; Flutter paints the first one lowest.
    // underKatVals L20789–20792, Lys: the chosen orb is `#27606F → #1E4F5C`
    // with `inset 0 1.5px 0 white .28, 0 3px 0 rgba(11,38,45,.85),
    // 0 10px 15px -6px rgba(15,45,55,.55)`; the others white with a
    // `--lys-kant-farge` ring and `0 4px 7px -4px rgba(23,62,72,.2)`, the
    // icon in `#1E4F5C` (`#g-…-l`), labels `--lys-tittel` / `--lys-sekundar`.
    final skygge = lys
        ? valgt
            ? [
                BoxShadow(
                  color: rgba(15, 45, 55, .55),
                  offset: Offset(0, 10 * s),
                  blurRadius: onbBlur(15 * s),
                  spreadRadius: -6 * s,
                ),
                BoxShadow(color: rgba(11, 38, 45, .85), offset: Offset(0, 3 * s)),
              ]
            : [
                BoxShadow(
                  color: rgba(23, 62, 72, .2),
                  offset: Offset(0, 4 * s),
                  blurRadius: onbBlur(7 * s),
                  spreadRadius: -4 * s,
                ),
                BoxShadow(color: LysPalett.kantFarge, spreadRadius: 1 * s),
              ]
        : valgt
        ? [
            BoxShadow(
              color: rgba(200, 70, 25, .85),
              offset: Offset(0, 12 * s),
              blurRadius: onbBlur(18 * s),
              spreadRadius: -6 * s,
            ),
            BoxShadow(color: const Color(0xFFC4491A), offset: Offset(0, 3 * s), spreadRadius: 3 * s),
            BoxShadow(color: rgba(255, 255, 255, .05), spreadRadius: 7 * s),
            BoxShadow(color: rgba(255, 255, 255, .22), offset: Offset(0, 2 * s), spreadRadius: 4 * s),
            BoxShadow(color: rgba(0, 0, 0, .45), offset: Offset(0, -2 * s), spreadRadius: 4 * s),
            BoxShadow(color: rgba(0, 0, 0, .35), spreadRadius: 4 * s),
            BoxShadow(color: const Color(0xFF12333D), spreadRadius: 3 * s),
          ]
        : [
            BoxShadow(
              color: rgba(15, 45, 55, .75),
              offset: Offset(0, 7 * s),
              blurRadius: onbBlur(11 * s),
              spreadRadius: -5 * s,
            ),
            BoxShadow(color: rgba(11, 38, 45, .85), offset: Offset(0, 2 * s)),
          ];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 74 * s,
        child: Column(
          children: [
            AnimatedSlide(
              duration: const Duration(milliseconds: 280),
              curve: c,
              offset: Offset(0, valgt ? -3 / 50 : 0),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 280),
                curve: c,
                scale: valgt ? 1.08 : 1,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.ease,
                  width: 50 * s,
                  height: 50 * s,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: lys
                        ? (valgt
                            ? const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFF27606F), Color(0xFF1E4F5C)],
                              )
                            : const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
                              ))
                        : valgt
                        ? const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)],
                            stops: [0, .56, 1],
                          )
                        : cssLinear(165, const [Color(0xFF2A6272), Color(0xFF1E4F5C), Color(0xFF1E4F5C)], const [0, 1, 1]),
                    boxShadow: skygge,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // The chosen orb's `inset 0 -4px 6px` is dark-only.
                      if (valgt && !lys)
                        sokInsetBunnSirkel(s)
                      else
                        const SizedBox.shrink(),
                      bergenInsetTop(radius: 999, height: 1.5 * s, alpha: lys ? (valgt ? .28 : 0) : (valgt ? .45 : .28)),
                      // `filter: drop-shadow(0 2px 3px rgba(15,31,43,.35))`.
                      Transform.translate(
                        offset: Offset(0, 2 * s),
                        child: SokIkon(
                          ikon,
                          size: 26 * s,
                          color: rgba(15, 31, 43, .35),
                          stroke: 2,
                          blur: 1.5 * s,
                        ),
                      ),
                      SokIkon(ikon, size: 26 * s, color: lys && !valgt ? LysPalett.fjord : Colors.white, stroke: 2),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: 6 * s),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 280),
              style: bText(
                context,
                11,
                weight: FontWeight.w800,
                color: lys
                    ? (valgt ? LysPalett.tittel : LysPalett.sekundar)
                    : valgt ? const Color(0xFF7FF0CB) : rgba(255, 255, 255, .6),
              ),
              child: Text(navn, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}

/// `inset 0 -4px 6px rgba(120,45,15,.3)` inside a round orb.
Widget sokInsetBunnSirkel(double s) => Positioned.fill(
  child: IgnorePointer(
    child: ClipOval(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          height: 9 * s,
          width: double.infinity,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Color.fromRGBO(120, 45, 15, .3), Color.fromRGBO(120, 45, 15, 0)],
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

/// The white search pill inside the bottom bar.
class _SokFelt extends StatelessWidget {
  const _SokFelt({
    required this.controller,
    required this.fokus,
    required this.hint,
  });

  final TextEditingController controller;
  final FocusNode fokus;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Container(
      padding: EdgeInsets.fromLTRB(5 * s, 0, 6 * s, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF7F5F0), Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
          stops: [0, .46, 1],
        ),
        boxShadow: [
          BoxShadow(color: rgba(255, 255, 255, .28), offset: const Offset(0, 1)),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [rgba(6, 30, 38, .18), rgba(6, 30, 38, 0)],
          stops: const [0, .12],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 32 * s,
            height: 32 * s,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFEAF1F3), Color(0xFFCFDFE4)],
              ),
              boxShadow: [
                BoxShadow(
                  color: rgba(6, 30, 38, .25),
                  offset: const Offset(0, 1),
                  blurRadius: onbBlur(2),
                ),
              ],
            ),
            child: SokIkon(
              '${SokIkon.sirkel(11, 11, 7)}M20.5 20.5l-4.3-4.3',
              size: 16 * s,
              color: const Color(0xFF1E4F5C),
              stroke: 2.6,
            ),
          ),
          SizedBox(width: 8 * s),
          Expanded(
            child: TextField(
              key: const Key('a1_kat_sok'),
              controller: controller,
              focusNode: fokus,
              // `.mk6y` light: `caret-color:var(--lys-glod-tekst)` (the field
              // itself is the same white pill in both modes).
              cursorColor: context.aeM(const Color(0xFFF26D3D), LysPalett.glodTekst),
              textInputAction: TextInputAction.search,
              style: bDisplay(
                context,
                13.5,
                weight: FontWeight.w700,
                letterSpacingEm: -.01,
                color: const Color(0xFF23201D),
              ),
              decoration: onbBareInput(
                hint: hint,
                hintStyle: bDisplay(
                  context,
                  13.5,
                  weight: FontWeight.w700,
                  letterSpacingEm: -.01,
                  color: const Color(0xFF8C847C),
                ),
              ),
            ),
          ),
          if (controller.text.trim().isNotEmpty) ...[
            SizedBox(width: 8 * s),
            GestureDetector(
              onTap: controller.clear,
              child: Container(
                width: 24 * s,
                height: 24 * s,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: rgba(30, 79, 92, .12),
                ),
                child: SokIkon(
                  'M6 6l12 12M18 6L6 18',
                  size: 9 * s,
                  color: const Color(0xFF57534B),
                  stroke: 3,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The 58px orb: search ↔ close, turning a quarter (`kSokRot`).
class _SokOrb extends StatelessWidget {
  const _SokOrb({required this.apen, required this.onTap});

  final bool apen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final lys = context.lys;
    return OnbPressable(
      key: const Key('a1_kat_sok_orb'),
      onTap: onTap,
      pressDy: 0,
      pressScale: .93,
      child: AnimatedRotation(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        turns: apen ? .25 : 0,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          width: 58 * s,
          height: 58 * s,
          // renderVals L25846 `kSokBg` / `kSokSh` and `.mk6z` (border
          // `--lys-kant-farge`): closed white with `--lys-kortskygge`, open
          // the same orange with a softer .5 drop.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22 * s),
            gradient: apen
                ? cssLinear(160, const [Color(0xFFF58A55), Color(0xFFE95C2C)])
                : LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: lys ? const [LysPalett.hvit, LysPalett.hvit] : const [Color(0xFF2B5F6E), Color(0xFF1E4F5C)],
                  ),
            border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, .3)),
            boxShadow: apen
                ? [
                    BoxShadow(color: rgba(150, 60, 15, .8), offset: Offset(0, 3 * s)),
                    BoxShadow(
                      color: lys ? rgba(120, 50, 10, .5) : rgba(120, 50, 10, .9),
                      offset: Offset(0, 16 * s),
                      blurRadius: onbBlur(26 * s),
                      spreadRadius: -12 * s,
                    ),
                  ]
                : lys
                ? _lysSkygge(LysPalett.kortskygge, s)
                : [
                    BoxShadow(
                      color: rgba(4, 18, 26, .85),
                      offset: Offset(0, 18 * s),
                      blurRadius: onbBlur(30 * s),
                      spreadRadius: -16 * s,
                    ),
                  ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              bergenInsetTop(radius: 22 * s, height: 1.5 * s, alpha: apen ? .35 : lys ? 0 : .34),
              if (apen)
                Transform.rotate(
                  angle: -math.pi / 2,
                  child: SokIkon('M6 6l12 12M18 6L6 18', size: 20 * s, color: Colors.white, stroke: 2.6),
                )
              else
                SokIkon(
                  '${SokIkon.sirkel(11, 11, 7)}M20.5 20.5l-4.3-4.3',
                  size: 22 * s,
                  // `.mku` light: `stroke:#1E4F5C`.
                  color: lys ? LysPalett.fjord : Colors.white,
                  stroke: 2.4,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tomt extends StatelessWidget {
  const _Tomt({required this.tekst});

  final String tekst;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Padding(
      padding: EdgeInsets.only(top: 40 * s),
      child: Text(
        tekst,
        key: const Key('a1_kat_tomt'),
        textAlign: TextAlign.center,
        // Not in the design: `--lys-sekundar` in Lys, like `.mk14`.
        style: bText(context, 12.5, weight: FontWeight.w700, color: context.aeM(rgba(255, 255, 255, .7), LysPalett.sekundar)),
      ),
    );
  }
}
