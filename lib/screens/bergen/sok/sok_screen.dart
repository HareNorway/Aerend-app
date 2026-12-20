import 'package:aerend_customer/screens/bergen/kasse/kasse_copy.dart' show KasseCopy;
import 'package:aerend_insights/aerend_insights.dart' show Insights, InsightsImpression;
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../data/ops/butikk_models.dart';
import '../../../data/ops/sok_models.dart';
import '../../../networking/ops/ops_customer_api.dart';
import '../../../utils/utils.dart';
import '../../common/auth/onboarding_kit.dart';
import '../../common/homeMainV1/home_main_v1.dart';
import '../../common/home/bergen/bergen_kit.dart';
import '../../common/home/bergen/bergen_nav.dart';
import '../aegil/aegil_entry.dart';
import '../hjem/hjem_harness.dart';
import '../butikk/produkt_sheet.dart';
import '../kit/bergen_css.dart';
import '../kit/br_pal.dart';
import '../kit/scene_gl.dart';
import '../kit/bergen_kit.dart';
import '../kit/bergen_motion.dart';
import 'sok_copy.dart';
import 'sok_oversikt.dart';
import '../../../ui/kit/ae_haptic.dart';
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../kit/bergen_bilde.dart';
import '../kit/delivery_line.dart';

/// `sok` (L5122–5297 in `Ærend Kunde Launch.dc.html`).
///
/// Ægil landed at Flesland under the "BERGEN?" sign, asking "Hva leter du
/// etter?"; below, a teal panel with the design's four states: `sokTom`
/// (`Søk · Oversikt`: Nylige søk, Spør Ægil, Populært i Bergen nå, Ukens
/// oppdrag), `sokOnske` (the text reads like an errand — ask Ægil),
/// `sokHarTreff` + `sokVanlig` (shops, a product grid and the compare card)
/// and `sokIngen` (no hits — let Ægil find the nearest).
///
/// The screen has no field of its own: the design types into the nav pill.
/// In the shell, [controller] is that pill's field (the orb opened this
/// screen and closes it again). At `/bergen/sok` the screen mounts the same
/// nav, already in search mode, and closing it pops the route.
///
/// Results come from the app's search endpoints through
/// [OpsCustomerApi.search]; "Populært nå" from `ops.search.trending`; the
/// mission from agil-2's `points.mission` (guarded — hidden on 404).
class SokScreen extends StatefulWidget {
  const SokScreen({
    super.key,
    this.initialQuery,
    this.api,
    this.controller,
    this.onClose,
  });

  /// Overrides the route's `q` argument.
  final String? initialQuery;

  /// Injected in tests.
  final OpsCustomerApi? api;

  /// The shell's nav field. Null: the screen owns a field and its own nav.
  final TextEditingController? controller;

  /// The shell closes Søk; standalone, the route pops.
  final VoidCallback? onClose;

  static const String prefRecent = 'a1_sok_recent';
  static const int maxRecent = 6;

  /// `onske` (design `sokVals`): four or more words, or an errand word.
  static bool isWish(String q) {
    final ql = q.trim().toLowerCase();
    if (ql.isEmpty) return false;
    final words = ql.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    if (words >= 4) return true;
    if (ql.contains('?')) return true;
    return RegExp(
      r'\b(for|under|til|noe|billig|billigste|uten|med|kr)\b',
    ).hasMatch(ql);
  }

  /// A wish's search words (design `sokVals` scores word by word): the server
  /// matches the whole text, so «kylling til middag» found nothing. Errand
  /// words, numbers and short words drop out; the two longest words are left.
  static List<String> nokkelord(String q) {
    const stopp = {
      'for', 'under', 'over', 'til', 'noe', 'noen', 'billig', 'billigste',
      'uten', 'med', 'kr', 'og', 'eller', 'på', 'som', 'jeg', 'vil', 'kan',
      'meg', 'oss', 'det', 'den', 'fra', 'helst', 'litt', 'gjerne', 'skal',
      'trenger', 'kjøpe', 'bestille', 'finn', 'finne', 'hjelp', 'ønsker',
      'god', 'godt', 'gode', 'tre', 'fire', 'fem', 'seks', 'sju', 'syv',
      'åtte', 'mange', 'alle', 'the', 'and', 'with', 'some', 'cheap', 'want',
    };
    final ord = <String>[];
    for (final w in q.toLowerCase().split(RegExp(r'[^a-zæøå0-9]+'))) {
      if (w.length < 3 || RegExp(r'\d').hasMatch(w) || stopp.contains(w)) continue;
      if (!ord.contains(w)) ord.add(w);
    }
    final lengst = [...ord]..sort((a, b) => b.length.compareTo(a.length));
    final valgt = lengst.take(2).toSet();
    return [for (final w in ord) if (valgt.contains(w)) w];
  }

  /// `sokNylig`, newest first: `[{ t, n }]` (older builds stored bare
  /// strings; those read as "Akkurat nå").
  static List<SokNylig> readNylig() {
    final raw = prefGetString(prefRecent);
    if (raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      final now = DateTime.now().millisecondsSinceEpoch;
      return [
        for (final e in list)
          if (e is Map && '${e['t'] ?? ''}'.isNotEmpty)
            SokNylig('${e['t']}', (e['n'] as num?)?.toInt() ?? now)
          else if (e is String && e.isNotEmpty)
            SokNylig(e, now),
      ];
    } catch (_) {
      return const [];
    }
  }

  static List<String> readRecent() => [for (final n in readNylig()) n.t];

  static void _writeNylig(List<SokNylig> list) => prefSetString(
    prefRecent,
    jsonEncode([
      for (final n in list.take(maxRecent)) {'t': n.t, 'n': n.n},
    ]),
  );

  /// `sokLagre(q)`: two characters or more, to the front, once.
  static void remember(String q) {
    final term = q.trim();
    if (term.length < 2) return;
    _writeNylig([
      SokNylig(term, DateTime.now().millisecondsSinceEpoch),
      ...readNylig().where((e) => e.t.toLowerCase() != term.toLowerCase()),
    ]);
  }

  /// The ✕ on a Nylige søk chip.
  static void forget(String term) =>
      _writeNylig(readNylig().where((e) => e.t != term).toList());

  /// "Tøm".
  static void forgetAll() => prefSetString(prefRecent, '[]');

  /// Debug harness: `[[term, hoursAgo], …]` as the recent searches.
  static void harnessNylig(List<List<Object>> l) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _writeNylig([
      for (final e in l)
        SokNylig('${e[0]}', now - ((e[1] as num) * 3600e3).round()),
    ]);
  }

  @override
  State<SokScreen> createState() => SokScreenState();
}

class SokScreenState extends State<SokScreen> {
  TextEditingController? _own;
  Timer? _debounce;
  int _seq = 0;
  bool _routeRead = false;
  String _lastQ = '';

  SokTreff? _treff;
  List<SokNylig> _recent = const [];
  List<SokTrend> _trending = const [];
  Map<String, dynamic>? _mission;

  /// Standalone: the nav this screen mounts, held in search mode.
  final ValueNotifier<bool> _navOpen = ValueNotifier(true);
  final ValueNotifier<int> _cartCount = ValueNotifier(
    prefGetInt(prefCartCount),
  );

  OpsCustomerApi get _api => widget.api ?? OpsCustomerApi();

  TextEditingController get _field =>
      widget.controller ?? (_own ??= TextEditingController());

  String get _q => _field.text.trim();

  @override
  void initState() {
    super.initState();
    _recent = SokScreen.readNylig();
    _field.addListener(_onChanged);
    _navOpen.addListener(_onNav);
    _load();
    if (_q.isNotEmpty) _onChanged();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeRead) return;
    _routeRead = true;
    final q =
        widget.initialQuery ??
        (widget.controller == null ? BergenRoutes.argsOf(context)['q'] : null);
    if (q != null && q.trim().isNotEmpty) {
      _field.text = q.trim();
    }
  }

  @override
  void didUpdateWidget(SokScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _own)?.removeListener(_onChanged);
      _field.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    _sendSok();
    _debounce?.cancel();
    _field.removeListener(_onChanged);
    _own?.dispose();
    _navOpen.dispose();
    _cartCount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (kDebugMode && HjemHarness.sokPop) {
      // Debug harness only: the prototype's rows (L5259).
      setState(
        () => _trending = const [
          SokTrend('fiskesuppe', 38),
          SokTrend('kanelboller', 21),
          SokTrend('pizza', 17),
        ],
      );
    }
    final trending = await _api.trendingItems();
    if (mounted && trending.isNotEmpty) setState(() => _trending = trending);
    final mission = await _api.mission();
    if (mounted) {
      setState(() => _mission = mission?['mission'] as Map<String, dynamic>?);
    }
  }

  void _onChanged() {
    final q = _q;
    if (q == _lastQ) return;
    _lastQ = q;
    _debounce?.cancel();
    // A wish still searches: the design lists hits under the Ægil card.
    if (q.length < 2) {
      setState(() => _treff = null);
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    final seq = ++_seq;
    final ord = SokScreen.isWish(q) ? SokScreen.nokkelord(q) : const <String>[];
    final result = ord.isEmpty
        ? await _api.search(q)
        : SokTreff.flett(await Future.wait(ord.map(_api.search)));
    if (!mounted || seq != _seq) return;
    setState(() => _treff = result);
    // A search the server never answered is not «no result» (V3-P9-02).
    if (!result.feilet) _sist = (q.trim(), result.total);
  }

  // Insights v1.0 Step 5 (spec §3.4): the search the customer stayed on — sent when they press Enter, open a hit or
  // leave, once per text (typing «s», «su», «sus» is one search). Its text is lower case and at most 60 characters
  // (also cut on the server). Zero hits is what «search terms with no result» counts.
  (String, int)? _sist;
  String? _sendt;

  void _sendSok() {
    final s = _sist;
    if (s == null || s.$1.isEmpty || s.$1 == _sendt) return;
    _sendt = s.$1;
    final String t = s.$1.toLowerCase();
    Insights.i.track('search.submitted', <String, Object?>{'text': t.length > 60 ? t.substring(0, 60) : t, 'results': s.$2});
  }

  void _aapnet(String type, int id, int position) {
    _sendSok();
    Insights.i.track('search.result_opened', <String, Object?>{'position': position, 'item_type': type, 'item_id': '$id'});
  }

  void _onNav() {
    if (!_navOpen.value) _close();
  }

  void _close() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _setField(String term) => _field.value = TextEditingValue(
    text: term,
    selection: TextSelection.collapsed(offset: term.length),
  );

  /// `sokEks*`: the example goes into the field.
  void _use(String term) => _setField(term);

  /// `sokPop*`: into the field, and remembered.
  void _usePop(String term) {
    _setField(term);
    SokScreen.remember(term);
    setState(() => _recent = SokScreen.readNylig());
  }

  /// A Nylige søk chip: into the field, and the field takes focus.
  void _useNylig(String term) {
    _setField(term);
    BergenBottomNav.focusSearch.value++;
  }

  void _forget(String term) {
    SokScreen.forget(term);
    setState(() => _recent = SokScreen.readNylig());
  }

  void _forgetAll() {
    SokScreen.forgetAll();
    setState(() => _recent = const []);
  }

  /// `sokTast` Enter / `sokGaa`: remembered; to Ægil when it is a wish or
  /// found nothing, else the field lets go of the keyboard.
  void submit() {
    final q = _q;
    if (q.isEmpty) return;
    _sendSok();
    SokScreen.remember(q);
    setState(() => _recent = SokScreen.readNylig());
    if (SokScreen.isWish(q) || (_treff?.isEmpty ?? false)) {
      _askAegil(q);
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  /// `sokTilAegil` / `tilAgent`.
  void _askAegil([String? draft]) {
    AeHaptikk.tikk();
    final q = draft ?? _q;
    BergenRoutes.push<void>(context, kAegilRoute, arguments: {'q': q});
  }

  void _openStore(int id, String name) {
    _aapnet('store', id, _treff?.butikker.indexWhere((SokButikk b) => b.id == id) ?? -1);
    _pushStore(id, name);
  }

  void _pushStore(int id, String name) => BergenRoutes.pushOr(
    context,
    '/bergen/butikk/$id',
    arguments: {'name': name, 'from': 'search'},
    orElse: () => showBergenToast(context, BergenRoutes.kommerSnart),
  );

  /// A hit opens its store with the product sheet on top (`gaa('butikk')` +
  /// `produkt`), so «Legg til» lands the customer on the store page with the
  /// basket bar. Without the route, the sheet alone.
  void _openProduct(SokProdukt p) {
    _aapnet('product', p.id, _treff?.produkter.indexOf(p) ?? -1);
    FocusManager.instance.primaryFocus?.unfocus();
    BergenRoutes.pushOr(
      context,
      '/bergen/butikk/${p.storeId}',
      arguments: {'name': p.storeName, 'product_id': '${p.id}', 'from': 'search'},
      orElse: () => showProduktSheet(
        context,
        from: 'search',
        item: BergenMenuItem(
          id: p.id,
          name: p.name,
          storeId: p.storeId,
          storeName: p.storeName,
          price: p.price,
          wasPrice: p.wasPrice,
          imageUrl: p.imageUrl,
        ),
      ),
    );
  }

  /// `tilMeg` — Ukens oppdrag lives on Meg.
  void _tilMeg() {
    final shell = context.findAncestorStateOfType<HomeMainV1State>();
    if (shell != null) {
      shell.switchToTab(BergenTab.me.index);
    } else {
      BergenRoutes.push(context, '/bergen/meg');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final safeTop = MediaQuery.paddingOf(context).top;
    // The design's hero is laid out under a 30px fake status bar; the real
    // one moves everything below it down by the difference.
    final dy = math.max(0.0, safeTop - 30 * s);
    final panelTop = 290 * s + dy;

    final screen = BergenOnce(
      durationMs: 340,
      builder: (context, p, child) {
        final e = kSkjermInn.transform(p);
        return Opacity(
          opacity: e.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - e)),
            child: Transform.scale(scale: .985 + .015 * e, child: child),
          ),
        );
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: cssLinear(
            180,
            const [
              Color(0xFF7E93A3),
              Color(0xFF9FB2BD),
              Color(0xFFB6BFB8),
              Color(0xFF456E7C),
              Color(0xFF2F5462),
              Color(0xFF1E4F5C),
              Color(0xFF173E48),
            ],
            const [0, .14, .19, .22, .34, .342, 1],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: panelTop,
              child: ModusStatusMork(child: _Hero(dy: dy)),
            ),
            Positioned(
              top: safeTop + 10 * s,
              left: 16 * s,
              right: 16 * s,
              child: const _Bubble(),
            ),
            Positioned(
              top: panelTop,
              left: 0,
              right: 0,
              bottom: 0,
              child: _panel(context),
            ),
          ],
        ),
      ),
    );

    if (widget.controller != null) {
      return Material(type: MaterialType.transparency, child: screen);
    }
    return Scaffold(
      backgroundColor: BergenColors.teal3,
      body: Stack(
        children: [
          Positioned.fill(child: screen),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: BergenBottomNav(
              index: -1,
              onTab: (_) => _close(),
              cartCount: _cartCount,
              onSearch: (_) => submit(),
              onAegil: _askAegil,
              showHint: false,
              searchController: _field,
              searchOpen: _navOpen,
              // A copy of the nav over the shell's own: the Meg tab's global
              // key must not be mounted twice (closing Søk asserted).
              merkMeg: false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final s = context.bs;
    final q = _q;
    final wish = q.isNotEmpty && SokScreen.isWish(q);
    final vanlig = q.isNotEmpty && !wish;
    final treff = q.isNotEmpty ? _treff : null;
    final ingen = vanlig && q.length >= 2 && treff != null && treff.isEmpty;
    final feilet = ingen && treff.feilet;
    final lys = context.lys;

    // `.mk4t` (erSok): in Lys `--lys-ull` with `--lys-arkskygge`, no rim, no top light.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26 * s)),
        color: lys ? LysPalett.ull : null,
        gradient: lys
            ? null
            : cssLinear(
                180,
                const [Color(0xFF22586A), Color(0xFF1B4854), Color(0xFF173E48)],
                const [0, .4, 1],
              ),
        boxShadow: [
          lys
              ? BoxShadow(
                  color: const Color.fromRGBO(15, 31, 43, .35),
                  offset: Offset(0, -24 * s),
                  blurRadius: onbBlur(50 * s),
                  spreadRadius: -20 * s,
                )
              : BoxShadow(
                  color: rgba(4, 18, 26, .8),
                  offset: Offset(0, -16 * s),
                  blurRadius: onbBlur(34 * s),
                  spreadRadius: -18 * s,
                ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26 * s)),
        border: Border.all(color: lys ? const Color(0x00000000) : rgba(255, 255, 255, .14)),
      ),
      child: Stack(
        children: [
          bergenInsetTop(radius: 26 * s, alpha: lys ? 0 : .28),
          ClipRRect(
            borderRadius: BorderRadius.vertical(top: Radius.circular(26 * s)),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                0,
                6 * s,
                0,
                bergenNavReserve(context) + 22 * s,
              ),
              children: [
                if (q.isEmpty)
                  SokOversikt(
                    nylig: _recent,
                    onNylig: _useNylig,
                    onFjern: _forget,
                    onTom: _forgetAll,
                    onAegil: () => _askAegil(''),
                    onEksempel: _use,
                    populaert: _trending,
                    onPopulaert: _usePop,
                    oppdrag: _mission,
                    onOppdrag: _tilMeg,
                  ),
                for (final w in <Widget>[
                  if (wish)
                    _WishCard(
                      key: ValueKey('onske-$q'),
                      query: q,
                      onTap: () => _askAegil(),
                    ),
                  if (treff != null && !treff.isEmpty)
                    _Results(
                      treff: treff,
                      onStore: (b) => _openStore(b.id, b.name),
                      onProduct: _openProduct,
                    ),
                  if (vanlig) _CompareCard(query: q, onTap: () => _askAegil()),
                  if (ingen)
                    _NoHits(
                      query: q,
                      onAsk: feilet ? () => _search(q) : () => _askAegil(),
                      feilet: feilet,
                    ),
                ])
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16 * s),
                    child: w,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── shared pieces ───────────────────────────────────────────────────────────

const List<Color> _kOrange = [Color(0xFFF58A55), Color(0xFFE95C2C)];
const String _kGevir = 'assets/images/dashboard/sok_gevir.png';
const String _kNoresto = 'assets/images/dashboard/noresto.png';

/// `linear-gradient(180deg,rgba(255,255,255,.14),rgba(255,255,255,.07))`,
/// the white hairline and the soft drop every glass card on the panel has.
/// Lys (`.mk4x` / `.mk4z` / `.mk16`): `--lys-hvit`, a 1px `--lys-kant-farge`
/// border and the card shadow, no top light.
class _Glass extends StatelessWidget {
  const _Glass({
    super.key,
    required this.radius,
    required this.padding,
    required this.child,
    this.top = .14,
    this.bottom = .07,
    this.border = .22,
    this.inset = .3,
  });

  final double radius;
  final EdgeInsets padding;
  final Widget child;
  final double top;
  final double bottom;
  final double border;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final lys = context.lys;
    return BergenCssShadow(
      radius: radius,
      shadows: lys
          ? sokKortskygge(s)
          : [
              BoxShadow(
                color: rgba(4, 18, 26, .8),
                offset: Offset(0, 14 * s),
                blurRadius: 24 * s,
                spreadRadius: -16 * s,
              ),
            ],
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          color: lys ? LysPalett.hvit : null,
          gradient: lys
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [rgba(255, 255, 255, top), rgba(255, 255, 255, bottom)],
                ),
          border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, border)),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -padding.left,
              right: -padding.right,
              top: -padding.top,
              bottom: -padding.bottom,
              child: Stack(
                children: [bergenInsetTop(radius: radius, alpha: lys ? 0 : inset)],
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

/// `linear-gradient(160deg,#2A6272,#1E4F5C 60%,#173E48)` with the mint ring —
/// the Spør Ægil card and the compare card. Lys (`.mk50`): `--lys-mint-dis`,
/// a 1.5px `rgba(11,107,87,.25)` border, no shadow.
BoxDecoration _aegilDeco(
  BuildContext context,
  double radius, {
  double lift = 20,
}) {
  final s = context.bs;
  if (context.lys) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      color: LysPalett.mintDis,
      border: Border.all(color: const Color.fromRGBO(11, 107, 87, .25), width: 1.5),
    );
  }
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: cssLinear(
      160,
      const [Color(0xFF2A6272), Color(0xFF1E4F5C), Color(0xFF173E48)],
      const [0, .6, 1],
    ),
    border: Border.all(color: rgba(92, 224, 184, .45), width: 1.5),
    boxShadow: [
      BoxShadow(color: rgba(92, 224, 184, .1), spreadRadius: 4 * s),
      BoxShadow(
        color: rgba(30, 79, 92, .7),
        offset: Offset(0, (lift == 20 ? 20 : 14) * s),
        blurRadius: onbBlur((lift == 20 ? 34 : 24) * s),
        spreadRadius: (lift == 20 ? -16 : -14) * s,
      ),
    ],
  );
}

/// The design's 3D orange pill (`#F58A55 → #E95C2C`, a hard 2–3px drop).
class _OrangePill extends StatelessWidget {
  const _OrangePill({
    required this.height,
    required this.child,
    this.padding,
    this.width,
    this.drop = 3,
    this.soft = const [10, 16, -6],
  });

  final double height;
  final double? width;
  final EdgeInsets? padding;
  final Widget child;
  final double drop;
  final List<double> soft;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Container(
      height: height,
      width: width,
      padding: padding,
      alignment: Alignment.center,
      decoration: CssDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _kOrange,
        ),
        boxShadow: [
          BoxShadow(color: rgba(150, 60, 15, .85), offset: Offset(0, drop * s)),
          if (soft.isNotEmpty)
            BoxShadow(
              color: rgba(120, 50, 10, .72),
              offset: Offset(0, soft[0] * s),
              blurRadius: onbBlur(soft[1] * s),
              spreadRadius: soft[2] * s,
            ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          bergenInsetTop(
            radius: 999,
            height: 1,
            alpha: .35,
            pad: padding ?? EdgeInsets.zero,
          ),
          child,
        ],
      ),
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({required this.size, required this.color, this.stroke = 2.4});

  final double size;
  final Color color;
  final double stroke;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _PathPainter(
      color,
      stroke,
      (k) => Path()
        ..moveTo(9 * k, 6 * k)
        ..lineTo(15 * k, 12 * k)
        ..lineTo(9 * k, 18 * k),
    ),
  );
}

/// A 24-unit stroked icon path, scaled to the paint size.
class _PathPainter extends CustomPainter {
  _PathPainter(this.color, this.stroke, this.path);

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
  bool shouldRepaint(_PathPainter old) =>
      old.color != color || old.stroke != stroke;
}

Widget _gevir(double w, double h, Color color) => Image.asset(
  _kGevir,
  width: w,
  height: h,
  fit: BoxFit.contain,
  color: color,
  colorBlendMode: BlendMode.srcIn,
);

/// The blurred `nl-grad` stroke (`#5CE0B8 → #9C7BE8`) behind the Ægil cards,
/// breathing with `glod 4s`.
class _NordlysGlow extends StatelessWidget {
  const _NordlysGlow({
    required this.width,
    required this.height,
    required this.path,
    required this.opacity,
  });

  final double width;
  final double height;
  final List<double> path;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return IgnorePointer(
      child: BergenLoop(
        durationMs: 4000,
        builder: (context, p, child) {
          final g = p == null
              ? .7
              : kf(p, const [0, .5, 1], const [.7, 1, .7], Curves.easeInOut);
          return Opacity(opacity: opacity * .7 * g, child: child);
        },
        child: CustomPaint(
          size: Size(width * s, height * s),
          painter: _GlowPainter(path, s),
        ),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.p, this.s);

  /// `M p0 p1 C p2..p7 C p8..p13`.
  final List<double> p;
  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(p[0] * s, p[1] * s)
      ..cubicTo(p[2] * s, p[3] * s, p[4] * s, p[5] * s, p[6] * s, p[7] * s)
      ..cubicTo(p[8] * s, p[9] * s, p[10] * s, p[11] * s, p[12] * s, p[13] * s);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22 * s
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 * s)
        ..shader = const LinearGradient(
          colors: [Color(0xFF5CE0B8), Color(0xFF9C7BE8)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => false;
}

/// `bobleInn` — scale(.6) translateY(8px), faded in.
class _BobleInn extends StatelessWidget {
  const _BobleInn({required this.durationMs, required this.child});

  final double durationMs;
  final Widget child;

  @override
  Widget build(BuildContext context) => BergenOnce(
    durationMs: durationMs,
    child: child,
    builder: (context, p, child) {
      final e = kBobleInn.transform(p);
      return Opacity(
        opacity: p.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 8 * context.bs * (1 - e)),
          child: Transform.scale(scale: .6 + .4 * e, child: child),
        ),
      );
    },
  );
}

// ── hero: Flesland ──────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({required this.dy});

  /// How far the real status bar pushes the design's layout down.
  final double dy;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return ClipRect(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // `kameradrift 26s` — the arrivals hall drifts under the camera.
          Positioned.fill(
            child: BergenLoop(
              durationMs: 26000,
              builder: (context, p, child) {
                final x = p == null
                    ? -4.0
                    : kf(
                        p,
                        const [0, .5, 1],
                        const [-4, 4, -4],
                        Curves.easeInOut,
                      );
                return Transform.translate(
                  offset: Offset(x * s, 0),
                  child: child,
                );
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    top: -6 * s,
                    left: -10 * s,
                    width: 410 * s,
                    height: 300 * s + dy,
                    // `#fl-flesland` through the scene pass (`scgl` profile
                    // `berg`: stone relief, grade and the drips), live; the
                    // baked frame underneath and in the `still` tier.
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SceneGl(
                        kind: SceneKind.berg,
                        weather: BrPal.naa(),
                        still: Image.asset(
                          'assets/images/dashboard/sok_fl_flesland.jpg',
                          width: 410,
                          height: 300,
                          fit: BoxFit.fill,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 42 * s,
            top: 120 * s + dy,
            width: 308 * s,
            height: 83 * s,
            // `#fl-skiltet` through the scene pass (`skilt` profile: the
            // glow and the moving sheen), live; the baked sign with its sheen
            // underneath and in the `still` tier.
            child: FittedBox(
              fit: BoxFit.fill,
              child: SceneGl(
                kind: SceneKind.skilt,
                weather: BrPal.naa(),
                still: SizedBox(
                  width: 308,
                  height: 83,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/images/dashboard/sok_fl_skiltet.png',
                        fit: BoxFit.fill,
                      ),
                      const RepaintBoundary(child: _SkiltGlans()),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 70 * s,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x001E4F5C), Color(0xD91E4F5C)],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 250 * s + dy,
            height: 38 * s,
            child: const _Railing(),
          ),
          Positioned(
            left: 24 * s,
            bottom: 4 * s,
            width: 120 * s,
            height: 96 * s,
            child: const _AegilLanded(),
          ),
          // `inset 0 -60px 60px -40px rgba(30,79,92,.9), inset 0 24px 40px
          // -20px rgba(4,18,26,.5)` — each a Gaussian edge (σ = blur/2)
          // 20px / 4px in from its side.
          Positioned.fill(
            child: IgnorePointer(
              child: Column(
                children: [
                  Container(
                    height: 48 * s,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          rgba(4, 18, 26, .29),
                          rgba(4, 18, 26, .21),
                          rgba(4, 18, 26, .1),
                          rgba(4, 18, 26, .03),
                          rgba(4, 18, 26, 0),
                        ],
                        stops: const [0, .17, .42, .67, 1],
                      ),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    height: 100 * s,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          rgba(30, 79, 92, .67),
                          rgba(30, 79, 92, .45),
                          rgba(30, 79, 92, .23),
                          rgba(30, 79, 92, .14),
                          rgba(30, 79, 92, .06),
                          rgba(30, 79, 92, .02),
                          rgba(30, 79, 92, 0),
                        ],
                        stops: const [0, .2, .35, .5, .65, .8, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The sign's sheen (scene shader, `uSheen`): a warm band sweeping across
/// the gold letters every 1 / .085 s, tilted .35 across the height.
class _SkiltGlans extends StatelessWidget {
  const _SkiltGlans();

  static const List<double> _d = [-.25, -.2, -.15, -.1, -.05, 0, .05, .1, .15, .2, .25];

  @override
  Widget build(BuildContext context) => BergenLoop(
    durationMs: 1000 / .085,
    child: Image.asset(
      'assets/images/dashboard/sok_fl_skiltet_glans.png',
      fit: BoxFit.fill,
    ),
    builder: (context, p, child) {
      if (p == null) return const SizedBox.shrink();
      final sw = p * 2.6 - .8;
      if (sw < -.45 || sw > 1.55) return const SizedBox.shrink();
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) {
          // xx = x/W − sw + (y/H − .5)·.35; a point Δ along ∇xx.
          final gx = 1 / r.width, gy = .35 / r.height;
          final g2 = gx * gx + gy * gy;
          final p0 = Offset(sw * r.width, r.height / 2);
          Offset at(double d) => p0 + Offset(gx, gy) * (d / g2);
          return ui.Gradient.linear(at(_d.first), at(_d.last), [
            for (final d in _d)
              Color.fromRGBO(255, 255, 255, .55 * math.exp(-d * d * 120)),
          ], [for (final d in _d) (d - _d.first) / (_d.last - _d.first)]);
        },
        child: child,
      );
    },
  );
}

class _Railing extends StatelessWidget {
  const _Railing();

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    Widget bar(double top) => Positioned(
      left: 0,
      right: 0,
      top: top * s,
      height: 5 * s,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFC9CFCC), Color(0xFF8F9694)],
          ),
          boxShadow: [
            BoxShadow(
              color: rgba(0, 0, 0, .3),
              offset: Offset(0, 2 * s),
              blurRadius: onbBlur(3 * s),
            ),
          ],
        ),
      ),
    );
    Widget post(double left) => Positioned(
      left: left * s,
      top: 6 * s,
      width: 6 * s,
      height: 30 * s,
      child: const ColoredBox(color: Color(0xFF9BA19E)),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [bar(8), bar(22), post(52), post(180), post(306)],
    );
  }
}

/// Ægil with his suitcase; `aegilNikk 3.6s 1s`.
class _AegilLanded extends StatelessWidget {
  const _AegilLanded();

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 14 * s,
          bottom: 2 * s,
          width: 86 * s,
          height: 12 * s,
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 5 * s, sigmaY: 5 * s),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: rgba(0, 0, 0, .45),
                borderRadius: BorderRadius.all(
                  Radius.elliptical(43 * s, 6 * s),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          bottom: 6 * s,
          width: 66 * s,
          child: BergenLoop(
            durationMs: 3600,
            delayMs: 1000,
            builder: (context, p, child) {
              if (p == null) return child!;
              final y = kf(
                p,
                const [0, .5, 1],
                const [0, -3, 0],
                Curves.easeInOut,
              );
              final r = kf(
                p,
                const [0, .5, 1],
                const [0, -2, 0],
                Curves.easeInOut,
              );
              return Transform.translate(
                offset: Offset(0, y * s),
                child: Transform.rotate(
                  angle: r * math.pi / 180,
                  alignment: Alignment.bottomCenter,
                  child: child,
                ),
              );
            },
            child: Image.asset(BergenAssets.aegilFront, width: 66 * s),
          ),
        ),
        Positioned(
          left: 62 * s,
          bottom: 6 * s,
          width: 34 * s,
          height: 46 * s,
          child: Image.asset(
            'assets/images/dashboard/sok_fl_koffert.png',
            fit: BoxFit.contain,
          ),
        ),
      ],
    );
  }
}

/// "Hva leter du etter?" — `bobleFraAegil .55s .7s`.
class _Bubble extends StatelessWidget {
  const _Bubble();

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return BergenOnce(
      durationMs: 550,
      delayMs: 700,
      builder: (context, p, child) {
        final x = kf(p, const [0, .6, 1], const [-14, 2, 0], kBobleInn);
        final sc = kf(p, const [0, .6, 1], const [.7, 1.03, 1], kBobleInn);
        final o = kf(p, const [0, .6, 1], const [0, 1, 1], kBobleInn);
        return Opacity(
          opacity: o.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(x * s, 0),
            child: Transform.scale(
              scale: sc,
              alignment: Alignment.bottomLeft,
              child: child,
            ),
          ),
        );
      },
      child: BergenCssShadow(
        radius: 20 * s,
        shadows: [
          BoxShadow(
            color: rgba(4, 18, 26, .8),
            offset: Offset(0, 14 * s),
            blurRadius: 24 * s,
            spreadRadius: -14 * s,
          ),
        ],
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 26 * s,
              bottom: -7 * s,
              child: Transform.rotate(
                angle: -math.pi / 4,
                child: Container(
                  width: 14 * s,
                  height: 14 * s,
                  decoration: BoxDecoration(
                    color: rgba(12, 34, 44, .66),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(3 * s),
                    ),
                    border: Border(
                      left: BorderSide(color: rgba(255, 255, 255, .28)),
                      bottom: BorderSide(color: rgba(255, 255, 255, .28)),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: 14 * s,
                vertical: 10 * s,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20 * s),
                  topRight: Radius.circular(20 * s),
                  bottomRight: Radius.circular(20 * s),
                  bottomLeft: Radius.circular(6 * s),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [rgba(12, 34, 44, .72), rgba(12, 34, 44, .58)],
                ),
                border: Border.all(color: rgba(255, 255, 255, .28)),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: -14 * s,
                    right: -14 * s,
                    top: -10 * s,
                    bottom: -10 * s,
                    child: Stack(
                      children: [bergenInsetTop(radius: 20 * s, alpha: .3)],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        SokCopy.a1_sok_title,
                        key: const Key('a1_sok_title'),
                        style: bDisplay(
                          context,
                          19,
                          weight: FontWeight.w800,
                          letterSpacingEm: -.02,
                          height: 1.05,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 4 * s),
                      Text(
                        SokCopy.a1_sok_subtitle,
                        style: bText(
                          context,
                          11,
                          weight: FontWeight.w600,
                          color: rgba(255, 255, 255, .75),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── `sokOnske` ──────────────────────────────────────────────────────────────

class _WishCard extends StatelessWidget {
  const _WishCard({super.key, required this.query, required this.onTap});

  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final lys = context.lys;
    // `.mk4u` (sokOnske): `--lys-mint-dis`, no shadow in Lys.
    return Padding(
      padding: EdgeInsets.only(top: 14 * s),
      child: _BobleInn(
        durationMs: 400,
        child: OnbPressable(
          onTap: onTap,
          pressDy: 0,
          pressScale: .985,
          child: Container(
            key: const Key('a1_sok_onske'),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22 * s),
              color: lys ? LysPalett.mintDis : null,
              gradient: lys
                  ? null
                  : cssLinear(
                      160,
                      const [Color(0xFF2A6272), Color(0xFF1E4F5C), Color(0xFF173E48)],
                      const [0, .6, 1],
                    ),
              boxShadow: lys
                  ? null
                  : [
                      BoxShadow(
                        color: rgba(30, 79, 92, .75),
                        offset: Offset(0, 20 * s),
                        blurRadius: onbBlur(34 * s),
                        spreadRadius: -16 * s,
                      ),
                    ],
            ),
            child: Stack(
              children: [
                Positioned(
                  left: -16 * s,
                  top: -30 * s,
                  child: const _NordlysGlow(
                    width: 390,
                    height: 80,
                    opacity: .55,
                    path: [
                      0,
                      70,
                      80,
                      30,
                      160,
                      60,
                      240,
                      26,
                      300,
                      4,
                      350,
                      20,
                      390,
                      0,
                    ],
                  ),
                ),
                bergenInsetTop(radius: 22 * s, height: 1, alpha: lys ? 0 : .25),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 14 * s,
                    vertical: 12 * s,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 50 * s,
                        height: 50 * s,
                        clipBehavior: Clip.antiAlias,
                        // `.mk4v`: `--lys-dis` with a `--lys-kant-farge` border in Lys.
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16 * s),
                          color: lys ? LysPalett.dis : rgba(255, 255, 255, .14),
                          border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, .25)),
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              left: -6 * s,
                              top: 4 * s,
                              width: 62 * s,
                              child: Image.asset(BergenAssets.aegilPopup),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 12 * s),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              SokCopy.a1_sok_onske_title,
                              // `.mk13` / `.mkh` / `.mk4w`: `--lys-mint-tekst` / `--lys-tittel` / `--lys-dempet` in Lys.
                              style: bText(
                                context,
                                10.5,
                                weight: FontWeight.w800,
                                color: lys ? LysPalett.mintTekst : BergenColors.mint,
                              ),
                            ),
                            Text(
                              SokCopy.a1_sok_onske_ask(query),
                              style: bText(
                                context,
                                13.5,
                                weight: FontWeight.w800,
                                height: 1.3,
                                color: lys ? LysPalett.tittel : BergenColors.cream,
                              ),
                            ),
                            SizedBox(height: 2 * s),
                            Text(
                              SokCopy.a1_sok_onske_line,
                              style: bText(
                                context,
                                10.5,
                                weight: FontWeight.w600,
                                color: lys ? LysPalett.dempet : const Color(0xFFB9CBD5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 12 * s),
                      // `.mku`: `#1E4F5C` in Lys.
                      _Chevron(
                        size: 16 * s,
                        color: lys ? LysPalett.fjord : BergenColors.cream,
                        stroke: 2.2,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── `Søk · treff` ───────────────────────────────────────────────────────────

class _Results extends StatelessWidget {
  const _Results({
    required this.treff,
    required this.onStore,
    required this.onProduct,
  });

  final SokTreff treff;
  final ValueChanged<SokButikk> onStore;
  final ValueChanged<SokProdukt> onProduct;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final products = treff.produkter;
    return Padding(
      key: const Key('a1_sok_treff'),
      padding: EdgeInsets.only(top: 14 * s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (treff.butikker.isNotEmpty) ...[
            _SectionHead(
              label: SokCopy.a1_sok_butikker_label,
              count: SokCopy.a1_sok_butikker(treff.butikker.length),
            ),
            for (final (bi, b) in treff.butikker.indexed) ...[
              SizedBox(height: 8 * s),
              // Insights v1.0 (spec §3.4): a hit on the screen is an impression on the list «search».
              InsightsImpression(
                list: 'search',
                itemType: 'store',
                itemId: '${b.id}',
                position: bi,
                child: _StoreRow(
                  key: ValueKey('b-${b.id}'),
                  butikk: b,
                  onTap: () => onStore(b),
                ),
              ),
            ],
          ],
          if (treff.butikker.isNotEmpty && products.isNotEmpty)
            SizedBox(height: 16 * s),
          if (products.isNotEmpty) ...[
            _SectionHead(
              label: SokCopy.a1_sok_produkter_label,
              count: SokCopy.a1_sok_produkter(products.length),
            ),
            for (var i = 0; i < products.length; i += 2) ...[
              SizedBox(height: i == 0 ? 8 * s : 10 * s),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: InsightsImpression(
                        list: 'search',
                        itemType: 'product',
                        itemId: '${products[i].id}',
                        position: i,
                        child: _ProductCard(
                          key: ValueKey('p-${products[i].id}'),
                          produkt: products[i],
                          onAdd: () => onProduct(products[i]),
                        ),
                      ),
                    ),
                    SizedBox(width: 10 * s),
                    Expanded(
                      child: i + 1 < products.length
                          ? InsightsImpression(
                              list: 'search',
                              itemType: 'product',
                              itemId: '${products[i + 1].id}',
                              position: i + 1,
                              child: _ProductCard(
                                key: ValueKey('p-${products[i + 1].id}'),
                                produkt: products[i + 1],
                                onAdd: () => onProduct(products[i + 1]),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.label, required this.count});

  final String label;
  final String count;

  // «Søk · treff» `.mkb` / `.mk2m`: `--lys-tittel` / `--lys-dempet` in Lys.
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: 6 * context.bs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            label,
            style: bDisplay(
              context,
              15,
              weight: FontWeight.w800,
              color: context.aeM(Colors.white, LysPalett.tittel),
            ),
          ),
        ),
        Text(
          count,
          style: bText(
            context,
            11,
            weight: FontWeight.w700,
            color: context.aeM(rgba(255, 255, 255, .6), LysPalett.dempet),
          ),
        ),
      ],
    ),
  );
}

/// `#FBF7EE` tile with the white ring and the cream 3D edge.
class _CreamTile extends StatelessWidget {
  const _CreamTile({
    required this.width,
    required this.height,
    required this.radius,
    required this.child,
    this.edge = true,
  });

  final double width;
  final double height;
  final double radius;
  final Widget child;
  final bool edge;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: const Color(0xFFFBF7EE),
        boxShadow: [
          if (edge) ...[
            BoxShadow(
              color: rgba(0, 8, 12, .6),
              offset: Offset(0, 8 * s),
              blurRadius: onbBlur(12 * s),
              spreadRadius: -8 * s,
            ),
            BoxShadow(color: rgba(180, 170, 150, .9), offset: Offset(0, 3 * s)),
          ],
          BoxShadow(
            color: rgba(255, 255, 255, edge ? .55 : .5),
            spreadRadius: 1.5,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            bergenInsetTop(radius: radius, height: 1, alpha: .7),
          ],
        ),
      ),
    );
  }
}

class _StoreRow extends StatelessWidget {
  const _StoreRow({super.key, required this.butikk, required this.onTap});

  final SokButikk butikk;
  final VoidCallback onTap;

  /// Dispatch v3 Step 8 (guide §8): «Bare henting nå» in place of the time (and any fee) while the zone is closed.
  @override
  Widget build(BuildContext context) => DeliveryLineBuilder(storeId: butikk.id, builder: _bygg);

  Widget _bygg(BuildContext context, bool bare) {
    final s = context.bs;
    final b = butikk;
    final line = [
      ...DeliveryLine.deler(
        bareHenting: bare,
        foran: [if (b.category != null) b.category!],
        eta: b.etaMinutes != null ? SokCopy.a1_sok_eta(b.etaMinutes!) : null,
      ),
      if (b.paused) SokCopy.a1_sok_pauset(b.reopensAt) else if (!b.open) SokCopy.a1_sok_closed,
    ].join(' · ');
    final fee = bare ? null : b.feeText; // never «39 kr · Bare henting nå»
    final lys = context.lys;
    return _BobleInn(
      durationMs: 350,
      child: OnbPressable(
        onTap: onTap,
        pressDy: 0,
        pressScale: .985,
        child: _Glass(
          radius: 20 * s,
          padding: EdgeInsets.fromLTRB(10 * s, 10 * s, 12 * s, 10 * s),
          child: Row(
            children: [
              _CreamTile(
                width: 52 * s,
                height: 52 * s,
                radius: 16 * s,
                child: b.bannerUrl != null
                    // Perf Step 7 (C7): the 52 px tile is decoded at its own size, not at the screen's width.
                    ? BergenBilde.nett(cacheWidth: BergenBilde.bredde(context, 52 * s),
                        b.bannerUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const _StoreFallback(),
                      )
                    : const _StoreFallback(),
              ),
              SizedBox(width: 12 * s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // `.mkb` / `.mk6`: `--lys-tittel` / `--lys-sekundar` in Lys.
                      style: bDisplay(
                        context,
                        14,
                        weight: FontWeight.w800,
                        height: 1.2,
                        color: lys ? LysPalett.tittel : Colors.white,
                      ),
                    ),
                    if (line.isNotEmpty) ...[
                      SizedBox(height: 3 * s),
                      Text(
                        line,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: bText(
                          context,
                          11.5,
                          weight: FontWeight.w600,
                          color: lys ? LysPalett.sekundar : rgba(255, 255, 255, .7),
                        ),
                      ),
                    ],
                    if (b.rating != null || fee != null) ...[
                      SizedBox(height: 5 * s),
                      Row(
                        children: [
                          if (b.rating != null) ...[
                            // `.mk3k` / `.mkb`: the star `#4A300A`, the figure `--lys-tittel` in Lys.
                            Icon(
                              Icons.star_rounded,
                              size: 11 * s,
                              color: lys ? LysPalett.gullTekst : BergenColors.gold,
                            ),
                            SizedBox(width: 2 * s),
                            Text(
                              b.rating!,
                              style: bText(
                                context,
                                10.5,
                                weight: FontWeight.w800,
                                color: lys ? LysPalett.tittel : Colors.white,
                              ),
                            ),
                          ],
                          if (b.rating != null && fee != null)
                            Container(
                              width: 3 * s,
                              height: 3 * s,
                              margin: EdgeInsets.symmetric(horizontal: 6 * s),
                              // `.mk1s`: `--lys-dis` in Lys.
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: lys ? LysPalett.dis : rgba(255, 255, 255, .4),
                              ),
                            ),
                          if (fee != null)
                            Flexible(
                              child: Text(
                                fee,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                // `.mk13`: `--lys-mint-tekst` in Lys.
                                style: bText(
                                  context,
                                  10.5,
                                  weight: FontWeight.w700,
                                  color: lys ? LysPalett.mintTekst : BergenColors.mint,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: 12 * s),
              Container(
                width: 34 * s,
                height: 34 * s,
                alignment: Alignment.center,
                // `.mk4y` / `.mku`: `--lys-dis`, a `--lys-kant-farge` border, the chevron `#1E4F5C` in Lys.
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: lys ? LysPalett.dis : rgba(255, 255, 255, .1),
                  border: Border.all(color: lys ? LysPalett.kantFarge : rgba(255, 255, 255, .2)),
                ),
                child: _Chevron(size: 14 * s, color: lys ? LysPalett.fjord : Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `b.hero` — the teal tile with the category icon when there is no logo.
class _StoreFallback extends StatelessWidget {
  const _StoreFallback();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: cssLinear(160, const [Color(0xFF2F6B7B), Color(0xFF1B4854)]),
    ),
    child: Icon(
      Icons.storefront_rounded,
      size: 24 * context.bs,
      color: Colors.white70,
    ),
  );
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({super.key, required this.produkt, required this.onAdd});

  final SokProdukt produkt;
  final VoidCallback onAdd;

  /// V1-SOK-03: Norwegian money («39,90 kr», «1 299 kr»), not «39.90 kr».
  static String kr(double v) => KasseCopy.kr(v);

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final p = produkt;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: cssLinear(
          165,
          const [Color(0xFFF6D9B4), Color(0xFFE9A96E), Color(0xFFD2854A)],
          const [0, .52, 1],
        ),
      ),
      child: Icon(Icons.restaurant_rounded, size: 34 * s, color: Colors.white),
    );
    final lys = context.lys;
    return _BobleInn(
      durationMs: 350,
      child: OnbPressable(
        onTap: onAdd,
        pressDy: 0,
        pressScale: .975,
        child: _Glass(
          radius: 22 * s,
          padding: EdgeInsets.fromLTRB(8 * s, 8 * s, 8 * s, 10 * s),
          top: .13,
          bottom: .06,
          border: .2,
          inset: .28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 4 / 3,
                child: LayoutBuilder(
                  builder: (context, c) => _CreamTile(
                    width: c.maxWidth,
                    height: c.maxHeight,
                    radius: 16 * s,
                    edge: false,
                    child: p.imageUrl != null
                        ? BergenBilde.nett(cacheWidth: BergenBilde.bredde(context, c.maxWidth, h: c.maxHeight),
                            p.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => fallback,
                          )
                        : fallback,
                  ),
                ),
              ),
              SizedBox(height: 8 * s),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 3 * s),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // `.mkb` / `.mk6`: `--lys-tittel` / `--lys-sekundar` in Lys.
                      style: bDisplay(
                        context,
                        13,
                        weight: FontWeight.w800,
                        height: 1.2,
                        color: lys ? LysPalett.tittel : Colors.white,
                      ),
                    ),
                    SizedBox(height: 2 * s),
                    Text(
                      p.storeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: bText(
                        context,
                        11,
                        weight: FontWeight.w600,
                        color: lys ? LysPalett.sekundar : rgba(255, 255, 255, .7),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SizedBox(height: 8 * s),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 3 * s),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        kr(p.price),
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: bDisplay(
                          context,
                          14,
                          weight: FontWeight.w800,
                          color: lys ? LysPalett.tittel : Colors.white,
                        ),
                      ),
                    ),
                    SizedBox(width: 6 * s),
                    _OrangePill(
                      height: 32 * s,
                      padding: EdgeInsets.symmetric(horizontal: 12 * s),
                      drop: 2,
                      soft: const [6, 10, -5],
                      child: Text(
                        SokCopy.a1_sok_add,
                        style: bText(
                          context,
                          11.5,
                          weight: FontWeight.w800,
                          color: Colors.white,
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
    );
  }
}

// ── `sokVanlig`: compare on price and delivery ──────────────────────────────

class _CompareCard extends StatelessWidget {
  const _CompareCard({required this.query, required this.onTap});

  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final lys = context.lys;
    return Padding(
      padding: EdgeInsets.only(top: 14 * s),
      child: OnbPressable(
        onTap: onTap,
        pressDy: 0,
        pressScale: .985,
        child: Container(
          key: const Key('a1_sok_vanlig_footer'),
          padding: EdgeInsets.fromLTRB(14 * s, 12 * s, 12 * s, 12 * s),
          decoration: _aegilDeco(context, 20 * s, lift: 14),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -14 * s,
                right: -12 * s,
                top: -12 * s,
                bottom: -12 * s,
                child: Stack(
                  children: [
                    bergenInsetTop(radius: 20 * s, height: 1, alpha: lys ? 0 : .25),
                  ],
                ),
              ),
              Row(
                children: [
                  // `.mk51`: `--lys-mint-dis` / `--lys-mint-tekst` in Lys.
                  Container(
                    width: 40 * s,
                    height: 40 * s,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14 * s),
                      color: lys ? LysPalett.mintDis : rgba(92, 224, 184, .14),
                      border: Border.all(color: rgba(92, 224, 184, .35)),
                    ),
                    child: _gevir(20 * s, 12 * s, lys ? LysPalett.mintTekst : BergenColors.mint),
                  ),
                  SizedBox(width: 12 * s),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          SokCopy.a1_sok_ask_aegil,
                          // `.mk13` / `.mkb`: `--lys-mint-tekst` / `--lys-tittel` in Lys.
                          style: bText(
                            context,
                            11,
                            weight: FontWeight.w800,
                            letterSpacingEm: .06,
                            color: lys ? LysPalett.mintTekst : BergenColors.mint,
                          ),
                        ),
                        SizedBox(height: 2 * s),
                        Text(
                          SokCopy.a1_sok_compare(query),
                          style: bText(
                            context,
                            13,
                            weight: FontWeight.w700,
                            height: 1.3,
                            color: lys ? LysPalett.tittel : Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 12 * s),
                  _OrangePill(
                    height: 34 * s,
                    width: 34 * s,
                    drop: 2,
                    soft: const [],
                    child: _Chevron(
                      size: 14 * s,
                      color: Colors.white,
                      stroke: 2.6,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── `sokIngen` ──────────────────────────────────────────────────────────────

class _NoHits extends StatelessWidget {
  const _NoHits({required this.query, required this.onAsk, this.feilet = false});

  final String query;
  final VoidCallback onAsk;

  /// V3-P9-02: the search failed: «Fikk ikke søkt» and «Prøv igjen» (retries
  /// the search) instead of «Ingen treff» and Ægil.
  final bool feilet;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Padding(
      padding: EdgeInsets.only(top: 14 * s),
      child: _Glass(
        key: Key(feilet ? 'v3_sok_feil' : 'a1_sok_ingen'),
        radius: 22 * s,
        padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 16 * s),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              BergenLoop(
                durationMs: 3600,
                builder: (context, p, child) {
                  final y = p == null
                      ? 0.0
                      : kf(
                          p,
                          const [0, .5, 1],
                          const [0, -2.5, 0],
                          Curves.easeInOut,
                        );
                  return Transform.translate(
                    offset: Offset(0, y * s),
                    child: child,
                  );
                },
                child: Image.asset(
                  _kNoresto,
                  width: 72 * s,
                  height: 72 * s,
                  fit: BoxFit.contain,
                ),
              ),
              SizedBox(height: 10 * s),
              Text(
                feilet ? SokCopy.a1_sok_feil_title : SokCopy.a1_sok_ingen_title(query),
                textAlign: TextAlign.center,
                // `.mkb` / `.mk6` (sokIngen): `--lys-tittel` / `--lys-sekundar` in Lys.
                style: bDisplay(
                  context,
                  15,
                  weight: FontWeight.w800,
                  height: 1.25,
                  color: context.aeM(Colors.white, LysPalett.tittel),
                ),
              ),
              SizedBox(height: 10 * s),
              Text(
                feilet ? SokCopy.a1_sok_feil_line : SokCopy.a1_sok_ingen_line,
                textAlign: TextAlign.center,
                style: bText(
                  context,
                  12,
                  weight: FontWeight.w600,
                  height: 1.4,
                  color: context.aeM(rgba(255, 255, 255, .7), LysPalett.sekundar),
                ),
              ),
              SizedBox(height: 14 * s),
              OnbPressable(
                key: feilet ? const Key('v3_sok_feil_cta') : null,
                onTap: onAsk,
                pressDy: 0,
                pressScale: .96,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _OrangePill(
                    height: 42 * s,
                    padding: EdgeInsets.symmetric(horizontal: 18 * s),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!feilet) ...[
                          _gevir(18 * s, 11 * s, Colors.white),
                          SizedBox(width: 8 * s),
                        ],
                        Text(
                          feilet ? SokCopy.a1_sok_feil_cta : SokCopy.a1_sok_ingen_cta,
                          style: bText(
                            context,
                            13,
                            weight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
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
}
