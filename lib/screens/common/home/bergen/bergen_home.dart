import 'package:aerend_insights/aerend_insights.dart' show Insights, InsightsTap;
import '../../../bergen/lopet/lopet_data.dart';
import '../../../../services/lopet_utboks.dart';
import 'dart:async';
import '../../../../data/ops/bud_for_kjokken.dart';
import '../../../../data/ops/tracking_models.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../networking/api_response.dart';
import '../../../../utils/guest_auth_helper.dart';
import '../../../../utils/utils.dart';
import '../../../deliveryService/home/ds_home.dart';
import '../../../deliveryService/home/ds_home_store_list_pojo.dart';
import '../../../deliveryService/storeDetail/store_detail.dart';
import '../../../../networking/ops/ops_customer_api.dart';
import '../../../../networking/ops/ops_butikk_api.dart';
import '../../../bergen/sporing/hjelp_sheet.dart';
import '../../../bergen/utforsk/utforsk_screen.dart';
import '../../../bergen/kasse/kjop_sekvens.dart' show KjopBekreftetScreen;
import '../../../bergen/kasse/kasse_copy.dart' show KasseCopy;
import '../../../bergen/kit/bergen_perf.dart';
import '../../../bergen/kit/delivery_line.dart';
import '../../../bergen/kit/drape_route.dart' show DrapePek;
import '../../../bergen/aegil/aegil_entry.dart';
import '../../../bergen/hjem/hjem_harness.dart';
import '../../../bergen/sok/sok_screen.dart';
import '../../../bergen/hjem/hjem_header.dart';
import '../../../bergen/hjem/hjem_varsler.dart';
import '../../../bergen/hjem/hjem_lager.dart';
import '../../../bergen/hjem/hjem_hero.dart';
import '../../auth/launch/lf_css.dart' show LfFrame, lfFlow;
import '../../../bergen/hjem/hjem_hjul.dart';
import '../../../bergen/hjem/hjem_kort.dart';
import '../../../bergen/ai/ai_sheets.dart';
import '../../../bergen/ai/ai_store.dart';
import '../../../../services/customer/client_flags.dart';
import '../../../bergen/hurtig/hurtig_brain.dart';
import '../../../bergen/hurtig/hurtig_data.dart';
import '../../../bergen/hurtig/hurtig_screen.dart';
import '../../../bergen/hjem/hjem_kaien.dart';
import '../../../bergen/hjem/hjem_tilbud.dart';
import '../../../bergen/hjem/hjem_vann.dart';
import '../../../bergen/hjem/hjem_vindu.dart';
import '../../../bergen/kit/live_aerend.dart';
import '../../../bergen/hjem/hjem_snart.dart';
import '../../../bergen/meg/bestill_igjen.dart';
import '../../../../networking/ops/ops_kasse_api.dart';
import '../../../bergen/aegil/brett_entry.dart';
import '../../../bergen/kit/bergen_routes.dart';
import '../../../bergen/meg/a3_services.dart';
import '../../../bergen/meg/aegil_logg.dart';
import '../../../bergen/meg/borte_entry.dart';
import '../../../../data/aegil/aegil_app_models.dart' show AwayItem;
import '../../../bergen/meg/konto_screen.dart' show kPrefA3Rolig;
import '../../../bergen/poeng/napp_entry.dart';
import '../../auth/onboarding_kit.dart';
import '../../homeMainV1/home_main_v1.dart';
import '../../manageAddress/manage_address_dl.dart';
import '../../swipeAerend/swipe_aerend_dl.dart';
import '../home_bloc.dart';
import '../home_dl.dart';
import '../home_post_order_feedback.dart';
import '../../../../networking/feed/feed_repo.dart';
import '../../../bergen/adresse/adr_ark.dart' show AdrArkProve, visAdresseArk;
import '../../../bergen/onboarding/onb_maal.dart';
import '../../../bergen/onboarding/onb_hjem_kort.dart';
import '../../../bergen/onboarding/onb_runde.dart';
import '../../../bergen/onboarding/onb_status.dart';
import '../../../bergen/onboarding/onb_tips.dart';
import 'bergen_adr_kilde.dart';
import 'bergen_cards.dart';
import 'bergen_category_rad.dart';
import 'bergen_copy.dart';
import 'bergen_floats.dart';
import 'bergen_hjem_ark.dart';
import 'bergen_kit.dart';
import 'bergen_nav.dart';
import '../../../bergen/kit/fane_bytte.dart';
import '../../../../data/ops/favourite_products.dart';
import 'bergen_painters.dart';
import 'bergen_rails.dart';
import 'bergen_store_repo.dart';
import '../../../bergen/kit/bergen_motion.dart';
import '../../../bergen/hjem/hjem_ny.dart';
import '../../../bergen/kit/bergen_fav_heart.dart';
import '../../../bergen/kit/laster_dra.dart';
import '../../../../ui/kit/ae_haptic.dart';
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';
import '../../../bergen/kit/fane_topp.dart';

// Hjem — the `erHjem` screen of "Ærend Kunde Bergen" (ROM style).
//
// Geometry (390×844 design frame, scaled by `context.bx`):
//   header row   top 10, height 56 (address pill h44 + bell 44)
//   hero         top 72 (`kromOffset`), height 250
//   sheet (ark)  top 296, rounded 30; scrolling it translates the sheet and
//                the hero up by min(212, offset) and fades the hero after 120
//   Under kaien  300 tall zone at the very bottom of the sheet, revealed when
//                the remaining scroll is < 210 (hidden again above 260)
//
// Data: categories from `HomeBloc.subjectHomeCat`, floats + popular products
// from `subjectHareSwipe`, stores per focused category via `BergenStoreRepo`
// (fallback `subjectHareExplore`), the boat from `subjectTrackOrder`, address
// from `deliveryAddress`. Anything the backend has no endpoint for yet keeps
// the design's sample content and is marked TODO(api).

const double _kHeaderTop = 10;
const double _kHeroTop = 72; // kromOffset
const double _kSheetTop = 296; // arkTop (ROM)
const double _kSheetSlide = 212; // max parallax translate
const double _kSheetRadius = 30;


/// `/bergen/kategori/{slug}` from a category name — the app's categories
/// carry no slug of their own, so the name is the key (Phase 4 resolves it by
/// `id` when the arguments carry one).
abstract final class BergenHomeSlug {
  static String of(String name) {
    final lower = name
        .trim()
        .toLowerCase()
        .replaceAll('æ', 'ae')
        .replaceAll('ø', 'o')
        .replaceAll('å', 'a');
    final slug = lower
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return slug.isEmpty ? 'kategori' : slug;
  }
}

class BergenHome extends StatefulWidget {
  const BergenHome({super.key, this.orderId = 0, this.isShowDialog = false});

  /// Set after a delivery: runs the post-order feedback dialogs.
  final int orderId;
  final bool isShowDialog;

  /// Set by the onboarding right before it opens Hjem through the ring
  /// (`onbWow`): the next Hjem plays `hjemInn` once, then clears it.
  static bool hjemInn = false;

  /// Perf plan Step 7 (C3): how many times the whole screen has been built (tests count it around a change).
  @visibleForTesting
  static int byggTeller = 0;

  /// V1-S8-02: Ægil's floats on the water, from the swipe feed (see
  /// `_BergenHomeState._floatsFor`).
  @visibleForTesting
  static List<BergenFloatItem> floatsFor(List<SwipeCardModel> swipe, {bool demo = false}) =>
      _BergenHomeState._floatsFor(swipe, demo: demo);

  @override
  State<BergenHome> createState() => _BergenHomeState();
}

class _BergenHomeState extends State<BergenHome> with WidgetsBindingObserver {
  /// `hjemInn` plays once, on the Hjem the onboarding's ring opens.
  final bool _inn = BergenHome.hjemInn;
  late final HomeBloc _bloc;
  final BergenStoreRepo _storeRepo = BergenStoreRepo();
  final ScrollController _scroll = ScrollController();
  late final VoidCallback _faneTopp;
  Timer? _trackTimer;
  StreamSubscription<ApiResponse<HomeTrackOrderPojo>>? _trackSub;

  /// Dispatch v1.1: orders called off for want of a courier (`BudFase.ikke`) — the live pill does not come back.
  static final Set<int> _avlysteOrdre = {};

  /// `arkScroll` — clamped scroll offset that drives the parallax. A
  /// notifier, not state: only the hero and the sheet reposition on it, so a
  /// scroll frame no longer rebuilds the whole screen.
  final ValueNotifier<double> _kN = ValueNotifier<double>(0);

  /// Bergen 29 Oct (`scrollLaster`): the pull's displacement — the sheet
  /// moves down with it and the hero grows by it (`D.hero.style.height`).
  final ValueNotifier<double> _pullN = ValueNotifier<double>(0);
  bool _puller = false;

  void _onPull(double y) {
    _pullN.value = y;
    final p = y > 0;
    if (p != _puller && mounted) setState(() => _puller = p);
  }

  /// The pull's reload: everything the tab refreshes when shown again.
  Future<void> _oppdaterAlt() async {
    _sistLastet = DateTime.now();
    _bloc.callHomeTrackOrderApi();
    _syncCartBadge();
    Future<void> safe(Future<void> f) => f.catchError((Object _) {});
    await Future.wait<void>([safe(_refreshSeams()), safe(_lastFolgerNye()), safe(_lastPose()), safe(_lastKatalog()), safe(_lastPersonlig()), safe(_lastIgjen())]);
  }

  /// `kaien` — Under kaien revealed.
  bool _kaien = false;

  /// Whether the hero and Under kaien animate. Each pauses (its tickers
  /// muted) only while it is completely hidden — the hero well past its
  /// fade-out, Under kaien while the sheet covers it — and wakes again
  /// while still hidden, so a loop picking up where its clock now is never
  /// shows as a jump.
  bool _heroLiv = true, _kaienLiv = true;

  /// The «Dra ned for å spørre Ægil» handle is hidden for now: its tap opened
  /// the window (`vindu`) and its pull opened Ægil, both not ready yet. Set
  /// to true to bring the handle (and both ways in) back.
  static const bool _visAegilHandtak = false;

  /// `dragY` / `drar` — pull handle state.
  double _dragY = 0;
  bool _dragging = false;

  /// `sone: 'vindu'` — the window over the water (a tap on the handle).
  bool _vindu = false;

  /// True while the sheet and hero glide between the two zones.
  bool _soneBytt = false;
  double _stripeDy = 0;
  double _dragStartDy = 0;
  bool _armed = false;
  DateTime _lock = DateTime.fromMillisecondsSinceEpoch(0);

  /// Focused category (`i`) and the per-category store cache.
  int _catIndex = 0;

  /// The wheel's focused slot (`i`, 0–4) and the coming-soon slots the user
  /// asked to hear about (`snartVarsle`).
  int _hjulI = 0;
  Set<int> _snartVarsle = {};
  final Map<int, List<BergenStoreCard>> _storesByCat = {};

  /// «Populært i kveld» per category id when the swipe feed is empty
  /// (`ops/products?kind=populaert`, the Ark's list), and those asked for.
  final Map<int, List<BergenProductCard>> _populaertByCat = {};
  final Set<int> _populaertSpurt = {};

  /// «Kommer snart» per wheel slot from `catalog/launch-categories` (backend
  /// plan Step 8); null until it answers (the wheel then keeps 1–4 coming).
  Map<int, HjemSnartInfo>? _snart;

  /// «N åpne nå» per category id from the category pulse (Step 8), and the
  /// categories already asked for.
  final Map<int, int> _aapneNa = {};
  final Set<int> _pulsSpurt = {};

  /// Under kaien's FRAKT card: the nearest open store with a free-delivery
  /// threshold (`ops/customer/free-delivery`, Step 8); null hides the card.
  Map<String, dynamic>? _frakt;

  /// `GET /api/catalog/home` (Step 12): the hero offers and the FRAKT card the
  /// admin put on Hjem («Tilbud og fremheving»). Null until loaded / offline.
  Map<String, dynamic>? _katalog;

  /// The customer's personal / mystery offer (`offers/mine`, Step 12).
  HjemPersonlig? _personlig;

  /// Vindu «Bestill igjen»: this customer's latest order per shop, newest
  /// first, at most two (`ops.customer.orders`, Step 8).
  List<Map<String, dynamic>> _igjen = const [];

  /// The Ark (design `st.ark`): both «Se alle» open it.
  bool _arkOpen = false;
  final Set<int> _storesLoading = {};
  int _storesRequestSeq = 0;

  /// The delivery position the store rails were fetched for, and a counter
  /// that moves when it changes: the rails are asked for with that position
  /// and kept per category, so a new address makes every kept list stale
  /// ([_nyAdresse]) and an answer still on its way for the old one is dropped.
  String? _storesPos;
  int _storesGen = 0;

  /// Floats the user sank / banned this session (`gjemt`).
  final Set<String> _hiddenFloats = {};

  /// Last completed payloads, kept when a refresh later errors out.
  HomeCatePojo? _lastHome;
  HareSwipeListPojo? _lastSwipe;
  HareExplorePojo? _lastExplore;

  /// The intro walk plays once per app session.
  static bool _introPlayed = false;
  late final bool _playIntro;

  /// "UNDER KAIEN" — a real find from agil-2's suggestions tray, else the
  /// design's sample (AGIL-1 v2 Phase 2; guarded 404 → sample).
  BergenUnderQuayOffer? _underKaien;

  late final BergenAdrKilde _adrKilde;
  StreamSubscription<AddressListItem?>? _adrSub;

  // Perf plan Step 7 (C3): the pieces that change most often after start — the bell's count and tilt, the
  // header's «· 25–35 min» and the Utforsk card's «N nye» — are notifiers. Only the widget that shows one
  // listens to it; a new value no longer rebuilds the whole screen. What is drawn, and when, is the same.

  /// The header's "· 25–35 min".
  final ValueNotifier<String?> _hodeEtaN = ValueNotifier<String?>(null);

  /// The bell tilts (`bjelleTilt .3s`) when the count rises while Hjem is up.
  final ValueNotifier<int> _bjelleTiltN = ValueNotifier<int>(0);
  int _sisteUleste = -1;

  /// What the header listens to: the bell's count, its tilt and the ETA.
  late final Listenable _hodeLytt = Listenable.merge([HjemVarsler.uleste, _bjelleTiltN, _hodeEtaN]);

  void _ulesteEndret() {
    if (!mounted) return;
    final n = HjemVarsler.uleste.value;
    if (_sisteUleste >= 0 && n > _sisteUleste) _bjelleTiltN.value++;
    _sisteUleste = n;
  }

  @override
  void initState() {
    super.initState();
    // V3-P11: a tap on the active tab takes this list to the top.
    _faneTopp = FaneTopp.lytt(BergenTab.home.index, _scroll, () => context);
    BergenHome.hjemInn = false;
    // Points plan Step 7: «Ægil er klar til å seile» on the hero while an order's Fjordløpet session is open.
    LopetPort.sjekk();
    // Fjordløpet v1.3 plan Step 7 (spec §12): runs left in the outbox from an offline session go when the app starts.
    unawaited(LopetUtboks.send());
    // A cold start signs in a moment after Hjem is built: look again then.
    Future.delayed(const Duration(seconds: 4), () => LopetPort.sjekk(tving: true));
    HjemNy.endret.addListener(_nyEndret);
    // Perf plan Step 2: the bell's saved count shows until the fresh one lands (once per app start, and never
    // over a fresh count). Before the listener: a saved count is not «new», so the bell does not tilt for it.
    HjemForhent.malVarsler();
    HjemVarsler.uleste.addListener(_ulesteEndret);
    DrapePek.lytt();
    _playIntro = !_introPlayed;
    _introPlayed = true;
    _bloc = HomeBloc(context, this, false);
    _adrKilde = BergenAdrKilde(_bloc);
    _adrSub = _bloc.deliveryAddress.listen((a) {
      _nyAdresse(a);
      _hentHodeEta(a);
    });
    _scroll.addListener(_onScroll);
    // Onboarding: the tour's scroll-into-view must count the sheet's slide
    // (`min(212, offset)`) on top of the list's own movement.
    OnbMaalRegistry.kobling[_scroll] = (t) => t.clamp(0.0, _kSheetSlide * context.bs);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
    WidgetsBinding.instance.addObserver(this);
    BergenFaneBytte.aktiv.addListener(_faneVist);
    BergenPerf.fane = BergenFaneBytte.aktiv;
    _sistLastet = DateTime.now();
    _malLagret();
    _lastSnart();
    _lastPose();
    _lastFrakt();
    _lastKatalog();
    _lastPersonlig();
    _lastIgjen();
    // Live-ærend: the shell's pill follows the order under way.
    _trackSub = _bloc.subjectTrackOrder.stream.listen((r) {
      if (r.status != Status.completed) return;
      // Dispatch v1.1 harness: a scripted live pill is not overwritten by the real feed.
      if (kDebugMode && HjemHarness.livePille != null) return;
      final t = r.data;
      final id = t?.orderId ?? 0;
      if (id == 0) {
        // The order left the active list. Delivered → the finished pill («Levert!», 4/4, the ✕), which stays until
        // the customer closes it (design `liveFerdig`); anything else ends the pill. The pill stood at 3/4 until it
        // vanished at the next poll (phone test 2026-12-22).
        final cur = hjemLiveOrdre.value;
        if (cur == null || cur.data.stadie >= 3) return;
        final forrige = cur.orderId;
        OpsCustomerApi().tracking(forrige).then((json) {
          if (!mounted || hjemLiveOrdre.value?.orderId != forrige) return;
          final tr = OpsTracking.fromJson(json);
          if (tr.isDelivered) {
            liveFraSporing(forrige, tr);
          } else {
            hjemLiveOrdre.value = null;
          }
        }).catchError((_) {
          if (mounted && hjemLiveOrdre.value?.orderId == forrige) hjemLiveOrdre.value = null;
        });
        return;
      }
      // Closed with the finished pill's ✕: not again.
      if (liveLukket.contains(id)) return;
      // Dispatch v1.1 (guide §7): an order called off for want of a courier has ended — no pill for it again.
      if (_avlysteOrdre.contains(id)) {
        if (hjemLiveOrdre.value?.orderId == id) hjemLiveOrdre.value = null;
        return;
      }
      final min = t!.remainingTime;
      // The stage, the time to the door and the mode come from
      // `ops.customer.tracking`; until it answers, the minutes left from
      // `home-track-order` carry the pill.
      // A pill for another order (an earlier one, or another user's) is
      // replaced at once.
      if (hjemLiveOrdre.value?.orderId != id) {
        hjemLiveOrdre.value = (orderId: id, data: HjemLiveData(stadie: min <= 0 ? 3 : (min <= 20 ? 2 : 1), restSek: min * 60));
      }
      OpsCustomerApi().tracking(id).then((json) {
        // Late answers for an order no longer shown (logout, a new order)
        // are dropped.
        if (!mounted || hjemLiveOrdre.value?.orderId != id) return;
        final tr = OpsTracking.fromJson(json);
        final end = tr.promisedEnd;
        final rest = end == null ? min * 60 : end.difference(DateTime.now()).inSeconds;
        // Dispatch v1.1 (guide §7, the phase from [BudForKjokken], DP-3): «Finner bud» «0/4» while finding; the
        // call-off ends the pill.
        final fase = BudForKjokken.fase(tr.state, json);
        if (fase == BudFase.ikke) {
          _avlysteOrdre.add(id);
          hjemLiveOrdre.value = null;
          return;
        }
        hjemLiveOrdre.value = (orderId: id, data: HjemLiveData(stadie: tr.stage, restSek: rest < 0 ? 0 : rest, henting: tr.isPickup, klar: !tr.isPickup && tr.state == 'ready', fase: fase, sporing: tr));
      }).catchError((_) {});
    });
    _trackTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      // Heat plan Step 2: no request while the app is in the background; the
      // resume ([didChangeAppLifecycleState]) fetches at once (`usynlig: false`
      // polls as before).
      if (BergenPerf.usynligPaa && !BergenPerf.appSynlig) return;
      _bloc.callHomeTrackOrderApi();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      runPostOrderFeedback(context, widget.orderId);
      if (isDemoApp && widget.isShowDialog) _bloc.openDemoDialog();
    });
    _loadUnderKaien();
    _lastFolgerNye();
    _refreshSeams();
    // Hurtigbestilling's entry line: the habit of the day, loaded once.
    HurtigKilde.load();
    // Onboarding Step 3: Ægil-runden starts by itself once (`vkKanskjeStart`), 900 ms after Hjem.
    final harness = !kReleaseMode ? HjemHarness.load() : Future<void>.value();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 900), () async {
        await harness;
        if (!mounted) return;
        if (kDebugMode && HjemHarness.onbNull) OnbStatus.instance.nullstill();
        if (kDebugMode && HjemHarness.onbLevert) OnbStatus.instance.merkLevert();
        OnbRunde.kanskjeStart(harness: !kReleaseMode && (HjemHarness.onbRunde != null || HjemHarness.onbTips != null));
      });
    });
    // Perf plan: the harness also drives profile builds (never release).
    if (!kReleaseMode) {
      harness.then((_) {
        if (mounted) setState(() {});
        Future.delayed(const Duration(milliseconds: 1500), () {
          if (!mounted) return;
          final y = HjemHarness.scroll;
          if (y != null && _scroll.hasClients) {
            _scroll.jumpTo(y.clamp(0.0, _scroll.position.maxScrollExtent));
          }
          if (HjemHarness.rull case final til?) _maalRull(til, HjemHarness.rullMs ?? 1800);
          if (HjemHarness.hjul case final h?) setState(() => _hjulI = h);
          if (HjemHarness.reise) _reise();
          if (HjemHarness.vindu) _settVindu(true);
          if (HjemHarness.onbRunde case final n?) {
            if (HjemHarness.onbNull) OnbStatus.instance.nullstill();
            OnbRunde.instance.start(fra: n, rolig: HjemHarness.onbRolig, auto: HjemHarness.onbAuto);
          }
          // Onboarding Step 4: a forced coach mark (`cmTving`).
          if (HjemHarness.onbTips case final id?) {
            if (HjemHarness.onbNull) OnbStatus.instance.nullstill();
            OnbTips.instance.tving(id);
          }
          final fane = HjemHarness.fane;
          if (fane != null) {
            debugPrint('HJEM_FANE');
            context.findAncestorStateOfType<HomeMainV1State>()?.switchToTab(
              fane,
            );
          }
          if (HjemHarness.borte) {
            // ignore: invalid_use_of_visible_for_testing_member
            setMensDuVarBorteForTest(const [
              AwayItem(
                id: 1,
                text: 'Ægil la 4 ting i kurven mandag (312 kr)',
                action: 'basket.add',
                undoable: true,
              ),
              AwayItem(
                id: 2,
                text: 'Fant reker 30 kr billigere hos Torgboden',
                action: 'price.watch',
              ),
              AwayItem(
                id: 3,
                text: 'Sandviken Bakeri åpnet i nabolaget',
                action: 'store.new',
              ),
            ]);
            setState(() {});
          }
          if (HjemHarness.adresse case final a?) {
            AdrArkProve.sok = HjemHarness.adrSok;
            AdrArkProve.dor = HjemHarness.adrDor;
            AdrArkProve.dorAuto = HjemHarness.adrDorAuto;
            AdrArkProve.dorSamtykke = HjemHarness.adrDorSamtykke;
            AdrArkProve.velg = HjemHarness.adrVelg;
            _openAddressSheet(ny: a == 'ny');
          }
          if (HjemHarness.sok case final q?) {
            if (HjemHarness.sokNylig case final l?) {
              SokScreen.harnessNylig(l);
            }
            _shell?.openSearchTab(keyword: q);
            if (HjemHarness.sokFokus) {
              Future.delayed(const Duration(milliseconds: 400), () {
                BergenBottomNav.focusSearch.value++;
              });
            }
          }
          if (HjemHarness.betalt case final id?) {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => KjopBekreftetScreen(orderId: id)));
          }
          // Dispatch v1.1 (customer guide §5): «Finner bud», held and «Vi fant ikke bud» are Sporing's states — Sporing
          // on a scripted snapshot (no network), and `finnerBud`'s outcome after `after_s`.
          void dspSporing(int id, String fase, {String? store, String? then, int etter = 4, bool kanHente = true, String? bud}) {
            final butikk = store ?? 'Bryggeloftet';
            HjemHarness.sporingSnapshot = HjemHarness.dspSpor(fase, store: butikk, badge: HjemHarness.sporingBadge, kanHente: kanHente, bud: bud);
            if (then != null) {
              HjemHarness.sporingNeste = HjemHarness.dspSpor(then == 'avlyst' ? 'ikke' : (then == 'held' ? 'holdes' : 'booked'), store: butikk, badge: HjemHarness.sporingBadge);
              HjemHarness.sporingNesteEtter = Duration(seconds: etter);
            }
            BergenRoutes.push<dynamic>(context, '/bergen/sporing/$id');
          }
          if (HjemHarness.finnerBud case final fb?) {
            dspSporing((fb['order'] as num?)?.toInt() ?? 0, 'finner', store: fb['store']?.toString(), then: fb['then']?.toString(), etter: (fb['after_s'] as num?)?.toInt() ?? 4);
          }
          if (HjemHarness.holdt case final id?) dspSporing(id, 'holdes');
          // Dispatch v3 Step 9 (guide §9): a scheduled order starts in «Bekreftet».
          if (HjemHarness.planlagt case final id?) dspSporing(id, 'planlagt');
          if (HjemHarness.avlyst case final id?) dspSporing(id, 'ikke');
          // Dispatch v3 Step 7 (customer guide §5, §10): no courier yet at step 12, and after «Jeg henter selv».
          if (HjemHarness.ingenBud case final ib?) {
            final id = (ib['order'] as num?)?.toInt() ?? 0;
            final bud = ib['bud']?.toString();
            final butikk = ib['store']?.toString();
            if (bud != null) {
              // A courier took the trip after the new time: the card first (the window is remembered), then the courier.
              dspSporing(id, ib['klar'] == true ? 'ingenBudKlar' : 'ingenBud', store: butikk, kanHente: ib['kanHente'] != false);
              HjemHarness.sporingNeste = HjemHarness.dspSpor(ib['klar'] == true ? 'ingenBudKlar' : 'ingenBud', store: butikk ?? 'Bryggeloftet', badge: HjemHarness.sporingBadge, bud: bud);
              HjemHarness.sporingNesteEtter = Duration(seconds: (ib['after_s'] as num?)?.toInt() ?? 4);
            } else {
              dspSporing(id, ib['klar'] == true ? 'ingenBudKlar' : 'ingenBud', store: butikk, kanHente: ib['kanHente'] != false);
            }
          }
          if (HjemHarness.hentSelv case final hs?) dspSporing((hs['order'] as num?)?.toInt() ?? 0, hs['klar'] == true ? 'hentSelvKlar' : 'hentSelv', store: hs['store']?.toString());
          // Dispatch v1.1 (guide §7): the live pill in a courier phase, without an order.
          if (HjemHarness.livePille case final lp?) {
            final f = '${lp['fase'] ?? ''}';
            hjemLiveOrdre.value = (
              orderId: (lp['order'] as num?)?.toInt() ?? 880,
              data: HjemLiveData(
                stadie: (lp['stadie'] as num?)?.toInt() ?? 0,
                restSek: ((lp['min'] as num?)?.toInt() ?? 25) * 60,
                fase: f == 'finner' ? BudFase.finner : (f == 'holdes' ? BudFase.holdes : null),
              ),
            );
          }
          if (HjemHarness.hurtig) {
            BergenRoutes.push<dynamic>(context, '/bergen/hurtig');
          }
          if (HjemHarness.aegil != null) {
            BergenRoutes.push<dynamic>(context, kAegilRoute);
          }
          if (HjemHarness.brett) {
            unawaited(refreshAegilFindCount().then((_) {
              if (mounted) _openBrett();
            }));
          }
          // Perf plan (debug/profile): a blank page with one small spinner —
          // the GPU-busy floor of a trivial 60 fps frame on this phone.
          if (HjemHarness.perfKalib) {
            Navigator.of(context).push(PageRouteBuilder<void>(
              settings: const RouteSettings(name: '/perf/kalib'),
              pageBuilder: (_, __, ___) => const ColoredBox(
                color: Color(0xFF0E2A33),
                child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
              ),
            ));
          }
          if (HjemHarness.rute case final r?) {
            final arg = HjemHarness.ruteArg;
            if (HjemHarness.ruteVent case final ms?) {
              HjemHarness.ruteVent = null;
              Future.delayed(Duration(milliseconds: ms), () {
                if (mounted) BergenRoutes.push<dynamic>(context, r, arguments: arg);
              });
              Future.delayed(Duration(milliseconds: ms + 3500), () {
                if (HjemHarness.favPop case final id?) BergenFavHeart.demoBurst.value = id;
              });
              return;
            }
            if (r == '/bergen/kundeservice' && arg is Map && arg['vis'] != null) {
              // The Hjelp sheet sits over Hjem, as Meg opens it.
              HjelpScreen.apne(context, initial: arg['vis'] == 'chat' ? HjelpState.chat : HjelpState.hub);
            } else if (HjemHarness.favProdukter case final ids?) {
              final nav = Navigator.of(context);
              unawaited(Future.wait([for (final id in ids) FavouriteProducts.instance.set(id, true)]).then((_) => nav.push<dynamic>(BergenRoutes.generate(RouteSettings(name: r, arguments: arg))!)));
            } else {
              BergenRoutes.push<dynamic>(context, r, arguments: arg);
            }
            if (HjemHarness.ruteTilbake case final ms?) {
              final nav = Navigator.of(context);
              Future.delayed(Duration(milliseconds: ms), () => nav.maybePop());
            }
            if (HjemHarness.favPop case final id?) {
              Future.delayed(const Duration(milliseconds: 2500), () => BergenFavHeart.demoBurst.value = id);
            }
          }
          if (HjemHarness.draLaster case final d?) BergenDraLaster.demo.value = d;
          if (HjemHarness.sporing case final id?) {
            BergenRoutes.push<dynamic>(context, '/bergen/sporing/$id', arguments: {if (HjemHarness.sporingFersk) 'fersk': '1'});
          }
          if (HjemHarness.levert case final id?) {
            BergenRoutes.push<dynamic>(context, '/bergen/levert/$id', arguments: {if (HjemHarness.levertArk case final a?) 'ark': a});
          }
          if (HjemHarness.butikk case final id?) {
            BergenRoutes.push(
              context,
              '/bergen/butikk/$id',
              arguments: {
                if (HjemHarness.butikkProdukt case final p?) 'product_id': '$p',
                if (HjemHarness.butikkKat case final k?) 'category': k,
              },
            );
          }
          if (HjemHarness.kat case final k?) {
            if (_sisteSlots[k] case final c?) {
              _openCategory(c, fane: HjemHarness.katFane);
            }
          }
          if (HjemHarness.logg) AegilLogg.vis(context);
          if (HjemHarness.varsler case final f?) {
            HjemVarsler.apne(context, filter: f);
          }
          final k = HjemHarness.snart;
          if (k != null) {
            setState(() => _hjulI = k);
            _openSnart(k);
          }
        });
      });
    }
  }

  /// agil-3's seams need their data pulled (an ask of agil-1, merge day):
  /// the Ægil find count behind the relevanskort and "Mens du var borte",
  /// on cold start and on resume. Konto's calm-motion preference is read
  /// here too so it holds from the first frame.
  Future<void> _refreshSeams() async {
    A3Services.reducedMotion.value = prefGetBool(kPrefA3Rolig);
    if (isGuestUser()) return;
    // Perf plan Step 2: on a cold start these three were asked for when the splash began ([HjemForhent]); each
    // is handed over once, and every later call (resume, the tab shown again, the pull) asks as before.
    await Future.wait<Object?>([
      HjemForhent.ta<int>(HjemForhent.kFunn, refreshAegilFindCount),
      HjemForhent.ta<List<AwayItem>>(HjemForhent.kBorte, refreshMensDuVarBorte),
      HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kSeksjon(HjemSeksjon.varsler), HjemKilder.varsler),
    ]);
    if (mounted) setState(() {});
  }

  // ── Saved Hjem state (perf plan Step 2, review C4) ──────────────────────
  //
  // The sections below paint from their saved copy on a cold start and are
  // replaced by the server's answer as it lands (stale-while-revalidate).
  // SAFETY RULE: a saved copy is display only. Every tap that starts from one
  // of these sections goes through [_medFersk] (or [HjemFersk.vent]), which
  // waits for the server's answer and then acts on THAT — never on the copy.

  final HjemFersk _fersk = HjemFersk();

  /// The saved copies, before the first frame. Only this user's, only this
  /// build's shape, only recent ones ([HjemLager.les]).
  void _malLagret() {
    if (isGuestUser()) return;
    for (final s in const [HjemSeksjon.katalog, HjemSeksjon.tilbud, HjemSeksjon.poser, HjemSeksjon.igjen, HjemSeksjon.snart]) {
      final json = HjemLager.les(s);
      if (json == null) continue;
      _settSeksjon(s, json);
      _fersk.merkLagret(s);
    }
    // A saved coupon that has run out since is not shown at all.
    if (_personlig case final p? when !p.gyldigTil.isAfter(DateTime.now())) _personlig = null;
  }

  /// One section's answer — the server's, or the saved copy of one — into the
  /// state Hjem draws from. (Call inside `setState` once Hjem is built.)
  void _settSeksjon(HjemSeksjon s, Map<String, dynamic> json) {
    switch (s) {
      case HjemSeksjon.katalog:
        _katalog = json;
      case HjemSeksjon.tilbud:
        _personlig = OpsCustomerApi.myOffersOf(json).map(HjemPersonlig.fraJson).whereType<HjemPersonlig>().firstOrNull;
      case HjemSeksjon.poser:
        _poser = OpsCustomerApi.poserOf(json);
      case HjemSeksjon.igjen:
        _igjen = HjemKilder.igjenAv(json);
      case HjemSeksjon.snart:
        final rows = OpsCustomerApi.launchCategoriesOf(json);
        if (rows.isEmpty) {
          // No rows is «no answer» for the wheel: the design's four stay coming.
          _snart = null;
          _snartVarsle = {};
          break;
        }
        final m = <int, HjemSnartInfo>{};
        for (final r in rows) {
          final e = HjemSnartInfo.fraJson(r);
          if (e != null) m[e.$1] = e.$2;
        }
        _snart = m;
        _snartVarsle = {for (final e in m.entries) if (e.value.varsles) e.key};
      case HjemSeksjon.varsler:
        break; // The bell's count lives in [HjemVarsler.uleste].
    }
  }

  /// Asks the server for [s] (or takes the answer the splash asked for), saves
  /// it for the next start and shows it. No answer — offline, or the feature
  /// is off: what is shown stays, and a saved copy stays «saved».
  Future<void> _hentSeksjon(HjemSeksjon s) => _fersk.spor(s, () async {
        final eier = HjemLager.bruker;
        final json = await HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kSeksjon(s), () => HjemKilder.hent(s));
        if (json == null) return;
        // An answer that outlived its user's session (a logout on the way) is neither saved nor shown.
        if (HjemLager.bruker != eier) return;
        HjemLager.lagre(s, HjemKilder.tilLager(s, json));
        if (!mounted) return;
        setState(() {
          _settSeksjon(s, json);
          _fersk.merkFersk(s);
        });
      }());

  /// The safety rule for a tap that starts from section [s]: [handling] runs
  /// at once when the section is fresh (as it always did); when it still shows
  /// its saved copy, only after the server has answered — and [handling] must
  /// then read the state as it is NOW. No answer: a word, and nothing happens.
  Future<void> _medFersk(HjemSeksjon s, VoidCallback handling) async {
    if (!_fersk.erLagret(s)) return handling();
    final ok = await _fersk.vent(s, () => _hentSeksjon(s));
    if (!mounted) return;
    if (ok) {
      handling();
    } else {
      openSimpleSnackbar(languages.internetConnLostTitle);
    }
  }

  /// A hero offer's (or the FRAKT campaign's) tap, resolved against the
  /// catalogue as it is now: its shop, or Utforsk for an offer without one.
  /// An offer the server no longer lists opens nothing.
  void _aapneKatalogTilbud({Object? id, int? plass, bool frakt = false}) {
    Object? row;
    if (frakt) {
      row = _katalog?['free_delivery'];
    } else if (_katalog?['featured'] case final List rows) {
      final alle = rows.whereType<Map<String, dynamic>>().take(4).toList();
      row = id != null ? alle.where((o) => o['id'] == id).firstOrNull : (plass != null && plass < alle.length ? alle[plass] : null);
    }
    if (row is! Map) return;
    // Insights v1.0 Step 7: a Hjem coupon opened (`offer.opened`; the free-delivery row is `free_delivery`).
    Insights.i.track('offer.opened', <String, Object?>{'offer_id': frakt ? 'free_delivery' : '${row['id'] ?? ''}'});
    final store = row['store'] is Map ? row['store'] as Map : null;
    final storeId = (store?['id'] as num?)?.toInt();
    if (storeId != null) {
      BergenRoutes.push(context, '/bergen/butikk/$storeId', arguments: const {'from': 'home'});
    } else {
      _toExplore();
    }
  }

  /// The Utforsk card's line (`utforskLinje`): posts from the stores the
  /// customer follows since they last read the Følger tab, counted by the
  /// feed service (`GET /v1/feed/unread?tab=folger`). None, or no answer:
  /// the line is left out.
  final ValueNotifier<int> _folgerNyeN = ValueNotifier<int>(0);

  Future<void> _lastFolgerNye() async {
    if (isGuestUser()) return;
    try {
      final r = await FeedRepo().fetchUnread(tab: 'folger');
      if (mounted) _folgerNyeN.value = r.unread;
    } catch (_) {}
  }

  Future<void> _loadUnderKaien() async {
    if (isGuestUser()) return;
    final finds = await HjemForhent.ta<List<Map<String, dynamic>>>(HjemForhent.kUnderKaien, () => OpsCustomerApi().underKaien());
    if (!mounted || finds.isEmpty) return;
    final f = finds.first;
    final ore = (f['price_ore'] as num?)?.toInt();
    setState(() {
      _underKaien = BergenUnderQuayOffer(
        id: '${f['id'] ?? ''}',
        title: '${f['title'] ?? f['product_name'] ?? f['name'] ?? ''}',
        price: ore != null ? _oreKr(ore) : '${f['price_text'] ?? ''}',
        store: '${f['store_name'] ?? f['store'] ?? ''}',
        sub: '${f['reason'] ?? ''}',
      );
    });
  }

  /// When the kept Hjem tab was last refreshed.
  DateTime _sistLastet = DateTime.now();

  /// Hjem is kept while another tab is up and shows what it had at once;
  /// after a minute away it refreshes in place (no reset, no spinners over
  /// data already shown).
  void _faneVist() {
    if (BergenFaneBytte.aktiv.value != BergenTab.home.index) return;
    if (DateTime.now().difference(_sistLastet) < const Duration(minutes: 1)) return;
    _sistLastet = DateTime.now();
    _bloc.callHomeTrackOrderApi();
    _syncCartBadge();
    _refreshSeams();
    _lastFolgerNye();
    _lastPose();
    _lastKatalog();
    _lastPersonlig();
    _lastIgjen();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _bloc.callHomeTrackOrderApi();
      _syncCartBadge();
      _refreshSeams();
      _lastFolgerNye();
    }
  }

  @override
  void dispose() {
    OnbMaalRegistry.kobling.remove(_scroll);
    _kN.dispose();
    _pullN.dispose();
    _hodeEtaN.dispose();
    _bjelleTiltN.dispose();
    _folgerNyeN.dispose();
    HjemNy.endret.removeListener(_nyEndret);
    HjemVarsler.uleste.removeListener(_ulesteEndret);
    BergenFaneBytte.aktiv.removeListener(_faneVist);
    WidgetsBinding.instance.removeObserver(this);
    _trackTimer?.cancel();
    _trackSub?.cancel();
    _adrSub?.cancel();
    _scroll.removeListener(_onScroll);
    _faneTopp();
    _scroll.dispose();
    _bloc.dispose();
    super.dispose();
  }

  // ── Shell helpers ───────────────────────────────────────────────────────

  HomeMainV1State? get _shell =>
      context.findAncestorStateOfType<HomeMainV1State>();

  void _syncCartBadge() {
    final shell = _shell;
    if (shell != null) {
      shell.badgeCountNotifier.value = prefGetInt(prefCartCount);
    }
  }

  void _toExplore() {
    final shell = _shell;
    if (shell != null) {
      shell.switchToTab(BergenTab.explore.index);
    }
  }

  void _openAegil() {
    AeHaptikk.fast();
    // AGIL-CONTRACT §2.2: the greeting pushes `kAegilRoute`.
    BergenRoutes.push<void>(context, kAegilRoute);
  }

  /// Tonight's bags (`GET /api/ops/products?kind=pose`) for the
  /// Forundringspose card: the first bag and the count.
  List<Map<String, dynamic>> _poser = const [];

  Future<void> _lastPose() => _hentSeksjon(HjemSeksjon.poser);

  /// The pose cards' tap: Utforsk's pose segment — once tonight's bags are the
  /// server's (a saved card is display only), and only while there still are any.
  void _trykkPose() => _medFersk(HjemSeksjon.poser, () {
        if (_poser.isNotEmpty) _openPose();
      });

  /// `scenePose` / `poseFn`: Utforsk on the Forundringspose segment.
  void _openPose() {
    final shell = _shell;
    if (shell == null) {
      BergenRoutes.push(context, '/bergen/utforsk?tab=pose');
      return;
    }
    UtforskScreen.apneSegment = UtforskScreen.tabPose;
    shell.switchToTab(BergenTab.explore.index);
  }

  /// Under kaien's POSE card from tonight's first real bag (Step 8); none
  /// when there are no bags.
  HjemKaienFunn? _kaienPose() {
    if (_poser.isEmpty) return null;
    final bag = _poser.first;
    final ore = (bag['price_ore'] as num?)?.toInt() ?? 0;
    // «Verdi minst» rounds down: still true with øre.
    final verdi = ((bag['value_ore'] as num?)?.toInt() ?? 0) ~/ 100;
    return HjemKaienFunn(
      tittel: BergenCopy.poseTittel,
      under: verdi > 0 ? 'Verdi minst $verdi kr' : '${bag['store_name'] ?? ''}',
      pris: _oreKr(ore),
      merke: BergenCopy.poseIgjen(_poser.length),
      onTap: _trykkPose,
    );
  }

  /// Under kaien's FRAKT card: the admin's «Gratis levering» campaign when
  /// there is one (Step 12, `catalog/home` `free_delivery`), else the nearest
  /// open store's own free-delivery threshold (Step 8).
  HjemKaienFunn? _kaienFrakt() {
    final kampanje = _katalog?['free_delivery'];
    if (kampanje is Map<String, dynamic>) {
      final store = kampanje['store'] is Map ? kampanje['store'] as Map : null;
      final now = (kampanje['now_ore'] as num?)?.toInt();
      return HjemKaienFunn(
        tittel: '${kampanje['title'] ?? 'Gratis levering'}',
        under: [kampanje['sub'], store?['name']].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
        pris: now == null || now == 0 ? '0 kr' : _oreKr(now),
        merke: kampanje['badge'] as String?,
        onTap: () => _medFersk(HjemSeksjon.katalog, () => _aapneKatalogTilbud(frakt: true)),
      );
    }
    final f = _frakt;
    final id = (f?['id'] as num?)?.toInt();
    final ore = (f?['threshold_ore'] as num?)?.toInt() ?? 0;
    if (f == null || id == null || ore <= 0) return null;
    return HjemKaienFunn(
      tittel: 'Gratis levering',
      under: 'Over ${_oreKr(ore)} · ${f['name'] ?? ''}',
      pris: '0 kr',
      // The store's own threshold, open now — not a tonight-only campaign.
      merke: 'Åpen nå',
      onTap: () => BergenRoutes.push(context, '/bergen/butikk/$id', arguments: const {'from': 'home'}),
    );
  }

  /// The Forundringspose card (new Bergen L3198) from the first real bag;
  /// the count is the bags themselves (no stock is tracked, Step 3).
  Widget _hjemPoseKort() {
    final bag = _poser.isEmpty ? null : _poser.first;
    final ore = bag == null ? 0 : (bag['price_ore'] as num?)?.toInt() ?? 0;
    final verdi = bag == null ? 0 : ((bag['value_ore'] as num?)?.toInt() ?? 0) ~/ 100;
    return InsightsTap(
      element: 'home.bag_card',
      withPosition: true,
      child: HjemPoseKort(
        tittel: BergenCopy.poseKortTittel,
        igjen: BergenCopy.poseIgjen(_poser.length),
        verdi: verdi > 0 ? BergenCopy.poseVerdi(verdi) : '',
        kr: KasseCopy.tall(ore / 100),
        onTap: _trykkPose,
      ),
    );
  }

  /// Points plan Step 7 (game spec §8): Fjordløpet while a session is open, else Fjordfiske.
  void _openFjordfiske() => LopetPort.apne(context);

  /// Under kaien's line → all of Ægil's finds (the Brett, D-K20).
  Future<void> _openBrett() async {
    AeHaptikk.tikk();
    await showAegilBrett(context);
    if (mounted) setState(() {});
  }

  void _onUnderKaienOffer() {
    final o = _underKaien;
    if (o == null) {
      _comingSoon();
      return;
    }
    showNappKort(
      context,
      NappOffer(
        id: o.id,
        title: o.title,
        storeName: o.store,
        priceOre:
            (int.tryParse(o.price.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0) *
            100,
        reason: o.sub,
        kind: 'tilbud',
      ),
    );
  }

  static String slugOf(String name) => BergenHomeSlug.of(name);

  /// The hero's baked weather (`VAER`), from the time-of-day look.
  static HjemVaer _hjemVaer(BergenWeatherLook look) {
    final forced = HjemHarness.vaer;
    if (forced != null) return forced;
    if (identical(look, BergenWeatherLook.sol)) return HjemVaer.sol;
    if (identical(look, BergenWeatherLook.solnedgang)) {
      return HjemVaer.solnedgang;
    }
    if (identical(look, BergenWeatherLook.natt)) return HjemVaer.natt;
    return HjemVaer.regn;
  }

  void _comingSoon() => openSimpleSnackbar(BergenCopy.comingSoon);

  /// Harness `rull`: an animated scroll down and back with the frame times of
  /// the span in the log, so a scroll's smoothness can be compared run to run.
  Future<void> _maalRull(double til, int ms) async {
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    if (!mounted || !_scroll.hasClients) return;
    // A warm-up pass first (images decode, the first layers build), then the
    // measured pass.
    await _scroll.animateTo(til.clamp(0.0, _scroll.position.maxScrollExtent), duration: Duration(milliseconds: ms), curve: Curves.easeInOut);
    await _scroll.animateTo(0, duration: Duration(milliseconds: ms), curve: Curves.easeInOut);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted || !_scroll.hasClients) return;
    final build = <int>[], raster = <int>[], total = <int>[];
    void samle(List<FrameTiming> ts) {
      for (final t in ts) {
        build.add(t.buildDuration.inMicroseconds);
        raster.add(t.rasterDuration.inMicroseconds);
        total.add(t.totalSpan.inMicroseconds);
      }
    }
    SchedulerBinding.instance.addTimingsCallback(samle);
    final maks = _scroll.position.maxScrollExtent;
    await _scroll.animateTo(til.clamp(0.0, maks), duration: Duration(milliseconds: ms), curve: Curves.easeInOut);
    await _scroll.animateTo(0, duration: Duration(milliseconds: ms), curve: Curves.easeInOut);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    SchedulerBinding.instance.removeTimingsCallback(samle);
    String st(List<int> l) {
      if (l.isEmpty) return '-';
      final c = [...l]..sort();
      int p(double q) => c[(c.length * q).floor().clamp(0, c.length - 1)] ~/ 100;
      return 'p50=${p(.5) / 10} p90=${p(.9) / 10} max=${c.last ~/ 100 / 10}';
    }
    final over = total.where((u) => u > 16700).length;
    debugPrint('HJEM_RULL cfg[perf=${HjemHarness.perf ?? 'full'} vann=${HjemHarness.vann} hero=${!HjemHarness.heroAv} blur=${!HjemHarness.skyggeAv}] n=${total.length} over16=$over build[${st(build)}] raster[${st(raster)}] total[${st(total)}] ms');
  }

  // ── Sheet scroll / parallax ─────────────────────────────────────────────

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    final s = context.bs;
    final k = pos.pixels.clamp(0.0, _kSheetSlide * s);
    final remaining = pos.maxScrollExtent - pos.pixels;
    bool kaien = _kaien;
    if (remaining < 210 * s && !kaien) kaien = true;
    if (remaining > 260 * s && kaien) kaien = false;
    // The hero is gone at 212 (heroOpacity 0): asleep past 330, awake again
    // below 280 — its loops carry on from the same pose, so a fling back to
    // the top only needs the one frame before 212 to wake in.
    var heroLiv = _heroLiv;
    if (pos.pixels > 330 * s) heroLiv = false;
    if (pos.pixels < 280 * s) heroLiv = true;
    // Under kaien (300 tall) shows in the sheet's last stretch: awake from
    // 900 before the end, asleep again past 1000.
    var kaienLiv = _kaienLiv;
    if (remaining < 900 * s) kaienLiv = true;
    if (remaining > 1000 * s) kaienLiv = false;
    _kN.value = k;
    if (kaien != _kaien || heroLiv != _heroLiv || kaienLiv != _kaienLiv) {
      setState(() {
        _kaien = kaien;
        _heroLiv = heroLiv;
        _kaienLiv = kaienLiv;
      });
    }
  }

  // ── Pull handle (`dragNed` / `dragFlytt` / `dragSlipp`) ─────────────────

  void _dragStart(DragStartDetails d) {
    _dragStartDy = d.globalPosition.dy;
    _armed = false;
    setState(() {
      _dragging = true;
      _dragY = 0;
      _kaien = false;
    });
  }

  void _dragUpdate(DragUpdateDetails d) {
    if (!_dragging) return;
    final s = context.bs;
    final raw = (d.globalPosition.dy - _dragStartDy) / s;
    final v = raw < 0
        ? (raw * .6).clamp(-160.0, 0.0)
        : (raw * .58).clamp(0.0, 158.0);
    final snapped = (v / 8).round() * 8.0;
    final armed = snapped > 110;
    if (armed != _armed) {
      _armed = armed;
      if (armed) AeHaptikk.tikk(gammel: HapticFeedback.lightImpact);
    }
    if (snapped != _dragY) setState(() => _dragY = snapped);
  }

  void _dragEnd([DragEndDetails? _]) {
    if (!_dragging) return;
    final d = _dragY;
    _lock = DateTime.now().add(const Duration(milliseconds: 700));
    setState(() {
      _dragging = false;
      _dragY = 0;
      _kaien = false;
    });
    if (d > 110) {
      _openAegil();
    } else if (d < -110) {
      // 2 Dec design `dragSlipp`: a pull up past 110 opens the Ark
      // («Alle butikker og varer»), not Utforsk.
      _openArk();
    }
  }

  void _handleTap() {
    if (_dragging || DateTime.now().isBefore(_lock)) return;
    _settVindu(!_vindu);
  }

  /// `toggleVindu`.
  void _settVindu(bool v) {
    _lock = DateTime.now().add(const Duration(milliseconds: 700));
    if (v && _scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _vindu = v;
      _soneBytt = true;
      _kaien = false;
      _dragY = 0;
      _kN.value = 0;
    });
    Future.delayed(const Duration(milliseconds: 360), () {
      if (mounted) setState(() => _soneBytt = false);
    });
  }

  // ── Data mapping ────────────────────────────────────────────────────────

  /// Categories: backend services, or the design's five while loading.
  List<BergenCategory> _categories(HomeCatePojo? home) {
    final services = home?.services ?? const <ServicesItem>[];
    if (services.isEmpty) {
      return [
        for (var i = 0; i < BergenCategoryLook.all.length; i++)
          BergenCategory(
            id: 0,
            name: _placeholderCategoryName(i),
            liveText: '',
            iconAsset: BergenCategoryLook.all[i].icon,
            look: BergenCategoryLook.all[i],
          ),
      ];
    }
    return [
      for (var i = 0; i < services.length; i++)
        BergenCategory(
          id: services[i].serviceCategoryId,
          name: services[i].serviceCategoryName,
          liveText: _liveTekst(BergenCategory(id: services[i].serviceCategoryId, name: services[i].serviceCategoryName, liveText: '', look: BergenCategoryLook.all[i % BergenCategoryLook.all.length])),
          iconUrl: services[i].serviceCategoryIcon.isEmpty
              ? null
              : services[i].serviceCategoryIcon,
          iconAsset:
              BergenCategoryLook.forName(
                services[i].serviceCategoryName,
              )?.icon ??
              BergenCategoryLook.all[i % BergenCategoryLook.all.length].icon,
          look:
              BergenCategoryLook.forName(services[i].serviceCategoryName) ??
              BergenCategoryLook.all[i % BergenCategoryLook.all.length],
        ),
    ];
  }

  /// API categories by wheel slot (the first one per slot).
  Map<int, BergenCategory> _slots(List<BergenCategory> categories) {
    final m = <int, BergenCategory>{};
    for (final c in categories) {
      m.putIfAbsent(hjemHjulIkon(c.name), () => c);
    }
    return _sisteSlots = m;
  }

  /// The wheel's last slots (the debug harness opens a category from them).
  Map<int, BergenCategory> _sisteSlots = const {};

  void _velgHjul(
    int k,
    List<BergenCategory> categories,
    Map<int, BergenCategory> slots,
  ) {
    final c = slots[k];
    setState(() {
      _hjulI = k;
      if (c != null) _catIndex = categories.indexOf(c);
    });
  }

  /// The coming categories, their texts and counts, and which of them this
  /// customer asked to hear about — all from the server (Step 8; the device
  /// list in prefs is gone).
  Future<void> _lastSnart() => _hentSeksjon(HjemSeksjon.snart);

  /// Is wheel slot [k] still coming? Restaurant never is; without an answer
  /// from the server the design's four stay coming.
  bool _erSnart(int k) {
    if (k == 0 || HjemHarness.katLive) return false;
    final s = _snart;
    return s == null ? true : s.containsKey(k);
  }

  /// «Varsle meg» on the server; undone with a word when it does not land.
  Future<bool> _settSnart(int k, bool v) async {
    final id = _snart?[k]?.id;
    setState(() => v ? _snartVarsle.add(k) : _snartVarsle.remove(k));
    if (id == null) return true;
    final ok = await OpsCustomerApi().launchNotify(id, v);
    if (ok || !mounted) return ok;
    setState(() => v ? _snartVarsle.remove(k) : _snartVarsle.add(k));
    // V1-S8-03: a failed «Varsle meg» says so; «Kommer snart til Vågen» read
    // as if the button itself was not built yet.
    openSimpleSnackbar(isGuestUser() ? 'Logg inn for å få beskjed når det åpner.' : BergenRoutes.ikkeLagret);
    return false;
  }

  void _openSnart(int k) {
    final info = _snart?[k];
    if (info == null) {
      openSimpleSnackbar(BergenCopy.comingSoon);
      return;
    }
    visKommerSnart(
      context,
      k: k,
      info: info,
      varsles: _snartVarsle.contains(k),
      onVarsle: (v) => _settSnart(k, v),
      onRestauranter: () => setState(() => _hjulI = 0),
    );
  }

  /// «N åpne nå» for [c] from the pulse; '' until it answers (asked once).
  String _liveTekst(BergenCategory? c) {
    if (c == null || c.id == 0) return '';
    final n = _aapneNa[c.id];
    if (n != null) return BergenCopy.openNow(n);
    if (_pulsSpurt.add(c.id)) {
      OpsCustomerApi().categoryPulse(BergenHomeSlug.of(c.name)).then((p) {
        final open = (p?['stores_open'] as num?)?.toInt();
        if (mounted && open != null) setState(() => _aapneNa[c.id] = open);
      });
    }
    return '';
  }

  /// The FRAKT card's store, nearest to the delivery address when it has a
  /// position.
  Future<void> _lastFrakt([AddressListItem? a]) async {
    final lat = double.tryParse(a?.lat ?? '');
    final lng = double.tryParse(a?.long ?? '');
    // Without a position this is the call the splash already made ([HjemForhent]).
    final store = lat == null || lng == null
        ? await HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kFrakt, () => OpsCustomerApi().freeDelivery())
        : await OpsCustomerApi().freeDelivery(lat: lat, lng: lng);
    if (mounted) setState(() => _frakt = store);
  }

  /// «Tilbud og fremheving» for Hjem (Step 12).
  Future<void> _lastKatalog() => _hentSeksjon(HjemSeksjon.katalog);

  /// The first personal offer still good (Step 12); none for a guest.
  Future<void> _lastPersonlig() async {
    if (isGuestUser()) return;
    await _hentSeksjon(HjemSeksjon.tilbud);
  }

  /// «Avslør» on the mystery coupon.
  Future<HjemPersonlig?> _avslorPersonlig(HjemPersonlig p) async {
    // Safety rule: a saved coupon is revealed only once the server has said it is still this customer's.
    if (_fersk.erLagret(HjemSeksjon.tilbud)) {
      final ok = await _fersk.vent(HjemSeksjon.tilbud, _lastPersonlig);
      if (!ok || _personlig?.id != p.id) return null;
    }
    final r = await OpsCustomerApi().revealOffer(p.id);
    final avslort = r == null ? null : HjemPersonlig.fraJson(r);
    if (mounted && avslort != null) setState(() => _personlig = avslort);
    return avslort;
  }

  /// The revealed coupon's «Til butikken» / «Handle nå».
  void _tilPersonlig() => _medFersk(HjemSeksjon.tilbud, () {
        final id = _personlig?.butikkId;
        // Insights v1.0 Step 7: the personal coupon opened.
        Insights.i.track('offer.opened', <String, Object?>{'offer_id': 'personal:${_personlig?.id ?? ''}'});
        if (id != null) {
          BergenRoutes.push(context, '/bergen/butikk/$id', arguments: const {'from': 'home'});
        } else {
          _toExplore();
        }
      });

  /// The two shops this customer last ordered from, with that order's lines.
  Future<void> _lastIgjen() async {
    if (isGuestUser()) return;
    await _hentSeksjon(HjemSeksjon.igjen);
  }

  Future<void> _bestillIgjen(int i) async {
    if (i >= _igjen.length) return;
    final valgt = ((_igjen[i]['store'] as Map)['id'] as num?)?.toInt();
    // Safety rule: «Bestill igjen» leads straight to an order, so a saved row is never ordered from — the
    // server's list of this customer's orders comes first, and the shop is looked up in THAT.
    if (_fersk.erLagret(HjemSeksjon.igjen)) {
      final ok = await _fersk.vent(HjemSeksjon.igjen, _lastIgjen);
      if (!mounted) return;
      if (!ok) {
        openSimpleSnackbar(languages.internetConnLostTitle);
        return;
      }
    }
    final r = _igjen.where((r) => ((r['store'] as Map)['id'] as num?)?.toInt() == valgt).firstOrNull;
    if (r == null) return;
    final store = r['store'] as Map;
    await bestillIgjen(
      context,
      kasse: OpsKasseApi(),
      storeId: (store['id'] as num).toInt(),
      butikk: '${store['name'] ?? ''}',
      linjer: [for (final l in (r['items'] as List).whereType<Map>()) Map<String, dynamic>.from(l)],
    );
  }

  String _placeholderCategoryName(int i) =>
      const ['Restaurant', 'Fisk', 'Mote', 'Interiør', 'Gaver'][i];

  /// `META` — the design's three floats (b2 last: the prototype keeps it
  /// off the water). Debug harness `demoFloats` only (V1-S8-02).
  /// TODO(api): Ægil recommendations.
  static List<BergenFloatItem> _placeholderFloats() => const [
    BergenFloatItem(
      id: 'b1',
      title: 'Reker på tilbud',
      store: 'Torgboden',
      priceText: '149 kr',
      reason: 'Du kjøpte reker to torsdager på rad.',
      kind: BergenFloatKind.offer,
      icon: BergenFloatIcon.shrimp,
      price: 149,
      wasPrice: 179,
      bergensk: true,
      glow: true,
      ring: true,
    ),
    BergenFloatItem(
      id: 'b3',
      title: 'Torsdag-rytmen',
      store: 'Fyllingsdalen Wok',
      priceText: '189 kr',
      reason: 'Pad thai med kylling — som de tre siste torsdagene.',
      kind: BergenFloatKind.rhythm,
      icon: BergenFloatIcon.crate,
      price: 189,
      photoAsset: BergenAssets.bkWhopper,
    ),
    BergenFloatItem(
      id: 'b2',
      title: 'Sei er ny',
      store: 'Nordnes Fisk',
      priceText: '129 kr',
      reason: 'Ny i dag hos en butikk du følger.',
      kind: BergenFloatKind.fresh,
      icon: BergenFloatIcon.fish,
      price: 129,
    ),
  ];

  List<BergenFloatItem> _floats(List<SwipeCardModel> swipe) => [
    for (final f in _floatsFor(swipe, demo: HjemHarness.demoFloats))
      if (!_hiddenFloats.contains(f.id)) f,
  ];

  /// V1-S8-02: the swipe feed's first three. With no feed (still loading,
  /// none near the address, an error) the water stays empty: the design's
  /// samples («Reker på tilbud · Torgboden», «Torsdag-rytmen» …) are made-up
  /// shops and prices whose «+» could only say «Kommer snart til Vågen»
  /// (master plan §7.3: no sample data a reviewer can reach). The rails do
  /// the same since Step 8; the harness key `demoFloats` still shows them.
  static List<BergenFloatItem> _floatsFor(List<SwipeCardModel> swipe, {bool demo = false}) {
    if (demo) return _placeholderFloats();
    return [
      for (var i = 0; i < swipe.length && i < 3; i++)
        BergenFloatItem(
          id: 'p${swipe[i].productId}',
          title: swipe[i].productName,
          store: swipe[i].storeName,
          priceText: _kr(swipe[i].amount),
          reason: swipe[i].description.isEmpty
              ? BergenCopy.reasonOffer
              : swipe[i].description,
          kind: swipe[i].discountPercent > 0
              ? BergenFloatKind.offer
              : (i == 2 ? BergenFloatKind.rhythm : BergenFloatKind.fresh),
          icon: BergenFloatIcon.values[i % BergenFloatIcon.values.length],
          storeId: swipe[i].storeId,
          productId: swipe[i].productId,
          price: swipe[i].amount,
          wasPrice: swipe[i].originalAmount > swipe[i].amount
              ? swipe[i].originalAmount
              : null,
          photoUrl: swipe[i].productImage.isEmpty
              ? null
              : swipe[i].productImage,
          glow: swipe[i].discountPercent > 0,
          ring: i == 0,
        ),
    ];
  }

  /// «Populært i kveld»: the swipe feed near the address; without it the
  /// focused category's most-ordered products (the Ark's list). Never the
  /// design's sample cards — a tap must always reach a real store.
  List<BergenProductCard> _products(List<SwipeCardModel> swipe, BergenCategory cat) {
    if (swipe.isEmpty) {
      _ensurePopulaert(cat);
      return _populaertByCat[cat.id] ?? const [];
    }
    return [
      for (final p in swipe.take(8))
        BergenProductCard(
          id: p.productId,
          name: p.productName,
          store: p.storeName,
          priceText: _kr(p.amount),
          price: p.amount,
          storeId: p.storeId,
          imageUrl: p.productImage.isEmpty ? null : p.productImage,
          wasPrice: p.originalAmount > p.amount ? _kr(p.originalAmount) : null,
          offer: p.discountPercent > 0 ? '-${p.discountPercent}%' : null,
        ),
    ];
  }

  /// The admin's hero offers (`catalog/home` `featured`, Step 12) as coupons:
  /// the offer's own eyebrow, title, badge and prices, its colour as the stub.
  List<HjemTilbud> _featuredTilbud() {
    final rows = _katalog?['featured'];
    if (rows is! List) return const [];
    const farger = {'oransje': HjemStub.oransje, 'rosa': HjemStub.oransje, 'gronn': HjemStub.mint, 'bla': HjemStub.teal, 'lilla': HjemStub.teal};
    String kr(int ore) => ore == 0 ? 'Gratis' : _oreKr(ore);
    return [
      for (final (plass, o) in rows.whereType<Map<String, dynamic>>().take(4).indexed)
        () {
          final store = o['store'] is Map ? o['store'] as Map : null;
          final was = (o['was_ore'] as num?)?.toInt();
          final now = (o['now_ore'] as num?)?.toInt();
          final badge = (o['badge'] as String?)?.trim();
          final pst = was != null && now != null && was > 0 ? ((was - now) / was * 100).round() : null;
          return HjemTilbud(
            eyebrow: (o['eyebrow'] as String?)?.trim().isNotEmpty == true ? o['eyebrow'] as String : 'Tilbud',
            navn: '${o['title'] ?? ''}',
            butikk: '${store?['name'] ?? 'Ærend'}',
            meta: '${o['sub'] ?? ''}',
            logoUrl: (store?['logo_url'] as String?)?.isNotEmpty == true ? store!['logo_url'] as String : null,
            fotoUrl: (o['banner_url'] as String?)?.isNotEmpty == true ? o['banner_url'] as String : null,
            ny: now != null ? kr(now) : '',
            gml: was != null ? kr(was) : '',
            gmlStrek: was != null,
            verdi: badge != null && badge.isNotEmpty ? badge : (pst != null ? '−$pst %' : '★'),
            under: was != null && now != null && was > now ? 'Spar ${kr(was - now)}' : (store == null ? 'Hele Ærend' : 'Hos ${store['name']}'),
            verdiStr: (badge?.length ?? 0) > 6 ? 20.0 : 28.0,
            stub: farger[o['grad']] ?? HjemStub.oransje,
            // Safety rule: a saved offer opens nothing until the server's catalogue is in; the tap then
            // follows the offer as the server has it now.
            onTap: () => _medFersk(HjemSeksjon.katalog, () => _aapneKatalogTilbud(id: o['id'], plass: plass)),
          );
        }(),
    ];
  }

  /// Ærend-tilbud: the discounted products in the swipe feed, as coupons;
  /// the prototype's coupons while there are none.
  List<HjemTilbud> _tilbud(List<SwipeCardModel> swipe) {
    const stubs = [
      HjemStub.oransje,
      HjemStub.gull,
      HjemStub.teal,
      HjemStub.mint,
    ];
    const eyebrows = ['Dagens kupp', 'Kun i kveld', 'Tilbud', 'Tilbud'];
    // Step 12: the admin's hero offers come first («Tilbud og fremheving»).
    final featured = _featuredTilbud();
    final deals = swipe
        .where((p) => p.originalAmount > p.amount && p.amount > 0)
        .take((4 - featured.length).clamp(0, 4).toInt())
        .toList();
    if (featured.isNotEmpty || deals.isNotEmpty) {
      return [
        ...featured,
        for (var k = 0; k < deals.length; k++)
          () {
            final p = deals[k];
            final spar = p.originalAmount - p.amount;
            final pst = p.discountPercent > 0
                ? p.discountPercent
                : (spar / p.originalAmount * 100).round();
            return HjemTilbud(
              eyebrow: eyebrows[k],
              navn: p.productName,
              butikk: p.storeName,
              meta: p.distance > 0
                  ? '${p.distance.toStringAsFixed(1).replaceAll('.', ',')} km unna'
                  : 'Bergen',
              logoUrl: p.storeLogo.isEmpty ? null : p.storeLogo,
              fotoUrl: p.productImage.isEmpty ? null : p.productImage,
              ny: _kr(p.amount),
              gml: _kr(p.originalAmount),
              verdi: '−$pst %',
              under: 'Spar ${_kr(spar)}',
              verdiStr: k == 0 ? 22 : 28,
              stub: stubs[(k + featured.length) % stubs.length],
              onTap: () => _openProduct(
                BergenProductCard(
                  id: p.productId,
                  name: p.productName,
                  store: p.storeName,
                  priceText: _kr(p.amount),
                  price: p.amount,
                  storeId: p.storeId,
                ),
              ),
            );
          }(),
      ];
    }
    // No discounts in the feed: no coupons — the row is left out rather than
    // filled with the design's samples (backend plan Step 8).
    return const [];
  }

  // The design's sample coupons, kept for reference only (never shown).
  // ignore: unused_element
  List<HjemTilbud> _tilbudPrototype() {
    return [
      HjemTilbud(
        eyebrow: 'Dagens kupp',
        navn: 'Crispy chicken',
        butikk: 'Burger King',
        meta: 'Bergen Storsenter · 25 min',
        logoAsset: BergenAssets.bkLogo,
        fotoAsset: BergenAssets.bkWhopper,
        ny: '89 kr',
        gml: '129 kr',
        verdi: '−30 %',
        under: 'Spar 40 kr',
        verdiStr: 22,
        stub: HjemStub.oransje,
        onTap: _comingSoon,
      ),
      HjemTilbud(
        eyebrow: 'Kun i kveld',
        navn: 'Pommes frites, stor',
        butikk: 'Burger King',
        meta: 'Bergen Storsenter · 25 min',
        logoAsset: BergenAssets.bkLogo,
        ny: '59 kr',
        gml: '118 kr',
        verdi: '2 for 1',
        under: 'Betal for én',
        verdiStr: 24,
        stub: HjemStub.gull,
        onTap: _comingSoon,
      ),
      HjemTilbud(
        eyebrow: 'Fersk i dag',
        navn: 'Fiskesuppe for to',
        butikk: 'Nordnes Fisk',
        meta: 'Nordnes · 30 min',
        ny: '164 kr',
        gml: '219 kr',
        verdi: '−25 %',
        under: 'Spar 55 kr',
        verdiStr: 24,
        stub: HjemStub.teal,
        onTap: _comingSoon,
      ),
      HjemTilbud(
        eyebrow: 'Ut av ovnen',
        navn: 'Seks kanelboller',
        butikk: 'Sandviken Bakeri',
        meta: 'Sandviken · 20 min',
        ny: '129 kr',
        gml: 'Levering 0 kr',
        gmlStrek: false,
        verdi: 'Fri frakt',
        under: 'Spar 39 kr',
        verdiStr: 20,
        stub: HjemStub.mint,
        onTap: _comingSoon,
      ),
    ];
  }

  /// Norwegian kroner: "149 kr", "139,30 kr".
  static String _kr(double v) => KasseCopy.kr(v);

  /// V1-HJ-05: øre → «149,50 kr» / «1 299 kr» (was `~/ 100`, which dropped the øre).
  static String _oreKr(int ore) => KasseCopy.kr(ore / 100);

  static String? _vurdering(Object? raw) {
    final v = double.tryParse('${raw ?? ''}'.replaceAll(',', '.'));
    if (v == null || v <= 0) return null;
    return v.toStringAsFixed(1).replaceAll('.', ',');
  }

  BergenStoreCard _storeFromList(StoreListItem s) => BergenStoreCard(
    id: s.storeId ?? 0,
    name: s.storeName ?? '',
    subtitle: (s.storeProducts ?? '').isNotEmpty
        ? s.storeProducts!
        : (s.offer ?? ''),
    open: (s.storeStatus ?? 0) == 1,
    bannerUrl: (s.storeBanner ?? '').isEmpty ? null : s.storeBanner,
    eta: (s.orderDeliveryTime ?? 0) > 0
        ? BergenCopy.minutes(s.orderDeliveryTime!)
        : null,
    // The design's «4,6»: one decimal with a comma; no rating shows nothing
    // (the API sends «0.00» for a store nobody has rated).
    rating: _vurdering(s.averageRatings),
    offer: (s.offer ?? '').isEmpty ? null : s.offer,
  );

  BergenStoreCard _storeFromExplore(HareStoreListItems s) => BergenStoreCard(
    id: s.storeId,
    name: s.storeName,
    subtitle: s.description,
    open: true,
    bannerUrl: s.storeImage.isEmpty ? null : s.storeImage,
    eta: s.deliveryTime > 0 ? BergenCopy.minutes(s.deliveryTime) : null,
    rating: s.storeRating > 0 ? s.storeRating.toStringAsFixed(1).replaceAll('.', ',') : null,
  );

  void _ensurePopulaert(BergenCategory cat) {
    if (cat.id == 0 || !_populaertSpurt.add(cat.id)) return;
    _loadPopulaert(cat.id).then((list) {
      if (!mounted) return;
      setState(() => _populaertByCat[cat.id] = [
        for (final p in list)
          if (p.id != 0 && p.storeId != 0)
            BergenProductCard(
              id: p.id,
              name: p.name,
              store: p.storeName,
              priceText: p.priceText,
              price: p.priceOre / 100,
              storeId: p.storeId,
              imageUrl: p.imageUrl,
            ),
      ]);
    });
  }

  /// A new delivery address: the kept store rails were for the old position
  /// (distance, delivery reach, order), so they are dropped and the rail in
  /// view is asked for again. The first address of a start only sets the
  /// position — the rails are fetched for it anyway.
  void _nyAdresse(AddressListItem? a) {
    if (a == null) return;
    final pos = '${a.lat},${a.long}';
    final forrige = _storesPos;
    _storesPos = pos;
    if (forrige == null || forrige == pos || !mounted) return;
    setState(() {
      _storesGen++;
      _storesByCat.clear();
      _storesLoading.clear();
    });
  }

  void _ensureStores(BergenCategory cat) {
    if (cat.id == 0) return;
    if (_storesByCat.containsKey(cat.id) || _storesLoading.contains(cat.id)) {
      return;
    }
    _storesLoading.add(cat.id);
    final seq = ++_storesRequestSeq;
    final gen = _storesGen;
    _storeRepo
        .fetch(cat.id, surface: 'home')
        .then((list) {
          // An answer for the address before the last change is not shown.
          if (!mounted || gen != _storesGen) return;
          setState(() {
            _storesLoading.remove(cat.id);
            _storesByCat[cat.id] = [for (final s in list) _storeFromList(s)];
            for (final s in list) {
              if (s.newOnAerend && (s.storeId ?? 0) > 0) HjemNy.nye.add(s.storeId!);
            }
          });
        })
        .catchError((Object e) {
          logd('BergenHome', 'stores for ${cat.id}: $e');
          if (!mounted || gen != _storesGen) return;
          setState(() {
            _storesLoading.remove(cat.id);
            if (seq == _storesRequestSeq) _storesByCat[cat.id] = const [];
          });
        });
  }

  List<BergenStoreCard> _storesFor(
    BergenCategory cat,
    HareExplorePojo? explore,
  ) {
    final own = _storesByCat[cat.id];
    if (own != null && own.isNotEmpty) return own;
    final fallback = <BergenStoreCard>[
      if (explore != null) ...[
        for (final s in explore.lunchList) _storeFromExplore(s),
        for (final s in explore.fastList) _storeFromExplore(s),
      ],
    ];
    if (fallback.isNotEmpty) {
      final seen = <int>{};
      return [
        for (final s in fallback)
          if (seen.add(s.id)) s,
      ];
    }
    // The rail says «Ingen butikker her ennå»; no sample cards.
    return const [];
  }

  bool get _showSurprise {
    if (isGuestUser()) return false;
    if (HjemHarness.pose) return true;
    final t = DateTime.now().hour;
    return (t >= 11 && t < 14) || (t >= 16 && t < 21);
  }

  /// The wheel slot holding a shop that is «Ny i bydelen» (`vsNyLykt`), or
  /// null. The debug harness lights «Mat & fisk», as the prototype does.
  int? _nyKat(Map<int, BergenCategory> slots) {
    if (HjemNy.tvunget) return 1;
    for (final e in slots.entries) {
      if ((_storesByCat[e.value.id] ?? const []).any((b) => HjemNy.uapnet(b.id))) return e.key;
    }
    return null;
  }

  void _nyEndret() {
    if (mounted) setState(() {});
  }

  // ── Actions ─────────────────────────────────────────────────────────────

  void _openCategory(BergenCategory cat, {String? fane}) {
    if (cat.id == 0) {
      _comingSoon();
      return;
    }
    setSelectedServiceInPref(cat.id, cat.name, cat.iconUrl ?? '');
    BergenRoutes.pushOr(
      context,
      '/bergen/kategori/${slugOf(cat.name)}',
      arguments: {'id': '${cat.id}', 'name': cat.name, 'fane': ?fane},
      orElse: () => openScreen(context, const DSHome()),
    );
  }

  void _openArk() {
    // V2-HAP-01: through AeHaptikk, so Konto's «Vibrasjon» off silences it (a raw selectionClick ignored it).
    AeHaptikk.tikk(gammel: HapticFeedback.selectionClick);
    setState(() => _arkOpen = true);
  }

  void _closeArk() => setState(() => _arkOpen = false);

  Future<List<HjemArkProduct>> _loadPopulaert(int categoryId) async {
    final list = await OpsCustomerApi().populaert(categoryId);
    return [for (final j in list) HjemArkProduct.fromJson(j)];
  }

  void _openStore(BergenStoreCard s) {
    if (s.id == 0) {
      _comingSoon();
      return;
    }
    BergenRoutes.pushOr(
      context,
      '/bergen/butikk/${s.id}',
      arguments: {'name': s.name, 'from': 'home'},
      orElse: () =>
          openScreen(context, StoreDetail(storeId: s.id, storeName: s.name)),
    );
  }

  void _openProduct(BergenProductCard p) {
    if (p.storeId == 0) {
      _comingSoon();
      return;
    }
    // The store page opens the product sheet for `product_id` (Phase 4).
    BergenRoutes.pushOr(
      context,
      '/bergen/butikk/${p.storeId}',
      arguments: {'name': p.store, 'product_id': '${p.id}', 'from': 'home'},
      orElse: () => openScreen(
        context,
        StoreDetail(storeId: p.storeId, storeName: p.store),
      ),
    );
  }

  Future<void> _addProduct(int storeId, int productId, String name) async {
    if (storeId == 0 || productId == 0) {
      _comingSoon();
      return;
    }
    // Owner 2026-12-22: a product with something to choose opens in its store with its sheet.
    if (await OpsButikkApi().trengerArk(productId)) {
      if (!mounted) return;
      BergenRoutes.push(context, '/bergen/butikk/$storeId', arguments: {'name': name, 'product_id': '$productId'});
      return;
    }
    if (!mounted) return;
    if (!await showGuestLoginSheet(
      context,
      prompt: GuestLoginPrompt.checkout,
    )) {
      return;
    }
    AeHaptikk.tikk();
    await _bloc.addOrderCart(storeId, productId, 1);
    _syncCartBadge();
  }

  void _onFloatAdd(BergenFloatItem f) =>
      _addProduct(f.storeId, f.productId, f.title);

  void _onFloatSunk(BergenFloatItem f) {
    setState(() => _hiddenFloats.add(f.id));
    openSimpleSnackbar(BergenCopy.sunk);
  }

  void _onFloatNever(BergenFloatItem f) {
    setState(() => _hiddenFloats.add(f.id));
    openSimpleSnackbar(BergenCopy.aegilRemembers);
    // Customer Step 5: stored as a product exclusion (Det Ægil vet om deg can remove it).
    if (f.productId > 0) unawaited(A3Services.aegil().neverProduct(f.productId).catchError((_) => false));
  }

  Future<void> _openAddressSheet({bool ny = false}) async {
    if (!await showGuestLoginSheet(context, prompt: GuestLoginPrompt.address)) {
      return;
    }
    if (!mounted) return;
    await visAdresseArk(context, _adrKilde, ny: ny);
  }

  /// The header's "· 25–35 min" follows coverage for the chosen place.
  void _hentHodeEta(AddressListItem? a) {
    if (a == null || a.addressId == 0) return;
    _lastFrakt(a);
    _adrKilde.dekning(a).then((d) {
      if (mounted) _hodeEtaN.value = d?.hodeEta;
      LeveringsSone.settAdresse(d?.deliveryState); // v3 Step 8: «Bare henting nå» on the address button
    });
  }

  // ── Build ───────────────────────────────────────────────────────────────

  /// Heat plan Step 0 (harness `reise`): the 30-minute customer journey,
  /// the same timeline every run — Hjem 8 min → Kategori 3 min → Butikk
  /// 3 min → Kurv 4 min → Sporing 8 min → Utforsk 4 min. Each change is
  /// logged as `PERF_REISE <name>` so the samples can be split per screen.
  void _reise() {
    final nav = Navigator.of(context);
    void hjem() => nav.popUntil((r) => r.isFirst);
    void fane(int i) => context.findAncestorStateOfType<HomeMainV1State>()?.switchToTab(i);
    final steg = <(int, String, void Function())>[
      (0, 'hjem', () => fane(0)),
      (480, 'kategori', () => BergenRoutes.push<dynamic>(context, '/bergen/kategori', arguments: {'id': '5', 'name': 'Restauranter'})),
      (660, 'butikk', () => BergenRoutes.push<dynamic>(context, '/bergen/butikk/43')),
      (840, 'kurv', () {
        hjem();
        fane(2);
      }),
      (1080, 'sporing', () {
        hjem();
        fane(0);
        BergenRoutes.push<dynamic>(context, '/bergen/sporing/400');
      }),
      (1560, 'utforsk', () {
        hjem();
        fane(1);
      }),
      (1800, 'ende', () {}),
    ];
    for (final (sek, navn, gjor) in steg) {
      Future.delayed(Duration(seconds: sek), () {
        if (!mounted) return;
        debugPrint('PERF_REISE $navn');
        gjor();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    BergenHome.byggTeller++;
    final s = context.bs;
    final safeTop = MediaQuery.paddingOf(context).top;
    final screenH = MediaQuery.sizeOf(context).height;
    final hour = DateTime.now().hour;
    final look = BergenWeatherLook.forHour(hour);

    return StreamBuilder<ApiResponse<HomeCatePojo>>(
      stream: _bloc.subjectHomeCat.stream,
      builder: (context, homeSnap) {
        if (homeSnap.data?.status == Status.completed) {
          _lastHome = homeSnap.data!.data;
        }
        final home = _lastHome;
        final categories = _categories(home);
        final slots = _slots(categories);
        final catIndex = _catIndex.clamp(0, categories.length - 1);
        final focused = slots[_hjulI] ?? slots[0] ?? categories[catIndex];
        _ensureStores(focused);

        return StreamBuilder<ApiResponse<HareSwipeListPojo>>(
          stream: _bloc.subjectHareSwipe.stream,
          builder: (context, swipeSnap) {
            if (swipeSnap.data?.status == Status.completed) {
              _lastSwipe = swipeSnap.data!.data;
            }
            final swipe = _lastSwipe?.swipeList ?? const <SwipeCardModel>[];
            return StreamBuilder<ApiResponse<HareExplorePojo>>(
              stream: _bloc.subjectHareExplore.stream,
              builder: (context, exploreSnap) {
                if (exploreSnap.data?.status == Status.completed) {
                  _lastExplore = exploreSnap.data!.data;
                }
                final explore = _lastExplore;
                final stores = _storesFor(focused, explore);
                // Onboarding Step 2: the tour's Butikk section rows to the first open restaurant.
                if (_hjulI == 0 && stores.isNotEmpty) {
                  OnbRunde.instance.butikkId = stores.first.id;
                  OnbRunde.instance.butikkNavn = stores.first.name;
                }
                final products = _products(swipe, focused);
                final floats = _floats(swipe);

                double heroOpacityFor(double k) => (1 - ((k / s) - 120).clamp(0.0, 92.0) / 92).clamp(0.0, 1.0);
                // Vindu's stripe keeps its distance from the bottom (640 of
                // the 844 frame); the scene runs 34px under it.
                final vinduTop = screenH - (844 - 640) * s;
                double sheetTopFor(double k) => _vindu
                    ? vinduTop + _stripeDy * s
                    : safeTop + (_kSheetTop + _dragY) * s - k;
                // Vindu's own stripe (no parallax there: `_kN` is 0 in Vindu).
                final sheetTop = sheetTopFor(0);
                final heroH = _vindu
                    ? vinduTop + 34 * s - safeTop
                    : (kHjemHeroH + (_dragY > 0 ? _dragY : 0)) * s;
                final restLive = stores.isNotEmpty && focused == slots[0]
                    ? BergenCopy.openNow(stores.where((e) => e.open).length)
                    : _liveTekst(slots[0]);

                return OnbTimeline(
                  durationMs: 340,
                  builder: (context, t, child) {
                    // skjermInn .34s cubic-bezier(.2,.9,.3,1)
                    final e = const Cubic(
                      .2,
                      .9,
                      .3,
                      1,
                    ).transform(onbP(t, 0, 340));
                    return Opacity(
                      opacity: e,
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..translateByDouble(0, (1 - e) * 10 * s, 0, 1)
                          ..scaleByDouble(
                            .985 + .015 * e,
                            .985 + .015 * e,
                            1,
                            1,
                          ),
                        child: child,
                      ),
                    );
                  },
                  // Bergen 29 Oct: the 3D-logo pull (`scrollLaster`); the
                  // sheet and the hero follow it through `_pullN`.
                  child: BergenDraLaster(
                    aktiv: !_vindu,
                    flyttInnhold: false,
                    // V1-HJ-02: the puck rides the sheet's top edge — the
                    // 2 Dec design measures from the scroller under the
                    // finger (`ldrStart` top0), and on Hjem that is the sheet.
                    topp: sheetTop,
                    onY: _onPull,
                    onRefresh: _oppdaterAlt,
                    child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: kBergenScreenGradient,
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // radial-gradient(80% 50% at 14% 0%, rgba(255,255,255,.22) …)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: bergenRadial(
                              center: const Offset(.14, 0),
                              radii: const Offset(.8, .5),
                              colors: const [
                                Color(0x38FFFFFF),
                                Color(0x00FFFFFF),
                              ],
                              stops: const [0, .6],
                            ),
                          ),
                        ),

                        // ── Hero ───────────────────────────────────────
                        // Clipped at the status bar: the design's frame
                        // starts at y=0, ours below the safe area.
                        if (!(!kReleaseMode && HjemHarness.heroAv))
                        Positioned(
                          left: 0,
                          right: 0,
                          top: safeTop,
                          bottom: 0,
                          child: _HjemInn(
                            on: _inn,
                            index: 1,
                            child: ClipRect(
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                AnimatedBuilder(
                                  animation: Listenable.merge([_kN, _pullN]),
                                  builder: (context, hero) {
                                    final k = _kN.value, py = _vindu ? 0.0 : _pullN.value;
                                    final heroOpacity = heroOpacityFor(k);
                                    return AnimatedPositioned(
                                      duration: Duration(milliseconds: _soneBytt ? 340 : 0),
                                      curve: const Cubic(.2, .9, .3, 1),
                                      left: 0,
                                      right: 0,
                                      top: _vindu ? 0 : _kHeroTop * s - k,
                                      height: heroH + py,
                                      child: IgnorePointer(
                                        ignoring: heroOpacity < .05,
                                        child: Opacity(opacity: heroOpacity, child: hero),
                                      ),
                                    );
                                  },
                                  // Its own layer: the hero's shaders and loops repaint
                                  // the hero, never the sheet beside it. Its loops rest
                                  // while the sheet scrolls (`BergenPerf.ruller`): measured on
                                  // the simulator they were the largest raster cost of a
                                  // scroll frame; they carry on from the same pose at the end.
                                  child: RepaintBoundary(
                                      child: LfFrame(
                                        child: ValueListenableBuilder<bool>(
                                        valueListenable: BergenPerf.ruller,
                                        builder: (context, ruller, hero) => TickerMode(
                                          enabled: _heroLiv && !ruller && !(!kReleaseMode && HjemHarness.heroStille),
                                          child: hero!,
                                        ),
                                        child: HjemHero(
                                          vaer: _hjemVaer(look),
                                          floats: floats,
                                          onFloatAdd: _onFloatAdd,
                                          onFloatSink: _onFloatSunk,
                                          onFloatNever: _onFloatNever,
                                          onPose: _openPose,
                                          onFjordfiske: _openFjordfiske,
                                          playIntro: _playIntro,
                                          extraHeight: _dragY > 0 ? _dragY : 0,
                                          ekstra: _pullN,
                                          vindu: _vindu,
                                        ),
                                        ),
                                      ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ),
                        ),

                        // ── Under kaien (L2663): behind the sheet's end ──
                        if (!_vindu)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: 300 * s,
                            // Behind the sheet's end: hidden until the sheet's
                            // `hjemInn` is done, so it never shows through the
                            // sheet while it fades in.
                            child: _HjemInn(
                              on: _inn,
                              index: 5,
                              etterArk: true,
                              child: RepaintBoundary(
                              child: LfFrame(
                              // Perf plan: while the sheet's end is ≥ 900 px below
                              // the screen the opaque sheet covers this scene
                              // completely; Offstage keeps its state but stops
                              // compositing its ~30 offscreen passes every frame.
                              child: Offstage(
                              offstage: !_kaienLiv && BergenPerf.dekketPaa,
                              child: TickerMode(
                              enabled: _kaienLiv,
                              child: HjemUnderKaien(
                                vist: _kaien,
                                reker: _underKaien == null
                                    ? null
                                    : HjemKaienFunn(
                                        tittel: _underKaien!.title,
                                        under: _underKaien!.sub.isEmpty
                                            ? _underKaien!.store
                                            : '${_underKaien!.store} · ${_underKaien!.sub}',
                                        pris: _underKaien!.price,
                                        onTap: _onUnderKaienOffer,
                                      ),
                                pose: _kaienPose(),
                                frakt: _kaienFrakt(),
                                onLinje: aegilFindCount() > 0 ? _openBrett : null,
                              ),
                              ),
                              ),
                            ),
                            ),
                            ),
                          ),

                        // ── Sheet (ark) ────────────────────────────────
                        AnimatedBuilder(
                          animation: Listenable.merge([_kN, _pullN]),
                          builder: (context, sheet) => AnimatedPositioned(
                            duration: Duration(milliseconds: _dragging || _puller ? 0 : 340),
                            curve: const Cubic(.2, .9, .3, 1),
                            left: 0,
                            right: 0,
                            top: sheetTopFor(_kN.value) + (_vindu ? 0 : _pullN.value),
                            height:
                                screenH -
                                (safeTop + _kSheetTop * s) +
                                _kSheetSlide * s,
                            child: sheet!,
                          ),
                          child: _HjemInn(
                            on: _inn,
                            index: 5,
                            ark: true,
                            child: _Sheet(
                            controller: _scroll,
                            onMetrics: _onScroll,
                            child: TickerMode(
                            enabled: !(!kReleaseMode && HjemHarness.arkStille),
                            child: _sheetBody(
                              context,
                              categories: categories,
                              catIndex: catIndex,
                              focused: focused,
                              stores: stores,
                              products: products,
                              storesLoading: _storesLoading.contains(
                                focused.id,
                              ),
                              slots: slots,
                              tilbud: _tilbud(swipe),
                            )),
                          ),
                          ),
                        ),

                        // ── «Ny i bydelen» lantern (L2508, z 4) ──────────
                        // In the prototype it sits behind the Forundringspose
                        // float and under the sheet on Hjem, so it only reads
                        // in Vindu, over the open water.
                        if (_vindu && _nyKat(slots) != null)
                          Positioned(
                            left: 84 * s,
                            top: safeTop + 160 * s,
                            child: const HjemNyLykt(),
                          ),

                        // ── Header row (`visKromOver`) ─────────────────
                        if (!_vindu)
                          Positioned(
                            left: 0,
                            right: 0,
                            top: safeTop + _kHeaderTop * s,
                            height: 56 * s,
                            child: _HjemInn(
                              on: _inn,
                              index: 0,
                              child: LfFrame(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: StreamBuilder<AddressListItem?>(
                                  stream: _bloc.deliveryAddress,
                                  builder: (context, snap) {
                                    final raw = snap.data?.address ?? '';
                                    // Perf Step 7 (C3): the header alone follows the bell and the ETA.
                                    return ListenableBuilder(
                                      listenable: _hodeLytt,
                                      builder: (context, _) => HjemHeader(
                                        address: raw.isEmpty
                                            ? ''
                                            : raw.split(',').first.trim(),
                                        type: hjemAdrType(snap.data?.type ?? ''),
                                        eta: _hodeEtaN.value,
                                        unread:
                                            HjemHarness.unread ??
                                            HjemVarsler.uleste.value,
                                        onAddress: _openAddressSheet,
                                        bjelleTilt: _bjelleTiltN.value,
                                        onBell: () => HjemVarsler.apne(context),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            ),
                          ),

                        // Seam (AGIL-CONTRACT §2.2): the cold-start "Mens du
                        // var borte" card over the scene (design L9017, top
                        // 118), when agil-3 has something to say.
                        if (!_vindu)
                          // Customer Step 7: the one-time push invitation takes the slot first (same card style).
                          if (pushInviteCard(context) ?? mensDuVarBorteCard(context) case final borte?)
                            Positioned(
                              left: 0,
                              right: 0,
                              top: safeTop + 118 * s,
                              child: lfFlow(
                                390,
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: borte,
                                ),
                              ),
                            ),

                        // ── Vindu: chrome, search and the category stickers
                        if (_vindu) ...[
                          Positioned(
                            left: 0,
                            right: 0,
                            top: safeTop,
                            height: heroH,
                            child: LfFrame(
                              child: StreamBuilder<AddressListItem?>(
                                stream: _bloc.deliveryAddress,
                                builder: (context, snap) {
                                  final raw = snap.data?.address ?? '';
                                  // Perf Step 7 (C3): Vindu's bell follows the count by itself.
                                  return ValueListenableBuilder<int>(
                                    valueListenable: HjemVarsler.uleste,
                                    builder: (context, uleste, _) => HjemVinduLag(
                                    vaer: _hjemVaer(look),
                                    adresse: raw.isEmpty
                                        ? 'Velg adresse'
                                        : raw.split(',').first.trim(),
                                    uleste: HjemHarness.unread ?? uleste,
                                    live: [
                                      restLive,
                                      for (var k = 1; k < 5; k++)
                                        BergenCopy.kommerSnart,
                                    ],
                                    opacity: (1 + _stripeDy / 90).clamp(
                                      0.0,
                                      1.0,
                                    ),
                                    onAdresse: _openAddressSheet,
                                    onBjelle: () => HjemVarsler.apne(context),
                                    onSok: () => BergenRoutes.pushOr(
                                      context,
                                      '/bergen/sok',
                                      orElse: _comingSoon,
                                    ),
                                    onAegil: _openAegil,
                                    onKategori: (k) {
                                      _velgHjul(k, categories, slots);
                                      _settVindu(false);
                                    },
                                  ),
                                  );
                                },
                              ),
                            ),
                          ),
                          AnimatedPositioned(
                            duration: Duration(
                              milliseconds: _soneBytt ? 340 : 0,
                            ),
                            curve: const Cubic(.2, .9, .3, 1),
                            left: 0,
                            right: 0,
                            top: sheetTop,
                            child: lfFlow(
                              390,
                              HjemVinduStripe(
                                onToggle: () => _settVindu(false),
                                onDragStart: (_) =>
                                    setState(() => _stripeDy = 0),
                                onDragUpdate: (d) => setState(
                                  () => _stripeDy = (_stripeDy + d.delta.dy / s)
                                      .clamp(-160.0, 0.0),
                                ),
                                onDragEnd: (d) {
                                  final opp =
                                      _stripeDy < -70 ||
                                      (d.primaryVelocity ?? 0) < -400;
                                  setState(() => _stripeDy = 0);
                                  if (opp) _settVindu(false);
                                },
                                butikker: [
                                  for (final r in _igjen) '${(r['store'] as Map)['name'] ?? ''}',
                                ],
                                onButikk: _bestillIgjen,
                              ),
                            ),
                          ),
                        ],

                        // ── Ark (design L7146): both «Se alle» ──────────
                        if (_arkOpen) ...[
                          // A tap above the sheet closes it too.
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _closeArk,
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            top: safeTop + 96 * s,
                            bottom: 0,
                            child: PopScope(
                              canPop: false,
                              onPopInvokedWithResult: (didPop, _) {
                                if (!didPop) _closeArk();
                              },
                              child: HjemArk(
                                categories: categories,
                                index: catIndex,
                                stores: stores,
                                openCount: stores.where((x) => x.open).length,
                                loadProducts: _loadPopulaert,
                                onIndexChanged: (i) =>
                                    setState(() => _catIndex = i),
                                onClose: _closeArk,
                                onMore: () {
                                  _closeArk();
                                  _toExplore();
                                },
                                onOpenStore: _openStore,
                                onOpenProduct: (p) => _openProduct(
                                  BergenProductCard(
                                    id: p.id,
                                    name: p.name,
                                    store: p.storeName,
                                    priceText: p.priceText,
                                    price: p.priceOre / 100,
                                    storeId: p.storeId,
                                  ),
                                ),
                                onAdd: (p) =>
                                    _addProduct(p.storeId, p.id, p.name),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _sheetBody(
    BuildContext context, {
    required List<BergenCategory> categories,
    required int catIndex,
    required BergenCategory focused,
    required List<BergenStoreCard> stores,
    required List<BergenProductCard> products,
    required bool storesLoading,
    required Map<int, BergenCategory> slots,
    required List<HjemTilbud> tilbud,
  }) {
    final s = context.bs;
    final openCount = stores.where((e) => e.open).length;

    // One layer for the body, one per section inside: while the sheet scrolls,
    // the sections' pictures move as cached layers instead of being redrawn
    // (every CSS shadow and holo in view), and a section's own loop repaints
    // only itself.
    Widget lag(Widget w) => w is SizedBox ? w : RepaintBoundary(child: w);
    return RepaintBoundary(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16 * s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_visAegilHandtak) ...[
                _PullHandle(
                  dragging: _dragging,
                  dragY: _dragY,
                  onDragStart: _dragStart,
                  onDragUpdate: _dragUpdate,
                  onDragEnd: _dragEnd,
                  onTap: _handleTap,
                ),
                SizedBox(height: 6 * s),
              ] else
                SizedBox(height: 16 * s),
            ],
          ),
        ),
        // Kategorirad: the full frame width (margin 4px -16px 0).
        Padding(
          padding: EdgeInsets.only(top: 4 * s),
          child: lfFlow(
            390,
            OnbMaal(
              id: 'kategorirad',
              child: HjemHarness.probe('hjul', InsightsTap(element: 'home.category_wheel', withPosition: true, child: HjemKategoriHjul(
              kategorier: [
                for (var k = 0; k < 5; k++)
                  HjemHjulKat(
                    navn: kHjemKatNavn[k],
                    live: k == 0 && stores.isNotEmpty && focused == slots[0]
                        ? BergenCopy.openNow(openCount)
                        : _liveTekst(slots[k]),
                    ikon: k,
                    snart: _erSnart(k),
                    varsles: _snartVarsle.contains(k),
                    ny: _nyKat(slots) == k,
                  ),
              ],
              index: _hjulI,
              onIndex: (k) => _velgHjul(k, categories, slots),
              onOpen: (k) {
                final c = slots[k];
                if (c != null) _openCategory(c);
              },
              onSnart: _openSnart,
              ))),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16 * s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final w in <Widget>[
              // Onboarding Step 3: «Vil du se hva mer Ærend kan?» (design L3509, between the wheel and Hurtig).
              ListenableBuilder(
                listenable: Listenable.merge([OnbStatus.instance, OnbRunde.instance]),
                builder: (context, _) => OnbStatus.instance.visHjemKort && !OnbRunde.instance.aktiv
                    ? lfFlow(
                        358,
                        OnbHjemKort(
                          onSpill: () {
                            OnbStatus.instance.merkHjemKort();
                            OnbRunde.instance.spillAv();
                          },
                          onLukk: OnbStatus.instance.merkHjemKort,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              SizedBox(height: 10 * s),
              lfFlow(
                358,
                // The line is the habit of the day from the customer's
                // delivered orders (the same data the screen reads).
                ValueListenableBuilder<HurtigData?>(
                  valueListenable: HurtigKilde.cache,
                  builder: (context, d, _) => OnbMaal(
                    id: 'hurtig',
                    radius: 26,
                    child: HjemHarness.probe('hurtig', InsightsTap(element: 'home.quick_entry', withPosition: true, child: HjemHurtigInngang(
                    linje: hurtigHjemLinje(d),
                    // Customer Step 14: the AI marks pill (design L2937) → «Bestill med en annen AI».
                    onAi: ClientFlags.on(ClientFlags.aiLinking) || AiStore.instance.harness ? () => AiArk.flyt(context, 'velg', fraHurtig: true) : null,
                    onTap: () async {
                      final r = await BergenRoutes.push<dynamic>(context, '/bergen/hurtig');
                      if (r == HurtigScreen.tilKurv && context.mounted) {
                        _shell?.switchToTab(BergenTab.cart.index);
                      }
                    },
                  ))),
                  ),
                ),
              ),
              lfFlow(
                358,
                HjemSeksjonHode(
                  tittel: BergenCopy.storesInBergen,
                  em: -.02,
                  prikker: 5,
                  prikk: _hjulI,
                ),
              ),
              SizedBox(height: 8 * s),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 360),
                switchInCurve: const Cubic(.2, .9, .3, 1),
                child: HjemHarness.probe('butikker', BergenStoreRail(
                  key: ValueKey(
                    'stores-${focused.id}-${stores.length}-$_hjulI',
                  ),
                  stores: kDebugMode && HjemHarness.railsTom ? const [] : stores,
                  // Not answered yet for this category: placeholders, not «ingen ennå».
                  loading: !(kDebugMode && HjemHarness.railsTom) && (storesLoading || focused.id == 0 || !_storesByCat.containsKey(focused.id)),
                  // A wrapped card opens the Kommer snart sheet.
                  onOpen: _erSnart(_hjulI) ? (_) => _openSnart(_hjulI) : _openStore,
                  onTom: _toExplore,
                  snart: _erSnart(_hjulI),
                )),
              ),
              Padding(
                padding: EdgeInsets.only(top: 12 * s, bottom: 2 * s),
                child: lfFlow(
                  358,
                  HjemHarness.probe('utforsk', ValueListenableBuilder<int>(
                    // Perf Step 7 (C3): the card alone follows the count.
                    valueListenable: _folgerNyeN,
                    builder: (context, nye, _) => InsightsTap(
                      element: 'home.explore_card',
                      withPosition: true,
                      child: HjemUtforskKort(
                        tittel: BergenCopy.exploreTitle,
                        linje: nye > 0 ? BergenCopy.exploreNye(nye) : null,
                        onTap: _toExplore,
                      ),
                    ),
                  )),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: 22 * s),
                child: lfFlow(
                  358,
                  tilbud.isEmpty && _personlig == null
                      ? const SizedBox.shrink()
                      : HjemHarness.probe('tilbud', HjemTilbudRad(tilbud: tilbud, personlig: _personlig, onAvslor: _avslorPersonlig, onMysterie: _tilPersonlig)),
                ),
              ),
              // Only with real bags tonight.
              if (_showSurprise && _poser.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 22 * s),
                  child: lfFlow(
                    358,
                    _hjemPoseKort(),
                  ),
                ),
              lfFlow(
                358,
                HjemSeksjonHode(
                  tittel: BergenCopy.popularTonight,
                  topp: 26,
                ),
              ),
              SizedBox(height: 10 * s),
              HjemHarness.probe('populaert', BergenProductRail(
                snart: _erSnart(_hjulI),
                products: kDebugMode && HjemHarness.railsTom ? const [] : products,
                loading: !(kDebugMode && HjemHarness.railsTom) && (focused.id == 0 || !_populaertByCat.containsKey(focused.id)),
                onOpen: _erSnart(_hjulI) ? (_) => _openSnart(_hjulI) : _openProduct,
                onAdd: (p) => _addProduct(p.storeId, p.id, p.name),
                onTom: _toExplore,
              )),
              ])
                lag(w),
            ],
          ),
        ),
        SizedBox(height: 16 * s),
        // The open water after the content (296 + the inner padding 316):
        // the waterline sits 314px above its end, so Under kaien, fixed at
        // the bottom of the screen behind the sheet, shows through.
        SizedBox(height: (296 + 316) * s),
      ],
    ),
    );
  }
}

// ── hjemInn (prototype L17389) ─────────────────────────────────────────────

/// `hjemInn`: once after the onboarding, Hjem's first nine visible pieces
/// rise in, 85 ms apart from 260 ms (`cubic-bezier(.2,.9,.3,1)` over the
/// whole run, `fill: backwards`). The sheet slides up 220 px with a 10 px
/// overshoot (900 ms); the rest rise 26 px from scale .97 (650 ms). The
/// prototype's order puts the header at 0, the hero at 1 and the sheet at 5.
class _HjemInn extends StatelessWidget {
  const _HjemInn({required this.on, required this.index, required this.child, this.ark = false, this.etterArk = false});

  final bool on;
  final int index;
  final bool ark;

  /// Stays hidden until the sheet at [index] has risen (Under kaien).
  final bool etterArk;
  final Widget child;

  static const Cubic _e = Cubic(.2, .9, .3, 1);

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    if (etterArk) {
      return BergenOnce(
        durationMs: 1,
        delayMs: 260 + index * 85.0 + 900,
        child: child,
        builder: (context, p, child) => Opacity(opacity: p >= 1 ? 1 : 0, child: child),
      );
    }
    return RepaintBoundary(
      child: BergenOnce(
        durationMs: ark ? 900 : 650,
        delayMs: 260 + index * 85.0,
        child: child,
        builder: (context, p, child) {
          final e = _e.transform(p.clamp(0.0, 1.0));
          if (ark) {
            final y = e < .7 ? 220 + (-10 - 220) * (e / .7) : -10 + 10 * ((e - .7) / .3);
            return Opacity(
              opacity: (e / .7).clamp(0.0, 1.0),
              child: Transform.translate(offset: Offset(0, y), child: child),
            );
          }
          return Opacity(
            opacity: e,
            child: Transform.translate(
              offset: Offset(0, 26 * (1 - e)),
              child: Transform.scale(scale: .97 + .03 * e, child: child),
            ),
          );
        },
      ),
    );
  }
}

// ── Sheet shell ───────────────────────────────────────────────────────────

class _Sheet extends StatelessWidget {
  const _Sheet({required this.controller, required this.child, this.onMetrics});

  final ScrollController controller;
  final Widget child;

  /// Perf plan: the content's size changed (stores loaded…); the owner
  /// re-evaluates which scenes are awake / painted without a scroll.
  final VoidCallback? onMetrics;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final r = Radius.circular(_kSheetRadius * s);
    return HjemVann(
      controller: controller,
      s: s,
      bunnLuft: 314,
      child: Container(
        decoration: CssDecoration(
          borderRadius: BorderRadius.only(topLeft: r, topRight: r),
          gradient: kBergenScreenGradient,
          boxShadow: const [
            BoxShadow(
              color: Color(0xCC04121A),
              offset: Offset(0, -24),
              blurRadius: 50,
              spreadRadius: -18,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.only(topLeft: r, topRight: r),
          child: Stack(
            children: [
              // radial highlights + bottom shade
              Positioned.fill(
                child: IgnorePointer(
                  child: Stack(
                    children: [
                      bergenRadial(
                        center: const Offset(.14, 0),
                        radii: const Offset(.8, .6),
                        colors: const [Color(0x47FFFFFF), Color(0x00FFFFFF)],
                        stops: const [0, .6],
                      ),
                      bergenRadial(
                        center: const Offset(.5, 1),
                        radii: const Offset(.9, .4),
                        colors: const [Color(0x8006141C), Color(0x0006141C)],
                        stops: const [0, .6],
                      ),
                    ],
                  ),
                ),
              ),
              bergenInsetTop(radius: _kSheetRadius * s, alpha: .4),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.only(topLeft: r, topRight: r),
                    border: Border.all(color: const Color(0x1AFFFFFF)),
                  ),
                ),
              ),
              NotificationListener<ScrollMetricsNotification>(
                onNotification: (n) {
                  // Harness `dekket: false` restores the old behaviour for A/B.
                  if (n.depth == 0 && BergenPerf.dekketPaa) onMetrics?.call();
                  return false;
                },
                child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.depth != 0) return false;
                  if (n is ScrollStartNotification) BergenPerf.ruller.value = true;
                  if (n is ScrollEndNotification) BergenPerf.ruller.value = false;
                  return false;
                },
                child: SingleChildScrollView(
                  controller: controller,
                  // Bergen 29 Oct: the top belongs to the pull (`scrollLaster`).
                  physics: BergenDraLaster.physics,
                  child: child,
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

// ── Pull handle ───────────────────────────────────────────────────────────

class _PullHandle extends StatelessWidget {
  const _PullHandle({
    required this.dragging,
    required this.dragY,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onTap,
  });

  final bool dragging;
  final double dragY;
  final GestureDragStartCallback onDragStart;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final wide = dragging && dragY.abs() > 60; // hbW 76 : 44
    final armed = dragging && dragY > 110;
    final up = dragging && dragY < -20;
    final color = armed ? BergenColors.mint : const Color(0xE0FFFFFF);
    final text = up
        ? BergenCopy.allStores
        : armed
        ? BergenCopy.releaseToOpen
        : (dragging && dragY > 24)
        ? BergenCopy.pullMore
        : BergenCopy.pullToAsk;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onVerticalDragStart: onDragStart,
      onVerticalDragUpdate: onDragUpdate,
      onVerticalDragEnd: onDragEnd,
      onVerticalDragCancel: () => onDragEnd(DragEndDetails()),
      child: Padding(
        padding: EdgeInsets.only(top: 10 * s),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: (wide ? 76 : 44) * s,
              height: 5 * s,
              decoration: CssDecoration(
                color: const Color(0x57FFFFFF),
                borderRadius: BorderRadius.circular(3 * s),
                boxShadow: const [
                  BoxShadow(color: Color(0x26FFFFFF), blurRadius: 8),
                ],
              ),
            ),
            SizedBox(height: 5 * s),
            AnimatedScale(
              scale: armed ? 1.09 : 1,
              duration: const Duration(milliseconds: 220),
              curve: const Cubic(.3, 1.3, .5, 1),
              child: SizedBox(
                height: 18 * s,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MiniAegil(size: 16 * s),
                    SizedBox(width: 6 * s),
                    // Perf plan: opacity on the colour (one text run, one
                    // stroked path): the same pixels without an Opacity layer.
                    Text(
                      text,
                      style: bText(
                        context,
                        10,
                        weight: FontWeight.w800,
                        letterSpacingEm: .02,
                        color: color.withValues(alpha: color.a * .72),
                      ),
                    ),
                    SizedBox(width: 6 * s),
                    AnimatedRotation(
                      turns: up ? .5 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: CustomPaint(
                        size: Size(9 * s, 9 * s),
                        painter: _ChevronPainter(color: color.withValues(alpha: color.a * .6)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniAegil extends StatelessWidget {
  const _MiniAegil({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    clipBehavior: Clip.antiAlias,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        center: Alignment(0, -.4),
        colors: [BergenColors.teal1, BergenColors.teal3],
        stops: [0, .8],
      ),
      boxShadow: [BoxShadow(color: Color(0xCCF2C14E), spreadRadius: 1)],
    ),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Transform.translate(
        offset: Offset(0, size * .06),
        child: Image.asset(
          BergenAssets.aegilFront,
          width: size,
          fit: BoxFit.fitWidth,
        ),
      ),
    ),
  );
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(6 * k, 10 * k)
        ..lineTo(12 * k, 16 * k)
        ..lineTo(18 * k, 10 * k),
      p,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter old) => old.color != color;
}
