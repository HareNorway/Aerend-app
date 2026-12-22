import 'package:aerend_insights/aerend_insights.dart' show Insights, InsightsTap;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../onboarding/onb_maal.dart';

import '../../../data/ops/favourite_products.dart';
import '../../../data/ops/butikk_models.dart';
import '../../../networking/ops/ops_butikk_api.dart';
import '../../../networking/ops/ops_customer_api.dart';
import '../../common/auth/onboarding_kit.dart';
import '../../common/home/bergen/bergen_kit.dart';
import '../kit/bergen_css.dart';
import '../kit/bergen_kit.dart';
import '../kit/bergen_motion.dart';
import 'package:aerend_customer/utils/route_names.dart';
import '../hjem/hjem_harness.dart';
import '../hjem/hjem_vann.dart';
import 'butikk_copy.dart';
import 'produkt_launch.dart';
import '../kit/bergen_perf.dart';
import '../kit/vann_overganger.dart';
import 'kategori_modul.dart' show katVareIkon;
import '../../common/auth/launch/lf_css.dart' show CssShadow;
import '../../../theme/lys/lys_palett.dart';
import '../../common/auth/launch/lf_widgets.dart' show LfPillCta;
import '../kit/kurv_fly.dart';
import '../kit/delivery_line.dart';
import '../../../utils/utils.dart' show languages;
import '../kit/kn_trykk.dart';
import '../../../theme/lys/modus_scope.dart';

/// Lys plan: a design shadow list (outer shadows only) as [BoxShadow]s at
/// the screen scale; [onb] = the blur the way the dark twin beside it does.
List<BoxShadow> _lysSkygge(List<CssShadow> l, double s, {bool onb = true}) => [
  for (final c in l)
    if (!c.inset)
      BoxShadow(
        color: c.color,
        offset: Offset(c.dx * s, c.dy * s),
        blurRadius: onb ? onbBlur(c.blur * s) : c.blur * s,
        spreadRadius: c.spread * s,
      ),
];

/// The product sheet (`visProdukt` ≈L7214–7297 in `Ærend Kunde Bergen.dc.html`).
///
/// A dark sheet rising over a dimmed, blurred page (`arkOpp .46s`): a warm
/// "kitchen spotlight" hero with the product floating in it (`heroLoft`,
/// `heroSvev`, bokeh, steam, a pulsing ring), «Mest bestilt i kveld»,
/// "+N poeng" and "Klar på N min"; then name, description and price, the
/// product's option groups — sizes and single choices as the design's
/// «Størrelse» cards, add-ons as the «Tillegg» check list, a strength group
/// as the «Styrke» segment — the allergens, and the quantity + «Legg til».
///
/// Data: the menu row ([item]), the option groups (`options`), and
/// `ops.customer.product` for the description, allergens, prep time,
/// «Mest bestilt» and the Kjøp points rate. Anything missing stays hidden.
Future<void> showProduktSheet(
  BuildContext context, {
  required BergenMenuItem item,
  OpsButikkApi? api,
  OpsCustomerApi? customerApi,
  int? readyMinutes,
  bool mostOrdered = false,
  List<String> allergens = const [],
  List<BergenMenuItem> med = const [],
  String? storeName,
  int? leveringMin,
  String from = 'store',
}) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      settings: const RouteSettings(name: '${appRoutePrefix}produkt'),
      opaque: false,
      barrierDismissible: true,
      barrierLabel: ButikkCopy.a1_butikk_prod_lukk,
      barrierColor: Colors.transparent,
      // Bergen 29 Oct: Bølge up 520ms, down 380ms (`arkOvergang`).
      transitionDuration: kBolgeInn,
      reverseTransitionDuration: kBolgeUt,
      pageBuilder: (context, animation, _) => _ProduktRoute(
        animation: animation,
        // TestFlight 6: «Legg til» sends the hero picture flying into the basket (`flyTilKurv`).
        child: KurvFlyKort(child: ProduktSheet(
          item: item,
          api: api ?? OpsButikkApi(),
          customerApi: customerApi ?? OpsCustomerApi(),
          readyMinutes: readyMinutes,
          mostOrdered: mostOrdered,
          allergens: allergens,
          med: med,
          storeName: storeName,
          leveringMin: leveringMin,
          from: from,
        )),
      ),
    ),
  );
}

/// The dimmed, blurred backdrop (`rgba(15,25,32,.45)`, `blur(3px)`) and the
/// sheet's `arkOpp` rise.
class _ProduktRoute extends StatelessWidget {
  const _ProduktRoute({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.of(context).disableAnimations;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = reduced ? 1.0 : animation.value;
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).maybePop(),
                child: BackdropFilter(
                  enabled: BergenPerf.blurOn(context),
                  filter: BergenPerf.blur(context, 3 * t, 3 * t),
                  child: ColoredBox(color: rgba(15, 25, 32, .45 * t)),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: reduced ? child : bolgeArkRute(animation, child!, radius: 28),
            ),
          ],
        );
      },
    );
  }
}

class ProduktSheet extends StatefulWidget {
  const ProduktSheet({
    super.key,
    required this.item,
    required this.api,
    required this.customerApi,
    this.readyMinutes,
    this.mostOrdered = false,
    this.allergens = const [],
    this.options,
    this.detail,
    this.med = const [],
    this.storeName,
    this.leveringMin,
    this.from = 'store',
  });

  /// Insights v1.0 Step 7: where the product was opened from (`product.opened {from}`): `store` · `search` · `link` ….
  final String from;

  /// Dispatch v1.1 (customer guide §8): the store's delivery line under the name — «{butikk} · {min} min», or
  /// «{butikk} · Bare henting nå» while delivery is closed ([DeliveryLine]). No name: no line.
  final String? storeName;
  final int? leveringMin;

  /// «Ofte kjøpt med»: other dishes from the store.
  final List<BergenMenuItem> med;

  final BergenMenuItem item;
  final OpsButikkApi api;
  final OpsCustomerApi customerApi;
  final int? readyMinutes;
  final bool mostOrdered;
  final List<String> allergens;

  /// Preloaded options (tests).
  final BergenProductOptions? options;

  /// Preloaded `ops.customer.product` (tests).
  final BergenProductDetail? detail;

  /// A single-choice group the design shows as the «Styrke» segment.
  static bool isStrength(BergenOptionGroup g) =>
      g.single &&
      RegExp(
        r'styrke|sterk|chili|spice|spicy|strength',
        caseSensitive: false,
      ).hasMatch(g.name);

  @override
  State<ProduktSheet> createState() => _ProduktSheetState();
}

class _ProduktSheetState extends State<ProduktSheet> {
  BergenProductOptions? _options;
  BergenProductDetail? _detail;

  /// The options read failed (network / server): the error state with retry.
  bool _failed = false;

  /// V3-P1-09: «Legg i kurv» was tapped while the options were loading; the
  /// add runs once they arrive (it was a dead tap).
  bool _venter = false;
  int _qty = 1;
  int? _size;
  final Set<int> _picked = {};

  /// Bumped on every change of the sum: replays `prisTikk`.
  int _tick = 0;

  /// `pRull`: the hero folds over the first 190px of scroll.
  final ScrollController _rull = ScrollController();
  final ValueNotifier<double> _fold = ValueNotifier(0);

  /// «Ofte kjøpt med» already in the basket.
  final Set<int> _medLagt = {};

  @override
  void initState() {
    super.initState();
    Insights.i.track('product.opened', <String, Object?>{'from': widget.from}, null, widget.item.storeId > 0 ? widget.item.storeId : null,
        widget.item.id > 0 ? widget.item.id : null); // Insights v1.0 Step 7
    // The heart's state (Bergen Step 9); logged out, the call is a no-op.
    if (OpsCustomerApi.authParams() != null) unawaited(FavouriteProducts.instance.ensureLoaded());
    _options = widget.options;
    _detail = widget.detail;
    if (_options == null) _loadOptions();
    if (_detail == null) _loadDetail();
    _defaults();
    _rull.addListener(() {
      if (!mounted) return;
      _fold.value = produktRullE(_rull.offset, context.bs);
    });
    if (kDebugMode && HjemHarness.produktScroll != null) {
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted && _rull.hasClients) {
          _rull.jumpTo(HjemHarness.produktScroll! * context.bs);
        }
      });
    }
  }

  @override
  void dispose() {
    _rull.dispose();
    _fold.dispose();
    super.dispose();
  }

  Future<void> _addMed(BergenMenuItem m) async {
    if (m.utsolgt) {
      showBergenToast(context, ButikkCopy.a1_butikk_utsolgt_naa);
      return;
    }
    // Owner 2026-12-22: «Ofte med» with something to choose opens its own sheet over this one.
    if (await widget.api.trengerArk(m.id, kjent: m.hasSizes || m.hasColours)) {
      if (!mounted) return;
      await showProduktSheet(
        context,
        item: m,
        api: widget.api,
        customerApi: widget.customerApi,
        readyMinutes: widget.readyMinutes,
        storeName: widget.storeName,
        leveringMin: widget.leveringMin,
        from: widget.from,
      );
      return;
    }
    if (!mounted) return;
    final ok = await BergenCart.add(
      context,
      storeId: m.storeId,
      productId: m.id,
      toast: ButikkCopy.a1_butikk_prod_i_kurven(m.name),
    );
    if (ok && mounted) setState(() => _medLagt.add(m.id));
  }

  Future<void> _loadOptions() async {
    final o = await widget.api.optionsResult(widget.item.id);
    if (!mounted) return;
    setState(() {
      _failed = o.failed;
      _options = o.value;
      _defaults();
    });
    if (_venter) {
      _venter = false;
      unawaited(_add());
    }
  }

  Future<void> _loadDetail() async {
    final d = await widget.api.productDetailResult(widget.item.id);
    if (!mounted || d.value == null) return;
    setState(() {
      _detail = d.value;
      _defaults();
    });
  }

  void _retry() {
    setState(() => _failed = false);
    _loadOptions();
    if (_detail == null) _loadDetail();
  }

  /// A group's bounds: the legacy group's own, else the catalogue modifier
  /// of the same name (`ops.customer.product` `modifiers`).
  BergenOptionGroup _rules(BergenOptionGroup g) {
    if (g.min > 0 || g.max > 0) return g;
    final m = _detail?.modifiers
        .where((m) => m.name.toLowerCase() == g.name.toLowerCase())
        .firstOrNull;
    if (m == null) return g;
    return BergenOptionGroup(
      name: g.name,
      single: g.single || m.max == 1,
      required: g.required || m.required || m.min > 0,
      min: m.min,
      max: m.max,
      options: g.options,
    );
  }

  int _chosen(BergenOptionGroup g) => g.options.where((v) => _picked.contains(v.id)).length;

  /// The design opens on "Vanlig" — the standard, no-extra-cost choice —
  /// for sizes and for every required or strength group.
  static BergenVariant _standard(List<BergenVariant> options) =>
      options.firstWhere(
        (v) => v.inStock && v.priceDelta == 0,
        orElse: () =>
            options.firstWhere((v) => v.inStock, orElse: () => options.first),
      );

  void _defaults() {
    final o = _options;
    if (o == null) return;
    final sized = widget.item.hasSizes || (_detail?.hasSizes ?? false);
    if (_size == null && o.sizes.isNotEmpty && sized) {
      _size = _standard(o.sizes).id;
    }
    for (final g in o.groups) {
      if (!g.single || g.options.isEmpty) continue;
      if (g.options.any((v) => _picked.contains(v.id))) continue;
      if (g.required || ProduktSheet.isStrength(g)) {
        _picked.add(_standard(g.options).id);
      }
    }
  }

  /// The base price: øre from the catalogue when sent, else the menu row.
  double get _base => _detail?.priceKr ?? widget.item.price;

  double get _unit {
    final o = _options;
    var unit = _base;
    if (o != null) {
      final size = o.sizes.where((v) => v.id == _size).firstOrNull;
      if (size != null) unit += size.priceDelta;
      for (final g in o.groups) {
        for (final v in g.options) {
          if (_picked.contains(v.id)) unit += v.priceDelta;
        }
      }
    }
    return unit;
  }

  double get _sum => _unit * _qty;

  void _change(VoidCallback f) => setState(() {
    f();
    _tick++;
  });

  void _togglePick(BergenOptionGroup g, BergenVariant v) {
    if (!v.inStock) return;
    final r = _rules(g);
    // `max`: one more is refused with a toast, not silently dropped.
    if (!r.single && !_picked.contains(v.id) && !r.canAdd(_chosen(g))) {
      showBergenToast(context, ButikkCopy.a1_butikk_scr_maks(r.max));
      return;
    }
    _change(() {
      if (g.single) {
        for (final other in g.options) {
          _picked.remove(other.id);
        }
        _picked.add(v.id);
      } else if (!_picked.remove(v.id)) {
        _picked.add(v.id);
      }
    });
  }

  Future<void> _add() async {
    // Groups not read yet (loading or failed): their rules are unknown, so
    // a required choice could be skipped. Refuse until they are in.
    if (_options == null) {
      if (_failed) {
        showBergenToast(context, ButikkCopy.a1_butikk_scr_feil);
      } else {
        _venter = true;
      }
      return;
    }
    // V1-BUT-06: the store marked it sold out — checkout would refuse it (V1-BUT-05).
    if (widget.item.utsolgt) {
      showBergenToast(context, ButikkCopy.a1_butikk_utsolgt_naa);
      return;
    }
    // `min` / required: the first group still short is named in a toast.
    for (final g in _options?.groups ?? const <BergenOptionGroup>[]) {
      if (_rules(g).missing(_chosen(g))) {
        showBergenToast(
          context,
          ButikkCopy.a1_butikk_scr_mangler(
            g.name.isEmpty ? ButikkCopy.a1_butikk_prod_tillegg : g.name,
          ),
        );
        return;
      }
    }
    final name = widget.item.name;
    // Design `leggTilProdukt` → `leggTil` → `flyTilKurv()`: the dish flies at once, the sheet closes.
    kurvFly(context);
    final ok = await BergenCart.add(
      context,
      storeId: widget.item.storeId,
      productId: widget.item.id,
      quantity: _qty,
      sizeId: _size ?? 0,
      optionIds: _picked.toList(),
      toast: ButikkCopy.a1_butikk_prod_i_kurven(
        _qty > 1 ? '$_qty× $name' : name,
      ),
    );
    if (ok && mounted) Navigator.of(context).maybePop();
  }

  void _close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final mq = MediaQuery.of(context);
    final item = widget.item;
    final o = _options;
    final d = _detail;
    // EU-14 codes from the catalogue first, in the user's language.
    final allergens = widget.allergens.isNotEmpty
        ? widget.allergens
        : (d != null && d.allergenCodes.isNotEmpty)
        ? [for (final c in d.allergenCodes) ButikkCopy.a1_butikk_allergen(c)]
        : (d?.allergens ?? const <String>[]);

    final strength = o?.groups.where(ProduktSheet.isStrength).toList() ?? [];
    final cards =
        o?.groups
            .where((g) => g.single && !ProduktSheet.isStrength(g))
            .toList() ??
        [];
    final checks = o?.groups.where((g) => !g.single).toList() ?? [];

    // `trinnInn .4s` staggered .08s from .12s, as the design's sections.
    var step = 0;
    Widget trinn(Widget child) {
      final delay = 120.0 + 80 * step++;
      return _TrinnInn(delayMs: delay, child: child);
    }

    final sections = <Widget>[
      trinn(
        _Head(
          name: item.name,
          description: item.description ?? d?.description,
          price: _base,
          linje: (widget.storeName ?? '').trim().isEmpty
              ? null
              : DeliveryLine(
                  storeId: item.storeId,
                  foran: [widget.storeName!.trim()],
                  eta: widget.leveringMin == null ? null : languages.ops_dispatch_eta_min('${widget.leveringMin}'),
                  textKey: const Key('dsp_produkt_leveringslinje'),
                  style: bText(context, 11.5, weight: FontWeight.w700, color: context.aeM(rgba(255, 255, 255, .72), LysPalett.sekundar)),
                ),
        ),
      ),
      if (_failed && o == null)
        trinn(_Feil(onRetry: _retry)),
      if (o != null && o.sizes.isNotEmpty)
        trinn(
          ProduktTilvalg(
            tittel: ButikkCopy.a1_butikk_prod_storrelse,
            en: true,
            options: o.sizes,
            picked: {if (_size != null) _size!},
            keyPrefix: 'a1_butikk_prod_size_',
            onTap: (v) => _change(() {
                      _size = v.id;
            }),
          ),
        ),
      // `Tilvalg · {tittel}`: one choice as round checks, several as square.
      for (final g in [...cards, ...strength, ...checks].map(_rules))
        trinn(
          ProduktTilvalg(
            tittel: g.name.isEmpty ? ButikkCopy.a1_butikk_prod_tillegg : g.name,
            en: g.single,
            paakrevd: g.required,
            regel: g.single
                ? null
                : g.min > 0
                ? ButikkCopy.a1_butikk_scr_velg_min(g.min)
                : g.max > 0
                ? ButikkCopy.a1_butikk_scr_velg_opptil(g.max)
                : null,
            options: g.options,
            picked: _picked,
            keyPrefix: 'a1_butikk_prod_opt_',
            onTap: (v) => _togglePick(g, v),
          ),
        ),
      if (widget.med.isNotEmpty)
        trinn(
          Padding(
            padding: EdgeInsets.only(top: 4 * s),
            child: ProduktOfteMed(items: widget.med, lagt: _medLagt, onAdd: _addMed),
          ),
        ),
      trinn(_AllergenLine(allergens: allergens)),
    ];

    return Container(
      key: const Key('a1_butikk_produkt_sheet'),
      constraints: BoxConstraints(maxHeight: mq.size.height * .92),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30 * s)),
        // `.mkcb`: light `--lys-ull` with `--lys-arkskygge`.
        color: context.lys ? LysPalett.ull : null,
        gradient: context.lys
            ? null
            : cssLinear(
                180,
                const [Color(0xFF1E4F5C), Color(0xFF173E48), Color(0xFF122F3A)],
                const [0, .55, 1],
              ),
        boxShadow: context.aeM([
          BoxShadow(
            color: rgba(4, 18, 26, .9),
            offset: Offset(0, -24 * s),
            blurRadius: onbBlur(50 * s),
            spreadRadius: -18 * s,
          ),
        ], _lysSkygge(LysPalett.arkskygge, s)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ProduktHero(
                  fold: _fold,
                  imageUrl: item.imageUrl ?? d?.imageUrl,
                  ikon: katVareIkon(item.name, 0),
                  name: item.name,
                  sum: ButikkCopy.kr(_sum),
                  onClose: _close,
                  hjerte: item.id > 0 ? ProduktHjerte(productId: item.id) : null,
                ),
                Flexible(
                  // `pVann`: scrolled, the content sinks under a moving
                  // water surface.
                  child: HjemVann(
                    controller: _rull,
                    s: s,
                    bobler: false,
                    // TestFlight 6: the design's `boblerFri` — air bubbles rise in the sheet while it scrolls.
                    boblerFri: true,
                    bunn: false,
                    flate: (st) {
                      if (st <= 2) return null;
                      final f = math.min(1.0, st / 40);
                      return (y: 6 + 10 * f, a: f);
                    },
                    child: SingleChildScrollView(
                      controller: _rull,
                      // TestFlight 6: a real photo fills the hero to its edge, so the name and price card sat on
                      // it; with a photo the body starts 16 px down (the design's 4 px is for the cut-out dishes,
                      // which float inside the hero with room under them).
                      padding: EdgeInsets.fromLTRB(20 * s, ((item.imageUrl ?? d?.imageUrl ?? '').isNotEmpty ? 16 : 4) * s, 20 * s, 14 * s),
                      // Scroll perf (owner 2026-12-22): the content is one layer; a scroll frame moves it, nothing repaints.
                      child: RepaintBoundary(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < sections.length; i++) ...[
                            if (i > 0) SizedBox(height: 18 * s),
                            sections[i],
                          ],
                        ],
                      )),
                    ),
                  ),
                ),
                _TrinnInn(
                  delayMs: 500,
                  child: _BottomBar(
                    qty: _qty,
                    sum: _sum,
                    tick: _tick,
                    bottom: math.max(22 * s, mq.padding.bottom + 8 * s),
                    onMinus: _qty > 1 ? () => _change(() => _qty--) : null,
                    onPlus: () => _change(() => _qty++),
                    onAdd: _add,
                  ),
                ),
              ],
            ),
            bergenInsetTop(radius: 30 * s, alpha: context.aeM(.3, 0)),
          ],
        ),
      ),
    );
  }
}

/// The options could not be read: say so, with «Prøv igjen».
class _Feil extends StatelessWidget {
  const _Feil({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Column(
      key: const Key('a1_butikk_produkt_feil'),
      children: [
        Icon(Icons.wifi_off_rounded, size: 30 * s, color: context.aeM(rgba(255, 255, 255, .62), LysPalett.sekundar)),
        SizedBox(height: 8 * s),
        Text(
          ButikkCopy.a1_butikk_scr_feil,
          textAlign: TextAlign.center,
          style: bText(context, 13, weight: FontWeight.w700, color: context.aeM(Colors.white, LysPalett.tittel)),
        ),
        SizedBox(height: 12 * s),
        BergenCta3d(
          key: const Key('a1_butikk_produkt_prov_igjen'),
          label: ButikkCopy.a1_butikk_scr_prov_igjen,
          onPressed: onRetry,
        ),
      ],
    );
  }
}

// ── motion ──────────────────────────────────────────────────────────────────

/// `trinnInn .4s <delay> cubic-bezier(.2,.9,.3,1)` — up 18px, faded in.
class _TrinnInn extends StatelessWidget {
  const _TrinnInn({required this.delayMs, required this.child});

  final double delayMs;
  final Widget child;

  @override
  Widget build(BuildContext context) => BergenOnce(
    durationMs: 400,
    delayMs: delayMs,
    child: child,
    builder: (context, p, child) {
      final e = kSkjermInn.transform(p);
      return Opacity(
        opacity: p.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 18 * context.bs * (1 - e)),
          child: child,
        ),
      );
    },
  );
}

/// `prisTikk .28s` — the number rises 6px into place; replays on [tick].
class _PrisTikk extends StatelessWidget {
  const _PrisTikk({required this.tick, required this.child});

  final int tick;
  final Widget child;

  @override
  Widget build(BuildContext context) => BergenOnce(
    key: ValueKey(tick),
    durationMs: 280,
    child: child,
    builder: (context, p, child) {
      final e = Curves.easeOut.transform(p);
      return Opacity(
        opacity: .3 + .7 * e,
        child: Transform.translate(
          offset: Offset(0, 6 * context.bs * (1 - e)),
          child: child,
        ),
      );
    },
  );
}

// ── hero: the kitchen spotlight ─────────────────────────────────────────────

// ── hero pills ──────────────────────────────────────────────────────────────

/// A 24-unit stroked icon path, scaled to the paint size.
class _IconPainter extends CustomPainter {
  _IconPainter(this.color, this.stroke, this.path);

  final Color color;
  final double stroke;
  final Path Function(double k) path;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    canvas.drawPath(
      path(k),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.color != color;
}

// ── body ────────────────────────────────────────────────────────────────────

class _Head extends StatelessWidget {
  const _Head({
    required this.name,
    required this.description,
    required this.price,
    this.linje,
  });

  final String name;
  final String? description;
  final double price;

  /// Dispatch v1.1: the store's [DeliveryLine] under the name.
  final Widget? linje;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                key: const Key('a1_butikk_produkt_navn'),
                style: bDisplay(
                  context,
                  22,
                  weight: FontWeight.w800,
                  letterSpacingEm: -.025,
                  height: 1.1,
                  color: context.aeM(Colors.white, LysPalett.tittel),
                ),
              ),
              if (linje case final l?) ...[
                SizedBox(height: 4 * s),
                l,
              ],
              if (description != null) ...[
                SizedBox(height: 5 * s),
                Text(
                  description!,
                  style: bText(
                    context,
                    12,
                    weight: FontWeight.w600,
                    height: 1.45,
                    color: context.aeM(rgba(255, 255, 255, .66), LysPalett.sekundar),
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(width: 12 * s),
        _Glass(
          radius: 16 * s,
          padding: EdgeInsets.symmetric(horizontal: 12 * s, vertical: 9 * s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                ButikkCopy.kr(price),
                style: bDisplay(
                  context,
                  19,
                  weight: FontWeight.w800,
                  height: 1,
                  color: context.aeM(Colors.white, LysPalett.tittel),
                ),
              ),
              SizedBox(height: 3 * s),
              Text(
                ButikkCopy.a1_butikk_prod_inkl_mva,
                style: bText(
                  context,
                  9.5,
                  weight: FontWeight.w700,
                  color: context.aeM(rgba(255, 255, 255, .55), LysPalett.dempet),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// `linear-gradient(180deg,rgba(255,255,255,a),rgba(255,255,255,b))`, the
/// hairline, the inset top and the soft drop.
class _Glass extends StatelessWidget {
  const _Glass({
    required this.radius,
    required this.padding,
    required this.child,
  });

  final double radius;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    // `.mkco` light: `--lys-hvit`, `--lys-kant`, `--lys-kortskygge`, no inset.
    final lys = context.lys;
    return BergenCssShadow(
      radius: radius,
      shadows: lys
          ? _lysSkygge(LysPalett.kortskygge, s, onb: false)
          : [
              BoxShadow(
                color: rgba(4, 18, 26, .85),
                offset: Offset(0, 10 * s),
                blurRadius: 20 * s,
                spreadRadius: -12 * s,
              ),
            ],
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          color: lys ? LysPalett.hvit : null,
          gradient: lys
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [rgba(255, 255, 255, .16), rgba(255, 255, 255, .07)],
                ),
          border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, .22)),
        ),
        child: Stack(
          children: [
            bergenInsetTop(radius: radius, alpha: lys ? 0 : .3),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

class _AllergenLine extends StatelessWidget {
  const _AllergenLine({required this.allergens});

  final List<String> allergens;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    // `.mkcs` light: `--lys-hvit`, `--lys-kant`, `--lys-sekundar` text and
    // `--lys-kortskygge`; the icon `.mku` stroke `#1E4F5C`.
    final lys = context.lys;
    return Container(
      key: const Key('a1_butikk_produkt_allergener'),
      padding: EdgeInsets.symmetric(horizontal: 12 * s, vertical: 9 * s),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14 * s),
        color: lys ? LysPalett.hvit : rgba(255, 255, 255, .08),
        border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, .14)),
        boxShadow: lys ? _lysSkygge(LysPalett.kortskygge, s) : null,
      ),
      child: Row(
        children: [
          CustomPaint(
            size: Size.square(14 * s),
            painter: _IconPainter(
              lys ? LysPalett.fjord : const Color(0xFF9FD3DE),
              2,
              (k) => Path()
                ..addOval(
                  Rect.fromCircle(
                    center: Offset(12 * k, 12 * k),
                    radius: 9 * k,
                  ),
                )
                ..moveTo(12 * k, 8 * k)
                ..lineTo(12 * k, 13 * k)
                ..moveTo(12 * k, 16 * k)
                ..lineTo(12.01 * k, 16 * k),
            ),
          ),
          SizedBox(width: 9 * s),
          Expanded(
            child: Text(
              allergens.isEmpty
                  ? ButikkCopy.a1_butikk_info_allergen_missing
                  : ButikkCopy.a1_butikk_prod_allergen_linje(
                      allergens.join(', '),
                    ),
              style: bText(
                context,
                11.5,
                weight: FontWeight.w700,
                color: lys ? LysPalett.sekundar : rgba(255, 255, 255, .75),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── the bar: quantity and «Legg til» ────────────────────────────────────────

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.qty,
    required this.sum,
    required this.tick,
    required this.bottom,
    required this.onMinus,
    required this.onPlus,
    required this.onAdd,
  });

  final int qty;
  final double sum;
  final int tick;
  final double bottom;
  final VoidCallback? onMinus;
  final VoidCallback onPlus;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final lys = context.lys;
    Widget step(IconData icon, VoidCallback? onTap, String key, Color color) =>
        OnbPressable(
          key: Key(key),
          onTap: onTap,
          pressDy: 0,
          pressScale: .8,
          child: SizedBox(
            width: 42 * s,
            height: 44 * s,
            child: Icon(icon, size: 20 * s, color: color),
          ),
        );
    return Container(
      padding: EdgeInsets.fromLTRB(14 * s, 10 * s, 14 * s, bottom),
      // `.mkct` light: `linear-gradient(180deg,rgba(247,251,253,0),var(--lys-ull) 40%)`.
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: lys
              ? const [Color.fromRGBO(247, 251, 253, 0), LysPalett.ull]
              : const [Color(0x00122F3A), Color(0xFF122F3A)],
          stops: const [0, .4],
        ),
      ),
      child: BergenCssShadow(
        radius: 999,
        // `.mkcu` light: `box-shadow:none`.
        shadows: lys
            ? const []
            : [
                BoxShadow(
                  color: rgba(4, 18, 26, .9),
                  offset: Offset(0, 18 * s),
                  blurRadius: 34 * s,
                  spreadRadius: -16 * s,
                ),
              ],
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            enabled: BergenPerf.blurOn(context, secondary: true),
            filter: BergenPerf.blur(context, 15, 15),
            child: Container(
              padding: EdgeInsets.all(6 * s),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                // `.mkcu` light: `--lys-hvit` with `--lys-kant`.
                color: lys ? LysPalett.hvit : rgba(255, 255, 255, .1),
                border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, .22)),
              ),
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      // `.mkcv` light: `--lys-dis`, `box-shadow:none`.
                      color: lys ? LysPalett.dis : rgba(0, 0, 0, .3),
                      border: Border(
                        bottom: BorderSide(color: lys ? const Color(0x00000000) : rgba(255, 255, 255, .12)),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        step(
                          Icons.remove_rounded,
                          onMinus,
                          'a1_butikk_qty_minus',
                          // `.mk6` light: `--lys-sekundar` (disabled: the
                          // dark mode's .35/.7 ratio).
                          lys
                              ? LysPalett.sekundar.withValues(alpha: onMinus == null ? .5 : 1)
                              : rgba(255, 255, 255, onMinus == null ? .35 : .7),
                        ),
                        SizedBox(
                          width: 24 * s,
                          child: _PrisTikk(
                            tick: qty,
                            child: Text(
                              '$qty',
                              key: const Key('a1_butikk_qty'),
                              textAlign: TextAlign.center,
                              style: bText(
                                context,
                                15,
                                weight: FontWeight.w800,
                                color: lys ? LysPalett.tittel : Colors.white,
                              ),
                            ),
                          ),
                        ),
                        step(
                          Icons.add_rounded,
                          onPlus,
                          'a1_butikk_qty_plus',
                          // `.mkcw` light: `--lys-glod-tekst`.
                          lys ? LysPalett.glodTekst : const Color(0xFFF9A273),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 10 * s),
                  Expanded(
                    child: OnbMaal(
                      id: 'legg-ark',
                      radius: 26,
                      child: InsightsTap(element: 'product.add', withPosition: true, child: OnbPressable(
                      key: const Key('a1_butikk_produkt_legg'),
                      onTap: onAdd,
                      // TestFlight 6: the press is the design's `knTrykk` (squash + ground rings), not a 2 px nudge.
                      pressDy: 0,
                      child: KnTrykk(
                      hoyde: 52 * s,
                      lys: lys,
                      s: s,
                      child: IgnorePointer(
                        // TestFlight 6: the design's `data-kn="o"` pill — `linear-gradient(#F68450,#E65A28)`, the insets,
                        // `aeKnSvev 3.4s -2.3s` over its `aeKnSkygge` shadow (`--knSk`: dark over the night sheet, fjord
                        // over Lys).
                        child: LfPillCta(
                          onTap: onAdd,
                          height: 52 * s,
                          phaseMs: -2300,
                          s: s,
                          skygge: lys ? const Color.fromRGBO(30, 79, 92, .36) : const Color.fromRGBO(0, 10, 14, .55),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  ButikkCopy.a1_butikk_prod_legg_kort,
                                  style: bText(
                                    context,
                                    14.5,
                                    weight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(width: 8 * s),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minWidth: 56 * s,
                                  ),
                                  child: _PrisTikk(
                                    tick: tick,
                                    child: Text(
                                      ButikkCopy.a1_butikk_prod_sum(
                                        ButikkCopy.kr(sum),
                                      ),
                                      key: const Key(
                                        'a1_butikk_produkt_sum',
                                      ),
                                      textAlign: TextAlign.right,
                                      style: bText(
                                        context,
                                        14.5,
                                        weight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      )),
                    )),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
