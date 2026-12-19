import 'package:aerend_insights/aerend_insights.dart' show Insights;
import '../../../services/insights/kunde_insights.dart';
import 'package:flutter/material.dart';
import '../aegil/aegil_guide.dart';
import 'package:flutter/services.dart';
import '../onboarding/onb_runde.dart';

import '../../../data/ops/butikk_models.dart';
import '../../../networking/ops/ops_butikk_api.dart';
import '../../../networking/ops/ops_customer_api.dart';
import '../../../networking/ops/ops_kasse_api.dart';
import '../../common/home/bergen/bergen_kit.dart';
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../kit/bergen_kit.dart';
import 'butikk_copy.dart';
import 'klede_sheet.dart';
import 'mote_butikk_screen.dart';
import 'produkt_sheet.dart';
import 'restaurant_body.dart';
import '../hjem/hjem_ny.dart';
import '../kit/laster_skjerm.dart';
import '../kit/bergen_css.dart';
import '../../common/auth/onboarding_kit.dart' show OnbPressable;

export 'restaurant_body.dart'
    show RestaurantButikkBody, RestaurantButikkBodyState;

/// `/bergen/butikk/{id}` (arguments: `id`, optional `name`, `category`,
/// `product_id`, `section` — `tilbud` opens the Tilbud orb and scrolls to the
/// offers, Partner Feed Step 9). Loads the store and shows the restaurant page
/// (`erButikk` ≈L3035–3520) or, for a fashion / gift store, the
/// `{{ butSideLabel }}` page (≈L2705–3033, [MoteButikkScreen]).
class ButikkScreen extends StatefulWidget {
  const ButikkScreen({
    super.key,
    this.storeId,
    this.name,
    this.category,
    this.productId,
    this.section,
    this.api,
    this.customerApi,
    this.kasseApi,
    this.preloaded,
  });

  final int? storeId;
  final String? name;
  final String? category;
  final int? productId;

  /// `tilbud`: open at the restaurant's Tilbud section (an offer post with several products).
  final String? section;
  final OpsButikkApi? api;
  final OpsCustomerApi? customerApi;

  /// Tests inject the cart.
  final OpsKasseApi? kasseApi;

  /// Tests inject the store.
  final BergenStoreInfo? preloaded;

  @override
  State<ButikkScreen> createState() => _ButikkScreenState();
}

class _ButikkScreenState extends State<ButikkScreen> {
  bool _routeRead = false;
  int _id = 0;
  String? _name;
  String? _category;
  int? _productId;
  String? _section;

  /// Insights v1.0 Step 7: where the store was opened from (the route argument `from`; `other` when none).
  String _from = 'other';
  BergenStoreInfo? _store;
  bool _missing = false;

  /// V1-NET-02: the read failed on the way (offline, 5xx) — «Prøv igjen», not «Fant ikke butikken».
  bool _feilet = false;
  final GlobalKey<RestaurantButikkBodyState> _bodyKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // Onboarding Step 2: the tour knows a store is up (`skjerm === 'butikk'`).
    OnbRunde.butikkerOppe++;
  }

  @override
  void dispose() {
    OnbRunde.butikkerOppe--;
    super.dispose();
  }

  OpsButikkApi get _api => widget.api ?? OpsButikkApi();
  OpsCustomerApi get _customer => widget.customerApi ?? OpsCustomerApi();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeRead) return;
    _routeRead = true;
    final args = BergenRoutes.argsOf(context);
    _id = widget.storeId ?? int.tryParse(args['id'] ?? '') ?? 0;
    // «Ny i bydelen» goes out once the customer has opened the new shop.
    HjemNy.merkSett(_id);
    _name = widget.name ?? args['name'];
    _category = widget.category ?? args['category'];
    _productId = widget.productId ?? int.tryParse(args['product_id'] ?? '');
    _section = widget.section ?? args['section'];
    _from = KundeInsights.from(args['from']);
    if (widget.preloaded != null) {
      _store = widget.preloaded;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openRequestedProduct(),
      );
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final api = _api;
    final store = await api.store(_id, categoryHint: _category);
    if (!mounted) return;
    setState(() {
      _store = store;
      _missing = store == null;
      _feilet = store == null && api.lastStoreFeilet;
    });
    if (store != null) Insights.i.track('store.opened', <String, Object?>{'from': _from, 'closed': !store.open}, null, _id > 0 ? _id : null);
    _openRequestedProduct();
  }

  void _openRequestedProduct() {
    final store = _store;
    final pid = _productId;
    if (store == null || pid == null) return;
    final item = store.allItems.where((i) => i.id == pid).firstOrNull;
    if (item == null) return;
    _productId = null;
    // After the first frame, so the page is under the sheet — and after the
    // push transition has landed (Onboarding Step 6, `aapneProduktIButikk`:
    // wait for the screen change, 2.6 s at most, then 140 ms).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final anim = ModalRoute.of(context)?.animation;
      if (anim != null && anim.status != AnimationStatus.completed) {
        final t0 = DateTime.now();
        while (mounted && anim.status != AnimationStatus.completed && DateTime.now().difference(t0).inMilliseconds < 2600) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
        }
        await Future<void>.delayed(const Duration(milliseconds: 140));
      }
      if (!mounted) return;
      final body = _bodyKey.currentState;
      // product.opened: a product the route asked for counts where the store came from (search, a link …).
      final from = _from == 'other' ? 'store' : _from;
      if (body != null) {
        body.open(item, from: from);
      } else if (store.kind == BergenStoreKind.fashion) {
        // The Mote page opens garments in the Klede sheet; a deep link too.
        showKledeSheet(context, item: item, api: _api, brand: item.categoryName);
      } else {
        showProduktSheet(
          context,
          item: item,
          api: _api,
          customerApi: _customer,
          readyMinutes: store.deliveryMinutes,
          storeName: store.name,
          leveringMin: store.deliveryMinutes,
          from: from,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => BergenSkjermLaster(aktiv: _store == null && !_missing, navn: 'Butikken', child: _bygg(context));

  /// V1-NET-02: the store could not be read (offline, 5xx) — say so, as Kassen's «Fikk ikke hentet kurven», and try
  /// again on the key.
  Widget _feilKort(BuildContext context, bool lys) {
    final s = context.bs;
    return Padding(
      key: const Key('v1_butikk_feil'),
      padding: EdgeInsets.symmetric(horizontal: 32 * s),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            ButikkCopy.a1_butikk_feil_title,
            textAlign: TextAlign.center,
            style: bDisplay(context, 17, letterSpacingEm: -.015, color: lys ? LysPalett.tittel : Colors.white),
          ),
          SizedBox(height: 6 * s),
          Text(
            ButikkCopy.a1_butikk_feil_text,
            textAlign: TextAlign.center,
            style: bText(context, 13, weight: FontWeight.w600, height: 1.45, color: lys ? LysPalett.sekundar : rgba(255, 255, 255, .66)),
          ),
          SizedBox(height: 16 * s),
          OnbPressable(
            onTap: () {
              setState(() {
                _missing = false;
                _feilet = false;
              });
              _load();
            },
            pressDy: 3,
            child: Container(
              key: const Key('v1_butikk_feil_cta'),
              padding: EdgeInsets.symmetric(horizontal: 22 * s, vertical: 12 * s),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16 * s),
                gradient: cssLinear(160, const [Color(0xFFF2884E), Color(0xFFE0662C)]),
                boxShadow: [BoxShadow(color: rgba(150, 60, 15, .8), offset: Offset(0, 3 * s))],
              ),
              child: Text(ButikkCopy.a1_butikk_feil_cta, style: bDisplay(context, 13.5, letterSpacingEm: 0)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bygg(BuildContext context) {
    final store = _store;
    // Not in the design: in Lys the empty / loading page takes the store
    // page's light body (`.mky` `--lys-ull`) with fjord ink.
    final lys = context.lys;
    if (_missing) {
      return Scaffold(
        backgroundColor: lys ? LysPalett.ull : const Color(0xFF1E4F5C),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: lys ? LysPalett.fjord : Colors.white,
          // V1-NET-03: the app theme's AppBar icon colour won over foregroundColor — a dark purple chevron on teal.
          iconTheme: IconThemeData(color: lys ? LysPalett.fjord : Colors.white),
        ),
        body: Center(
          child: _feilet
              ? _feilKort(context, lys)
              : Text(
                  ButikkCopy.a1_butikk_not_found,
                  key: const Key('a1_butikk_not_found'),
                  style: bText(
                    context,
                    13,
                    weight: FontWeight.w700,
                    color: lys ? LysPalett.tittel : Colors.white,
                  ),
                ),
        ),
      );
    }
    if (store == null) {
      // The store's water while it loads, so the drop lands on teal.
      return Scaffold(
        backgroundColor: lys ? LysPalett.ull : const Color(0xFF1E4F5C),
        body: Center(
          child: CircularProgressIndicator(
            color: lys ? LysPalett.fjord : Colors.white,
            semanticsLabel: _name,
          ),
        ),
      );
    }
    final body = store.isFashionOrGift
        ? MoteButikkScreen(store: store, api: _api, customerApi: _customer)
        : RestaurantButikkBody(
            key: _bodyKey,
            store: store,
            api: _api,
            customerApi: _customer,
            kasseApi: widget.kasseApi,
            section: _section,
          );
    // The Ægil-guide (L9495) over the store page: «+» and the store's own
    // free-delivery threshold.
    return Stack(
      fit: StackFit.expand,
      children: [
        body,
        Positioned.fill(
          child: AegilGuide(skjerm: 'butikk', tips: aegilGuideTips('butikk', gratisOver: store.offerMinAmountKr), nav: false),
        ),
      ],
    );
  }
}
