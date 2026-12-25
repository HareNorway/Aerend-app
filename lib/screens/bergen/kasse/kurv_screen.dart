import 'package:aerend_insights/aerend_insights.dart' show Insights, InsightsTap;
import 'dart:async';
import 'dart:math' as math;

import '../../../data/aegil/aegil_app_repo.dart';
import '../aegil/aegil_guide.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart' show StripeException;
import 'package:url_launcher/url_launcher.dart';
import '../onboarding/onb_maal.dart';
import '../onboarding/onb_runde.dart';
import '../onboarding/onb_tips.dart';

import '../../../data/ops/bud_for_kjokken.dart';
import '../../../data/ops/dispatch_v1.dart';
import '../../../data/ops/fee_quote.dart';
import '../../../data/ops/kasse_models.dart';
import '../../../services/customer/client_flags.dart';
import '../../../networking/ops/ops_customer_api.dart';
import '../../../networking/ops/cus_api.dart';
import '../../../networking/ops/ops_kasse_api.dart';
import '../../../utils/guest_auth_helper.dart';
import '../../../utils/utils.dart';
import '../../../data/ops/butikk_models.dart';
import '../../../networking/ops/ops_butikk_api.dart';
import '../../common/auth/onboarding_kit.dart';
import '../../common/home/bergen/bergen_kit.dart';
import '../../common/home/bergen/bergen_nav.dart';
import '../kit/fane_bytte.dart';
import '../../common/homeMainV1/home_main_v1.dart';
import '../../common/manageAddress/manage_address_dl.dart';
import '../../deliveryService/checkout/checkout_dl.dart';
import '../kit/bergen_kit.dart';
import '../kit/bergen_css.dart';
import '../kit/bergen_motion.dart';
import '../../common/home/bergen/bergen_adr_kilde.dart';
import '../../common/home/home_bloc.dart';
import '../adresse/adr_ark.dart' show adrMerkeVis, visAdresseArk;
import '../hjem/hjem_harness.dart';
import 'hent_kart_sheet.dart';
import 'fee_breakdown_sheet.dart';
import 'kasse_copy.dart';
import 'kasse_sheets.dart';
import 'kasse_stripe.dart';
import 'kjop_sekvens.dart' show KjopBekreftetScreen;
import '../../common/swipeAerend/swipe_aerend_repo.dart';
import '../../common/swipeAerend/swipe_aerend_dl.dart' show SwipeCardModel, HareSwipeListPojo;
import 'kurv_betal.dart';
import '../aegil/aegil_agenter.dart' show GiftPending;
import '../meg/a3_services.dart';
import 'kurv_kvittering.dart';
import 'kurv_beskjed.dart';
import 'kurv_rader.dart';
import 'kurv_parts.dart';
import 'kurv_seilas.dart';
import 'package:aerend_customer/utils/route_names.dart';
import '../../../services/customer/beacons.dart';
import '../kit/laster_dra.dart';
import '../../../ui/kit/ae_haptic.dart';
import 'kurv_sync.dart';
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../../../data/points/points_models.dart';
import '../kit/fane_topp.dart';

/// `kurv` (L4973–5242 in `Ærend Kunde Bergen.dc.html`) at `/bergen/kurv`,
/// tab 2 of the shell — rebuilt 1:1 on 2026-09-26.
///
/// Seilas · kassen (the rowing header, [KurvSeilas]), the teal panel with
/// Levering / Henting ([KurvModus]), the lines ([KurvLinje]) and «Legg til noe
/// mer», the Endre rows (address / time / payment), the collapsible «Beskjed til budet» and «Beskjed til butikken»
/// rows ([KurvDorRad], [KurvButikkRad] — Design 21 Nov plan Step 2) and the tips card on `stigOpp` (delivery), the
/// SAMMENDRAG receipt with the dotted rows, the door note with Tolk (agil-3's
/// C4 — pushes `kAegilRoute` with `intent=door`), the share and «Kode ved
/// levering» toggles, the perforation and the teal Å BETALE NÅ box, the
/// lantern footer, and «Dra for å betale» ([KurvBetal]) on the existing
/// Vipps flow. The empty cart is Ægil pushing the trolley ([KurvTom]).
///
/// ## Design ledger — every property, design → Flutter
///
/// **Root** — `radial-gradient(80% 50% at 14% 0%, white .22 → 0 60%)` over
/// `180deg #2A6272 → #1E4F5C 42% → #173E48`; `skjermInn .34s
/// cubic-bezier(.2,.9,.3,1)` → [BergenOnce] on the whole screen.
///
/// **Seilas · kassen** — header `height 104; padding 26 16 0`; the 170×104 sea
/// box at the right: course `M-20 70 C40 56 90 82 150 66` dashed `5 7` white
/// .35 1.4px; `onbRing 9s 2s` ring 150×44 at `left:50%;top:66`; quay
/// `right:14;top:22;54×70` — deck `54×12 @36 r5 0 0 5 #8A6238→#5E4024 · 0 6px
/// 10px -6px rgba(3,16,24,.8)`, posts `4×12 #4A3018 @46 right 10/40`, logo tile
/// `38 r12 white · 0 0 0 2px white .8 · 0 8px 14px -8px rgba(3,16,24,.9)` with
/// two `damp 2.4s` bubbles (their `transform` uses an undefined `--dx`, so the
/// effective keyframe is the opacity fade only), «Bryggen» `8px 800 .04em
/// white .8`; boat `left:40;top:30` on `roInn 1.3s .1s cubic-bezier(.3,.9,.3,1)`
/// (`translateX −120 → 0`, opacity 1 at 20 %) — `roAvgang .75s
/// cubic-bezier(.4,0,.8,.4)` on pay (`+130px, scale .86, opacity 0`); 64×44 on
/// `roVugg 2.2s` (ty 0/−2/0, rot −1.5/1.5/−1.5); Ægil `front.png 36 @14,2`;
/// oars `aareA −28°→22°` / `aareB 28°→−22°` about (14,27)/(50,27), hull
/// `#6B4A2A / #8C6338 / #A5763D`, gunwale `#F2C14E 1.4`; wake `22×4 @−6,38
/// white .55 roKjolvann 2.2s` (tx 0→−22, scaleX .6→1.4, op .5→0); shadow
/// `44×6 radial white .45 sjoSkygge 2.2s`. Back `38 r14 glass 180deg white
/// .16→.07 · border .26 · inset 0 1.5px 0 .32 · 0 10px 18px -10px
/// rgba(4,18,26,.8) · scale(.92)`; title `PJS 26px 800 −.03em lh1`; sub `10.5px
/// 700 white .7` with the `6px #5CE0B8` dot glowing 8px → [KurvSeilas].
/// *Deviations:* the Ægil `drop-shadow(0 2px 3px)` and the boat's
/// `drop-shadow(0 6px 6px)` are off the moving layers; the store logo is the
/// cart store's logo from `OpsButikkApi.store` (the prototype's is the seed
/// store), with the store's initial when there is none.
///
/// **Panel** — `top:98; r28 28 0 0; 180deg #22586A → #1B4854 140px; inset 0
/// 1.5px 0 white .28; inset 0 0 0 1px white .14; 0 −12px 18px −10px
/// rgba(4,18,26,.6); 0 −34px 52px −26px rgba(4,18,26,.7); padding 10 16 290`.
///
/// **Levering / Henting** — `#EEE9DF` track `padding 4; inset 0 1.5px 3px
/// rgba(35,32,29,.14); inset 0 −1.5px 0 white .9; 0 1px 0 white .7`; thumb
/// `calc(50% − 6.5px)` `165deg #2A6272→#1E4F5C · inset .28 · 0 2px 0
/// rgba(11,38,45,.85) · 0 7px 11px −5px rgba(15,45,55,.7)`, `translateX .5s
/// cubic-bezier(.3,1.25,.4,1)`; labels `12.5px 800 −.01em` white / `#55504A`
/// with the truck / bag icons `15 stroke 2`; pressed `translateY(1.5px)` →
/// [KurvModus].
///
/// **Lines** — card `mt 12; r22; padding 4 12; glass; 0 18px 30px −18px`;
/// row `gap 11; padding 10 0; border-bottom white .12`; tile `48 r16 {{tint}}
/// · inset 0 2px 0 white .7 · inset 0 −9px 15px rgba(60,35,10,.2) · 0 0 0 1px
/// white .6 · 0 2px 0 rgba(190,170,140,.6) · 0 8px 13px −7px rgba(60,35,10,.55)`
/// with the radial sheen; name `13px 800 white`, «n stk. · pris kr per stk.»
/// `10.5px 700 white .62`; stepper `rgba(0,0,0,.26) · inset 0 2px 5px
/// rgba(0,0,0,.45) · inset 0 −1px 0 white .14 · padding 3 · gap 3`, buttons
/// `36 · 180deg #FFFFFF→#F3EFE6 · 0 1.5px 0 #D9D2C4 · 0 2.5px 0 rgba(90,74,48,.3)
/// · 0 5px 7px −4px rgba(35,32,29,.5)`, glyphs `11 stroke 3.2 #23201D`,
/// count `12.5px 800 min-width 18`; sum `PJS 14px 800 −.02em` + «kr» `10px
/// 800 white .5`; «Legg til noe mer» `12px 800 #5CE0B8` with the plus `13
/// stroke 2.6`, «Glemte du drikke?» `10.5px 700 white .5` → [KurvLinje],
/// [KurvLeggMer]. *Deviation:* the tile shows the product image over the
/// design's category gradient; the design's category art (`#ico-*`) needs a
/// category the cart line does not carry.
///
/// **Empty** — `padding 6 0 18`; the 230×132 stage: glow `180×96 radial
/// rgba(220,233,236,.55)`, shadow `150×14 blur 2`, two `damp 4.6s` dots
/// (`rgba(30,79,92,.18/.14)`), Ægil `side.png 62 @28,b12 aegSkyv 3.4s`
/// (`scaleX(−1)`, ty 0/−2.5, rot 1/−1.5), the trolley `112×86 @78,b10 tomVipp
/// 3.4s` (rot −7/−2, ty 0/−3, origin 70 % 100 %); bubble `max 270; r18 18 18 6;
/// padding 11 14; glass .16→.08; border .24; inset .32; 0 16px 24px −14px
/// rgba(4,18,26,.85); bobleInn .38s cubic-bezier(.25,1.25,.45,1)`, kicker
/// `9px 800 .06em #5CE0B8`, line `PJS 13px 800 −.015em lh1.3`; CTA `r16 ·
/// padding 12 20 · 160deg #F2884E→#E0662C · inset 0 1.5px 0 white .35 · 0 3px
/// 0 rgba(150,60,15,.8) · 0 14px 22px −12px rgba(120,50,10,.9) · PJS 13.5px
/// 800 · chevron 13/3.2 · translateY(3px)` → [KurvTom]. *Deviation:* «Tilbud
/// i kveld» (the seed store's three offers) is not built — the app has no
/// priced-offer read for an empty cart; the section stays hidden.
///
/// **Endre rows** — card `mt 12; r22; padding 4 14; glass`; row `gap 11;
/// padding 9 0; border-bottom white .12`; tile `36 r13 white .12 · border .18`
/// with the mint `17 stroke 2` icon (pin / clock / card); title `12.5px 700`,
/// line `11px white .62`; pill `min-h 38 · 0 12 · 180deg #FFFFFF→#EFF3F4 ·
/// #1B4A57 11.5px 800 −.01em · chevron 11/3.2 · 0 0 0 1px white .95 · 0 1.5px
/// 0 #D2DDE0 · 0 3px 0 rgba(60,90,100,.3) · 0 7px 10px −6px rgba(15,45,55,.55)
/// · translateY(2px)`; pickup: «Se fullt kart» with the map icon `13/2`;
/// «Beskjed til budet» row (delivery): the orange tile `36 r13 160deg #F68450 → #E65A28`, the pill «Legg til /
/// Endre / Ferdig» with the down chevron, and the panel (`grid-template-rows 0fr → 1fr .36s`) → [KurvDorRad]; the
/// «Beskjed til butikken» row with the round 34 chevron key → [KurvButikkRad] (Design 21 Nov, A2).
///
/// **Tips / Beskjed til butikken** — frosted `mt 10; r22; padding 12 14;
/// rgba(255,255,255,.62) blur 26 sat 1.4; border white .9; inset 0 1.5px 0
/// white .95; 0 2px 3px −1px rgba(120,80,40,.14); 0 18px 30px −18px
/// rgba(90,60,30,.5); stigOpp .3s cubic-bezier(.2,.9,.3,1)` → [KurvFrost].
/// Tips: title `13px 800`, four tiles `r12 padding 8 0 12px 800`
/// (`rgba(63,143,95,.18) #2E6B47` on / `#F3EFE7 #57534B` off), line `10.5px
/// 500 #6E6862`. Pickup: chips `padding 8 12 11.5px 800` (`pv/pf/ps`: teal
/// gradient with teal shadows on / white gradient `#1B4A57` with paper
/// shadows off), the input row `r14 padding 4 4 4 12 180deg #F7F5F0→#FFFFFF
/// 46% · inset 0 2px 4px rgba(35,32,29,.14)` with the `34 r12` clear button,
/// «Hentetid» `12.5px 800` + `10.5px 700 #57534B` and the time chips `padding
/// 8 10`, the receipt line `r14 padding 9 11 rgba(63,143,95,.12) 11px 700
/// #2E6B47` with the check → [KurvChip]. *Deviation:* pickup times are the
/// store's slots ([_slots]), not the design's three fixed clock times.
///
/// **SAMMENDRAG** — `mt 12; r22; padding 14 14 12; 180deg #FFFDF8 → #FAF6EC
/// 62% → #F4EFE3; border white .95; inset 0 1.5px 0 white; 0 2px 3px −1px
/// rgba(120,80,40,.14); 0 18px 30px −18px rgba(90,60,30,.5)`; stripe `4px
/// repeating 14px #F26D3D / #1E4F5C .24`; header `9.5px 800 .14em #A0968A` +
/// «n varer»; rows `padding 5 0`: label `12.5px 600 #57534B`, leader `1.5px
/// dotted rgba(35,32,29,.2)`, value `13px 800 #23201D`; free delivery: the
/// struck fee `11.5px 700 #A0968A` + chip `r999 padding 3 9 rgba(63,143,95,.16)
/// 10.5px 800 #2E6B47`; Ægil lines `mt 8 r14 padding 9 11 rgba(30,79,92,.08) ·
/// border rgba(30,79,92,.14)` with `invitation.png 26` and «Angre» `12px 800
/// #1E4F5C`; door card `mt 10 r14 padding 10 11 white .6 · border white .9`:
/// kicker `11px 800 #8C847C`, input `h40 r12 border rgba(35,32,29,.12) 12.5px
/// 600`, Tolk `#23201D white 12px 800 r12 0 12`, the `40×24` toggles
/// (`#2E7E4F` / `rgba(35,32,29,.22)`, thumb 18 at 3/21, `.2s`), «Kode ved
/// levering» `12.5px 800` + line `11px 600 #57534B`; perforation `h13 mt 11
/// mx −14; dashed 2px rgba(35,32,29,.16); holes 16 #EFE8DB`; Å BETALE NÅ `mt
/// 8 r18 padding 13 14 165deg #2A6272 → #1E4F5C 58% → #173E48 · inset 0 1.5px 0
/// white .22 · inset 0 −2px 6px rgba(4,20,28,.4) · 0 12px 20px −12px
/// rgba(15,45,55,.75)`; kicker `9.5px 800 .14em #8FB4C0`, «Totalt» `PJS 15px
/// 800 −.02em #F5F3EF`, total `PJS 32px 800 −.04em lh.9 · 0 2px 6px
/// rgba(4,20,28,.45)` + «kr» `13px 800 #9FC2CC`; lines `11px 700 #CFE3E9`
/// with the check `13/2.8 #6FE0AE` and the kroner sign `13/2.4 #F2C14E` →
/// [KurvRad], [KurvPerforering], [KurvAaBetale], [KurvToggle].
/// *Deviations:* «Premie: gratis levering» (the prototype's prize row) has
/// no source here; the free-delivery chip reads «Gratis» without the
/// threshold (the preview carries no threshold); the points line uses the
/// Points spec rule (1 point per 10 kr) instead of the prototype's 7 % «kr
/// tilbake»; the door chips the prototype's Tolk returns are not shown — Tolk
/// hands the note to Ægil; the gift block (`kGave`, only with a gift in the
/// cart) is not built; the door toggle is local state.
///
/// **Footer** — `mt 12; r20; padding 11 13; rgba(220,233,236,.5) blur 20;
/// border white .85; inset 0 1.5px 0 white .9; 0 14px 26px −16px
/// rgba(30,79,92,.4)`; dot `9 #F2C14E lyktPuls 3s`; `11.5px 600 #173E48
/// lh1.45` → [KurvFot]. *Deviation:* the courier's name is not known before
/// the order, so the second sentence («Ærendet krysser Vågen med Jonas») is
/// left out.
///
/// **Dra for å betale** — `left/right 16; bottom 16; h60; r20; padding 5;
/// 180deg #C94A20 → #E0662C 55% → #F2884E; inset 0 3px 7px rgba(110,35,8,.7);
/// inset 0 −2px 0 white .22; 0 1.5px 0 white .55; 0 16px 28px −14px
/// rgba(120,50,10,.75)`; fill `left/top/bottom 5; w 50+x; r16; 90deg #2E7E8F
/// → #46A3B4; inset .35 / inset −2px 4px rgba(6,30,38,.4)` with the `.45`
/// stripes on `vannRenn 1.1s`; label `14px 800` + three `9×12` arrows on
/// `pilVink 1.6s` (+.18 s, +.36 s); price pill `r10 padding 4 9
/// rgba(110,35,8,.32) · inset 0 1.5px 3px rgba(90,30,5,.55)`, `PJS 15px 800` +
/// «kr» `10.5px 800 #FFE0CC`, hidden past 35 %; knob `50 @5+x · r16 · radial
/// 36% 26% #4F9AAB → #2A6272 40% → #1E4F5C 78% → #143C46 · inset 0 2px 0 white
/// .4 · inset 0 −5px 8px rgba(4,20,28,.5) · 0 0 0 2px white .9 · 0 3px 0 2px
/// #0F2E36 · 0 10px 16px −4px rgba(0,20,30,.75)`, gloss `6/6/3 h16`, chevrons
/// `15 .55` + `17`, `knappHint 4.2s` idle; `spPuls 2.4s` ring `−6 r21 1.5px
/// white .55`; three `betBoble .9s` (+.3, +.6) while dragging; release ≥ 62 %
/// → snap `.5s cubic-bezier(.32,1.35,.45,1)` and pay, else spring back →
/// [KurvBetal]. *Deviation:* the prototype hides its bottom nav while the
/// cart has lines and puts the slider in its place; the app keeps the tab
/// nav and floats the slider above it.
/// True while the Kurv tab holds lines: the shell hides its nav then
/// (`visNav`: not on `kurv` with lines) and the slider takes its place.
final ValueNotifier<bool> kurvSkjulerNav = ValueNotifier(false);

/// Customer Step 7: Ægil's routes for the basket's agent lines (tests swap it).
AegilAppApi Function() kurvAegilApi = AegilAppRepo.new;

class KurvScreen extends StatefulWidget {
  /// Design 21 Nov plan Step 4 (D2): the time Hurtigbestilling's draft asked for («18:30»), picked as the slot on
  /// the next load; null or no matching slot = «Så fort som mulig». Read once.
  static String? hurtigTid;

  /// Dispatch v1 (call-off «Hent selv»): the next Kassen opens in pickup. Read once.
  static bool apneHenting = false;

  /// V1-SW-02: the store page's «Levering 35 min ⌄» (design `apneLevering`): the next Kassen opens «Når vil du ha
  /// det?» once the basket, the quote and the courier gate are in. Read once; an empty basket drops it.
  static bool apneLevering = false;

  /// Dispatch v1.1 (customer guide §5): a toast the next Kassen shows when it opens — «Bestillingen er avbrutt. Du er
  /// ikke belastet.» after «Avbryt bestillingen». Read once.
  static String? apneToast;

  const KurvScreen({super.key, this.embedded = true, this.api, this.customerApi, this.butikkApi});

  final bool embedded;
  final OpsKasseApi? api;
  final OpsCustomerApi? customerApi;
  final OpsButikkApi? butikkApi;

  @override
  State<KurvScreen> createState() => KurvScreenState();
}

class KurvScreenState extends State<KurvScreen> with WidgetsBindingObserver {
  KurvState? _cart;
  /// V1-KAS-10: the first read of the basket failed — [_feilet] shows until a read comes through.
  bool _cartFeilet = false;
  OrderPreviewPojo? _preview;
  // Customer v2 Step 1 (pricing spec §2.4): «Innen 2 timer» chosen, its quote (for the line in the sheet),
  // an address the engine does not cover, and one retry after a re-quote at payment.
  bool _flex = false;

  /// Points plan Step 4 (points spec §6.2 `auto`): use a ready «Gratis levering» premie on this order. Starts from the
  /// ticket's «Bruk på neste bestilling» (`premie_bruk_neste`, on by default); the slip's switch unticks it here.
  bool _brukPremie = prefGetBoolOr(prefPremieBrukNeste, true);

  /// Points plan follow-up (points spec §6.2 kode, P-T15): a ready kode premie from this store, offered as a 0 kr line.
  PrizeClaim? _kodePremie;
  bool _medKodePremie = false;

  /// The premie from the last main preview (`free_delivery_premie`), or null. Kept here: the side preview for the
  /// flexible window prices another fee and must not replace it.
  Map<String, dynamic>? _premieData;
  Map<String, dynamic>? get _premie => _pickup ? null : _premieData;
  FeeQuoteView? _flexQuote;
  bool _outOfCoverage = false;
  int _quoteRetry = 0;
  Timer? _quoteTimer;

  /// Dispatch v1 (CONTRACT §1.1): the gate for courier delivery — the last quote (null, or `commit_mode` null: today's
  /// fixed 30 min), its 60 s refresh while Kassen is open, and one retry after a 409 `QUOTE_CHANGED`.
  DispatchQuote? _gate;
  Timer? _gateTimer;
  int _dspRetry = 0;

  /// v2.1: [_slot] was picked for delivery (not a pickup time still there after the switch).
  bool _slotForLevering = false;

  /// 03 test pass (CUS-A12, decided 2026-11-03): the delivery fee (øre) the customer last saw — on the first load and
  /// after their own changes. A silent refresh (the quote ran out, the app came back) does not move it, so a higher fee
  /// at payment shows «Ny total» first.
  int? _feeSettOre;
  int _linjerSett = -1;
  int get _feeNaaOre => ((_preview?.deliveryCost ?? 0) * 100).round();
  AddressListItem? _address;
  bool _pickup = false;
  KasseSlot? _slot;
  /// 03 test pass (A12 retest): the customer's last choice is kept between Kassen visits (it went back to Vipps).
  int _paymentType = kasseValgtBetaling();
  int _tip = 0;

  /// Onboarding Step 7: tips «Eget beløp» (text as typed, '' = the chips rule).
  final TextEditingController _tipEget = TextEditingController();
  // Design 21 Nov plan Step 2 (A2): the two collapsible rows («Beskjed til budet», «Beskjed til butikken»).
  bool _dorAapen = false;
  bool _butikkAapen = false;
  bool _codeAtDoor = false;
  bool _doorShared = false;
  bool _departing = false;
  final Set<String> _pickupChips = {};

  /// Onboarding Step 7: «Beskjed til butikken» on delivery too — its own
  /// chips and text, apart from the pickup ones (`levValg` / `levBeskjed`).
  final Set<String> _levChips = {};
  final TextEditingController _levNote = TextEditingController();
  final TextEditingController _pickupNote = TextEditingController();
  BergenStoreInfo? _store;

  /// When [_store] was read: Kassen stays up as a tab, and a store can pause or reopen meanwhile (T1 ORD-12).
  DateTime? _storeAt;
  bool _placing = false;
  List<KurvLine> _undone = const [];

  /// «Tilbud i kveld» for the empty basket: the discounted products of the
  /// `hare-swipe` feed (the same deals as Hjem's).
  List<SwipeCardModel> _tilbud = const [];
  // Payments plan Step 3 (payments spec v1.3 §2.1; NEW UI without a design): Bedriftskvittering — a company name and
  // org.nr printed on the receipt. Remembered on the phone for the next order.
  final TextEditingController _firmaNavn = TextEditingController(text: prefGetString('kasse_firma_navn'));
  final TextEditingController _firmaOrg = TextEditingController(text: prefGetString('kasse_firma_org'));
  String get _orgnr => _firmaOrg.text.replaceAll(RegExp(r'\D'), '');
  bool get _harFirma => _orgnr.length == 9;
  final TextEditingController _door = TextEditingController();

  // One instance for the screen: `lastPreviewError` (422 `OUT_OF_COVERAGE`) is read from the api that made the call.
  late final OpsKasseApi _api = widget.api ?? OpsKasseApi();

  /// Bug-10 (TestFlight feedback 2026-11-14, «lagging a lot»): − / + used to wait for the change and then the whole
  /// Kassen (basket, Ægil's lines, the quote, the addresses, the store) before the number moved. Now the number moves at
  /// once; this queue sends it (merged per line) and the quote is read once every change is in.
  late final KurvSync _sync = KurvSync(
    change: (id, q) => _api.changeQuantity(id, q),
    remove: (id) => _api.remove(id),
    onSettled: () {
      if (mounted) _load();
    },
    onFailed: () {
      if (!mounted) return;
      showBergenToast(context, KasseCopy.a1_kasse_kurv_ikke_oppdatert);
      _load();
    },
  );
  OpsCustomerApi get _customer => widget.customerApi ?? OpsCustomerApi();

  final ScrollController _rull = ScrollController();
  late final VoidCallback _faneTopp;
  final GlobalKey _dorKey = GlobalKey();
  final GlobalKey _butikkKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // V3-P11: a tap on the active tab takes this list to the top.
    _faneTopp = FaneTopp.lytt(BergenTab.cart.index, _rull, () => context);
    // Onboarding Step 4: the `gebyr` / `fleks` / `adresse` marks (the fee sheet
    // is their action; the harness opens «Flere valg» with a door note).
    _door.addListener(_dorEndret);
    OnbTips.instance.handlinger['gebyr'] = _openLevering;
    OnbTips.instance.handlinger['kurvFlere'] = _kurvFlere;
    if (!widget.embedded) {
      OnbTips.instance.sett('kurvRute', true);
      OnbRunde.kurvRuterOppe++;
    }
    // Debug harness `betaltKurv` (order id): Betalt out of this slider, as
    // after a card / Google Pay payment — nothing is paid or ordered.
    if (kDebugMode && HjemHarness.betaltKurv != null) {
      Future<void>(() async {
        // Wait for the slider (the cart loads first), at most 12 s.
        for (var i = 0; i < 40 && mounted && _betalRect == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        if (!mounted) return;
        Navigator.of(context).push(
          PageRouteBuilder<void>(
            settings: const RouteSettings(name: '${appRoutePrefix}betalt'),
            opaque: false,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            // Dispatch v1.1 (D9): with `leveringGate` the store is courier_first — «Reservert · N kr».
            pageBuilder: (_, a, b) => KjopBekreftetScreen(orderId: HjemHarness.betaltKurv!, fra: _betalRect, fjernUnder: true, reservert: _reserveres),
          ),
        );
      });
    }
    // V1-KAS-17 · debug harness `gjestArk`: the guest checkout Ark once the cart has loaded (the slider is up, at
    // most 12 s) — once per harness load, shown for a signed-in user too. Nothing is placed.
    if (kDebugMode && HjemHarness.gjestArk) {
      Future<void>(() async {
        for (var i = 0; i < 40 && mounted && _betalRect == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (!mounted || !HjemHarness.gjestArk) return;
        HjemHarness.gjestArk = false;
        await showGuestLoginSheet(context, prompt: GuestLoginPrompt.checkout, force: true);
      });
    }
    WidgetsBinding.instance.addObserver(this);
    BergenFaneBytte.aktiv.addListener(_faneVist);
    if (KurvScreen.apneHenting) {
      KurvScreen.apneHenting = false;
      _pickup = true;
    }
    if (KurvScreen.apneToast case final toast?) {
      KurvScreen.apneToast = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showBergenToast(context, toast);
      });
    }
    _load();
    if (kDebugMode) {
      if (HjemHarness.kurvFlere) _dorAapen = true;
      if (HjemHarness.kurvDor case final t?) _door.text = t;
      if (HjemHarness.kurvButikk) _butikkAapen = true;
      if (HjemHarness.kurvHenting) _pickup = true;
      if (HjemHarness.kurvTipsEget case final t?) {
        _tipEget.text = KasseValg.tipsEget(t);
        _tip = int.tryParse(_tipEget.text) ?? 0;
      }
      if (HjemHarness.kurvArk case final ark?) {
        Future.delayed(const Duration(milliseconds: 2200), () {
          if (!mounted) return;
          if (ark == 'levering') _openLevering();
          if (ark == 'betaling') _openBetaling();
          // Dispatch v1.1 (guide §4): the two pay-time sheets as the server's answers would open them (with
          // `leveringGate`): `opptatt` = 422 DELIVERY_UNAVAILABLE, `nyTid` = 409 QUOTE_CHANGED (the later window).
          if (ark == 'opptatt') unawaited(_leveringOpptatt(null));
          if (ark == 'nyTid') {
            final ny = HjemHarness.gateQuote(DateTime.now(), status: DispatchQuote.later);
            if (ny != null) {
              setState(() => _gate = ny);
              unawaited(_bekreftNyTid(ny));
            }
          }
        });
      }
      if (HjemHarness.kurvTilbake) {
        HjemHarness.kurvTilbake = false;
        Future.delayed(const Duration(milliseconds: 3000), () {
          if (!mounted) return;
          final nav = Navigator.of(context);
          _tilbake();
          Future.delayed(const Duration(milliseconds: 4000), () => nav.maybePop());
        });
      }
      if (HjemHarness.kurvScroll case final y?) {
        Future.delayed(const Duration(milliseconds: 2000), () {
          if (mounted && _rull.hasClients) _rull.jumpTo(y * context.bs);
        });
      }
    }
  }

  Future<void> _lastKodePremie(int storeId) async {
    // An injected Kasse API is a test double: no live points call behind it.
    if (widget.api != null || OpsCustomerApi.authParams() == null || !OpsCustomerApi.networkEnabled) return;
    try {
      final claims = await A3Services.points().claims();
      final k = claims.where((c) => c.status == 'klar' && c.specType == 'kode' && c.storeIds.contains(storeId)).firstOrNull;
      if (mounted && k?.id != _kodePremie?.id) setState(() => _kodePremie = k);
    } catch (_) {}
  }

  @override
  void dispose() {
    _door.removeListener(_dorEndret);
    OnbTips.instance.handlinger.remove('gebyr');
    OnbTips.instance.handlinger.remove('kurvFlere');
    OnbTips.instance.sett('kurvRute', null);
    if (!widget.embedded) OnbRunde.kurvRuterOppe--;
    OnbTips.instance.sett('dor', null);
    OnbTips.instance.sett('dorAapen', null);
    // Not during unmount: listeners may not rebuild while the tree is locked.
    if (widget.embedded) {
      WidgetsBinding.instance.addPostFrameCallback((_) => kurvSkjulerNav.value = false);
    }
    _faneTopp();
    _rull.dispose();
    _quoteTimer?.cancel();
    _gateTimer?.cancel();
    BergenFaneBytte.aktiv.removeListener(_faneVist);
    WidgetsBinding.instance.removeObserver(this);
    _firmaNavn.dispose();
    _firmaOrg.dispose();
    _door.dispose();
    _pickupNote.dispose();
    _levNote.dispose();
    _tipEget.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  /// The shell keeps the tab while another is up: the basket may have
  /// changed elsewhere (a store, Hurtig), so read it again when shown.
  void _faneVist() {
    if (widget.embedded && BergenFaneBytte.aktiv.value == BergenTab.cart.index) _load();
  }

  /// Public so the shell can refresh the tab when it is shown.
  Future<void> reload() => _load();

  Future<void> _load() async {
    // V2-KON-01: Meg › Konto may have changed the method while this tab sat alive.
    if (kasseValgtBetaling() != _paymentType) setState(() => _paymentType = kasseValgtBetaling());
    var cart = await _api.cart();
    // Bug-10: a − / + still on its way — the screen's numbers win until the queue settles (it loads again then).
    if (_sync.busy) return;
    // V1-KAS-10: a failed read is not an empty basket — keep the basket and the nav's count; with nothing shown yet,
    // a «Prøv igjen» card instead of «Kurven er tom».
    if (_api.lastCartFeilet) {
      if (!mounted) return;
      if (_cart == null || _cartFeilet) {
        setState(() => _cartFeilet = true);
      } else {
        showBergenToast(context, BergenRoutes.provIgjen);
      }
      return;
    }
    if (_cartFeilet) setState(() => _cartFeilet = false);
    if (!cart.isEmpty && OpsCustomerApi.networkEnabled) {
      // Customer Step 7: the lines Ægil merged at level 3 (`agent/me/cart/agent-lines`).
      final agent = await kurvAegilApi().agentLines();
      if (agent.isNotEmpty) cart = cart.medAegilLinjer({for (final l in agent) l.lineId});
    }
    if (!mounted) return;
    setState(() => _cart = cart);
    if (KurvScreen.hurtigTid case final t?) {
      KurvScreen.hurtigTid = null;
      final slots = _slots;
      setState(() {
        _pickup = false;
        _slot = slots.where((s) => s.label == t).firstOrNull ?? slots.first;
      });
    }
    if (widget.embedded) kurvSkjulerNav.value = !cart.isEmpty;
    // The nav's count follows the basket the API returned.
    prefSetInt(prefCartCount, cart.lines.length);
    BergenCart.syncBadge(context, cart.lines.length);
    if (cart.isEmpty) {
      KurvScreen.apneLevering = false;
      if (_tilbud.isEmpty) _loadTilbud();
      return;
    }
    final savedId = prefGetInt(prefNewDeliveryAddressId);
    // T1 (2026-11-23): the saved address shows as soon as the list is in — it used to wait for the quote as well, so
    // a slow `order-preview` left the row on «Velg adresse» meanwhile.
    final addressesF = _api.addresses().then((addresses) {
      if (mounted && _address == null) {
        setState(() => _address = addresses.where((a) => a.addressId == savedId).firstOrNull ?? addresses.firstOrNull);
      }
      return addresses;
    });
    final results = await Future.wait([_api.preview(flex: _flex, useFreeDelivery: _brukPremie), addressesF]);
    if (!mounted) return;
    unawaited(_lastKodePremie(cart.storeId));
    setState(() {
      _preview = results[0] as OrderPreviewPojo?;
      _premieData = _api.lastFreeDeliveryPremie;
      _outOfCoverage = _api.lastPreviewError == 'OUT_OF_COVERAGE';
    });
    _meldKurv();
    // Dispatch v1: the gate on every load (the basket or the address may have changed).
    final gate = _hentGate();
    unawaited(gate);
    if (_feeSettOre == null || cart.lines.length != _linjerSett) {
      _feeSettOre = _feeNaaOre;
      _linjerSett = cart.lines.length;
    }
    _afterQuote();
    // T1 ORD-12: read again for another store, or when the last read is 30 s old — Kassen stays up as a tab, and the
    // store may have paused («Travelmodus») or reopened since; not on every − / + in between.
    final at = _storeAt;
    if (_store?.id != cart.storeId || at == null || DateTime.now().difference(at) > const Duration(seconds: 30)) {
      final store = await (widget.butikkApi ?? OpsButikkApi()).store(cart.storeId);
      if (mounted && store != null) {
        setState(() {
          _store = store;
          _storeAt = DateTime.now();
        });
      }
      if (kDebugMode && HjemHarness.kurvKart && mounted && store != null) {
        HjemHarness.kurvKart = false;
        WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? visHentKart(context, store: store) : null);
      }
    }
    if (KurvScreen.apneLevering) {
      KurvScreen.apneLevering = false;
      await gate;
      if (mounted) unawaited(_openLevering());
    }
  }

  Future<void> _loadTilbud() async {
    if (!OpsCustomerApi.networkEnabled) return;
    try {
      final pos = prefGetLatLng();
      final json = await SwipeAerendRepo().callHareSwipeApi(pos.latitude, pos.longitude);
      final list = HareSwipeListPojo.fromJson(json).swipeList;
      final deals = [
        for (final p in list)
          if (p.originalAmount > p.amount && p.amount > 0) p,
      ].take(3).toList();
      if (mounted) setState(() => _tilbud = deals);
    } catch (_) {
      // No deals: the section stays hidden.
    }
  }

  // ── slots (Levering sheet) ─────────────────────────────────────────────

  /// The store's own open flag (worked out on the server in the store's
  /// time zone); the API refuses a checkout while it is closed.
  bool get _stengt => _store != null && !_store!.open;

  /// The «Stengt nå» slot's line: «Åpner igjen HH:MM» for a paused store (T1 ORD-12), else when the hours open it.
  String get _stengtLine => (_store?.paused ?? false) ? KasseCopy.a1_kasse_apner_igjen(_store!.reopensAt) : KasseCopy.a1_kasse_stengt_line(_aapner);

  /// «12:30» from the API's opening time («12:30 PM», «12:30:00»).
  String? get _aapner {
    final t = _store?.openTime;
    final m = t == null ? null : RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(t.trim());
    return m == null ? null : '${m.group(1)!.padLeft(2, '0')}:${m.group(2)}';
  }

  // ── Dispatch v1: the gate (courier before kitchen) ─────────────────────

  /// The gate is on for this store and address (`commit_mode = courier_first`); off, Kassen is as before.
  bool get _courierFirst => _gate?.isCourierFirst == true && _gate!.courierDelivered;

  /// Courier delivery is chosen and the gate decides its time (Dispatch v1.1: asked of [BudForKjokken], DP-3).
  bool get _gateLevering => BudForKjokken.portenGjelder(henting: _pickup, quote: _gate);

  /// Partner Self-Delivery v2.1 §9: the quote names who delivers (the store's flag is on), so it decides the times of a
  /// delivery in both orders of things — with or without the gate.
  bool get _aktorKjent => !_pickup && _gate?.hasActor == true;

  /// The delivery's times come from the quote ([_slotsFor]); else today's fixed ones.
  bool get _tidFraQuote => _gateLevering || _aktorKjent;

  /// The store delivers the chosen time: now by its answer now, a time later today by its default (SD14).
  bool get _egenLevering => _aktorKjent && (_valgtSlot.at == null ? _gate!.isOwn : _gate!.scheduledOwn);

  /// The store delivers, and as soon as possible: its window is promised, so the pay call names the quote (§9).
  bool get _egenSnarest => _egenLevering && _valgtSlot.at == null;

  /// The store that delivers, as the texts name it; null = an Ærend courier.
  String? get _egenNavn => _egenLevering ? _butikkNavn : null;
  String get _butikkNavn => (_store?.name ?? '').ifEmpty((_preview?.storeName ?? '').ifEmpty(KasseCopy.egen_butikken));

  /// The quote the pay call and Vipps' start name (CONTRACT §1.2; v2.1 §9: an own delivery's too).
  int? get _quoteTilBetaling => _gateLevering || _egenSnarest ? _gate?.quoteId : null;

  /// Dispatch v1.1 (DP-3, customer guide §1): this order finds a courier before the kitchen — courier delivery, «Så
  /// fort som mulig», the store courier_first. Only then do the pay-time sheets open and the closed gate lock the
  /// slider.
  bool get _budForKjokken => BudForKjokken.iKassen(henting: _pickup, slotId: _valgtSlot.id, quote: _gate);

  /// Closed while «Så fort som mulig» is the choice: the slider reads «Ingen ledige bud akkurat nå», dimmed and locked.
  bool get _betalingLaast => _budForKjokken && _gateStengt;

  /// D9: the payment will be reserved (authorised), not charged at once — the server's rule, see [BudForKjokken].
  bool get _reserveres {
    final cart = _cart;
    return cart != null && BudForKjokken.reserveres(quote: _gate, total: _total(cart));
  }
  bool get _gateStengt => _gate?.isClosed == true;
  bool get _gateSenere => _gate?.isLater == true;

  /// «Hent selv» where the store has pickup (Annex A.2); unknown store: shown.
  bool get _hentMulig => _store?.pickupPossible ?? true;

  /// The quote for the basket's store and the chosen address (CONTRACT §1.1): on load, on an address or basket
  /// change, and every 60 s while Kassen is open with courier delivery. No answer or `commit_mode` null keeps
  /// today's behaviour.
  Future<void> _hentGate() async {
    final cart = _cart;
    if (cart == null || cart.isEmpty) return;
    DispatchQuote? q;
    if (kDebugMode && HjemHarness.leveringGate != null) {
      q = HjemHarness.gateQuote(DateTime.now());
    } else {
      final a = _address;
      q = await _api.dispatchQuote(
        storeId: cart.storeId,
        addressId: a?.addressId,
        lat: a == null ? null : double.tryParse(a.lat),
        lng: a == null ? null : double.tryParse(a.long),
      );
    }
    if (!mounted) return;
    setState(() => _gate = q);
    _meldKurv();
    // v2.1: who delivers can change while Kassen is open («Levering nå»), in a store-first store too.
    if (q != null && (q.isCourierFirst || q.hasActor)) {
      _gateTimer ??= Timer.periodic(const Duration(seconds: 60), (_) {
        if (!mounted || _placing || _pickup) return;
        // The Kurv tab stays up behind the others: only while it is the one shown.
        if (widget.embedded && BergenFaneBytte.aktiv.value != BergenTab.cart.index) return;
        _hentGate();
      });
    } else {
      _gateTimer?.cancel();
      _gateTimer = null;
    }
  }

  void _tilHenting() {
    if (!mounted) return;
    setState(() => _pickup = true);
  }

  /// The mode switch; back on delivery the gate is read again. Dispatch v1.1: delivery stays selectable while the gate
  /// is closed (the design locks the slider instead, guide §3).
  void _settModus(bool m) {
    final byttet = m != _pickup;
    setState(() => _pickup = m);
    if (byttet && !m) unawaited(_hentGate());
  }

  /// Delivery the gate has closed (Annex A.2: «never a choice that fails when the customer pays»): the line and
  /// «Hent selv».
  Future<void> _stengtArk() async {
    await showBergenArk<void>(
      context,
      title: KasseCopy.dsp_stengt_tittel(_gate),
      subtitle: KasseCopy.dsp_stengt_linje(_gate),
      // Quote reasons (2026-12-10): a closed store has no «Hent selv» either.
      primary: _hentMulig && !(_gate?.storeIsReason ?? false)
          ? BergenArkAction(
              label: KasseCopy.dsp_hent_selv,
              onTap: () {
                Navigator.of(context).pop();
                _tilHenting();
              },
            )
          : null,
    );
  }

  /// 409 `QUOTE_CHANGED` (CONTRACT §1.2; guide §4): the sheet «Tiden er oppdatert» with «Hos deg {vindu}» on its own
  /// line · «Avbryt» / «Bekreft». The new quote is Kassen's either way (delivery becomes Later); «Bekreft» pays on.
  Future<bool> _bekreftNyTid(DispatchQuote ny) async {
    final ok = await showBergenArk<bool>(
      context,
      title: KasseCopy.dsp_tid_oppdatert,
      subtitle: KasseCopy.dsp_hos_deg(ny.vindu ?? ''),
      primary: BergenArkAction(label: KasseCopy.dsp_bekreft, onTap: () => Navigator.of(context).pop(true)),
      secondary: BergenArkAction(label: KasseCopy.dsp_avbryt, onTap: () => Navigator.of(context).pop(false)),
    );
    return ok == true;
  }

  /// 422 `DELIVERY_UNAVAILABLE` (at pay or at Vipps' start): nothing was charged; delivery goes to the closed state.
  /// For «Så fort som mulig» (guide §4) the sheet «Ingen ledige bud akkurat nå» opens — «Lukk» stays in Kassen,
  /// «Hent selv» switches to pickup; for any other time v1's toast.
  Future<void> _leveringOpptatt(DispatchQuote? quote) async {
    final ark = _budForKjokken || _egenSnarest;
    AeHaptikk.feil();
    setState(() {
      _gate = quote != null && quote.isClosed ? quote : const DispatchQuote(commitMode: DispatchQuote.courierFirst, status: DispatchQuote.closed);
    });
    if (!ark) {
      showBergenToast(context, KasseCopy.dsp_unavailable);
      return;
    }
    await showBergenArk<void>(
      context,
      title: KasseCopy.dsp_stengt_tittel(_gate),
      subtitle: KasseCopy.dsp_utilgjengelig(_gate),
      primary: _hentMulig && !(_gate?.storeIsReason ?? false)
          ? BergenArkAction(
              label: KasseCopy.dsp_hent_selv,
              onTap: () {
                Navigator.of(context).pop();
                _tilHenting();
              },
            )
          : null,
      secondary: BergenArkAction(label: KasseCopy.dsp_lukk, onTap: () => Navigator.of(context).pop()),
    );
  }

  /// The slot Kassen uses: with the gate on for delivery «Så fort som mulig», the flex window and the scheduled slots
  /// the server can sell (v3 Step 9; none = UD3) are offered, so a slot picked before that is gone falls back to the
  /// first.
  KasseSlot get _valgtSlot {
    final slots = _slots;
    if (!_tidFraQuote) return _slot ?? slots.first;
    // «Til middag» / «Utpå kvelden» follow the clock: the time the customer chose stays the time they get.
    if (_slot case final v? when v.at != null && !v.id.startsWith('dsp:') && slots.any((x) => x.id == v.id)) {
      return KasseSlot(id: v.id, label: v.label, line: v.id == 'slot1' ? _middagLinje(v.label) : v.line, at: v.at);
    }
    return slots.where((x) => x.id == _slot?.id).firstOrNull ?? slots.first;
  }

  /// [_slots] for one mode: with the gate on, courier delivery has «Så fort som mulig» with the quote's window («Hos
  /// deg 18:12–18:22», or the closed line), the flex window and — v3 Step 9 (D37, guide §9) — today's scheduled slots
  /// the quote says can be sold («18:30» · «Hos deg 18:30–19:00»); pickup keeps every slot.
  List<KasseSlot> _slotsFor({required bool pickup}) {
    final g = _gate;
    if (pickup || g == null || _stengt) return _slots0;
    if (g.hasActor) return _slotsAktor(g);
    if (!g.isCourierFirst || (!g.isClosed && !g.hasWindow)) return _slots0;
    return _slotsPort(g);
  }

  /// Partner Self-Delivery v2.1 §9: «Så fort som mulig» of the one who delivers now (the store's window or the
  /// courier's), then the times for later of the one who delivers those — today's times for the store and in a
  /// store-first store, the slots that can be sold for the couriers of a courier-first store.
  List<KasseSlot> _slotsAktor(DispatchQuote g) {
    final faste = _slots0;
    final KasseSlot naa;
    if (g.isClosed) {
      naa = g.outsideRadius
          ? KasseSlot(id: 'asap', label: KasseCopy.a1_kasse_utenfor, line: KasseCopy.a1_kasse_utenfor_line)
          : KasseSlot(id: 'asap', label: KasseCopy.dsp_stengt_tittel(g), line: KasseCopy.dsp_stengt_linje(g));
    } else {
      naa = g.hasWindow ? KasseSlot(id: 'asap', label: KasseCopy.a1_kasse_tid_asap, line: KasseCopy.dsp_hos_deg(g.vindu!)) : faste.first;
    }
    if (g.outsideRadius) return [naa];
    final port = g.isCourierFirst && !g.scheduledOwn ? _slotsPort(g) : null;
    return [
      naa,
      for (final x in port ?? faste)
        if (x.id != 'asap' && !(x.id == 'flex' && g.isClosed)) x.id == 'slot1' ? KasseSlot(id: x.id, label: x.label, line: _middagLinje(x.label), at: x.at) : x,
    ];
  }

  /// The line of «Til middag»: the courier waits, or the store makes the food for that time.
  /// The quote's answer, not [_aktorKjent]: the sheet builds its delivery list while Kassen is on «Henting» too.
  String _middagLinje(String kl) => _gate?.hasActor == true && _gate!.scheduledOwn ? KasseCopy.egen_middag_line(kl) : KasseCopy.a1_kasse_lev_middag_line;

  /// The gate's own times (courier-first, an Ærend courier).
  List<KasseSlot> _slotsPort(DispatchQuote g) {
    final now = DateTime.now();
    String hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return [
      KasseSlot(
        id: 'asap',
        label: g.isClosed ? KasseCopy.dsp_stengt_tittel(g) : KasseCopy.a1_kasse_tid_asap,
        // Dispatch v1.1: the prototype's closed line «Velg et senere tidspunkt, eller hent selv.» is not used — the
        // server's gate refuses every courier delivery of the store while closed (flex too; scheduled is v3, D6/D37),
        // so v1's «Prøv igjen om litt, eller hent selv.» stays (see the step report).
        line: g.isClosed ? KasseCopy.dsp_stengt_linje(g) : KasseCopy.dsp_hos_deg(g.vindu ?? ''),
      ),
      if (ClientFlags.on('pricing.flex_window') && !g.isClosed)
        KasseSlot(
          id: 'flex',
          label: languages.flex_window_short,
          line: languages.flex_window_line(
            feeAmount((_flex ? _preview?.feeQuote : _flexQuote)?.lines.where((l) => l.key == 'flex').firstOrNull?.amountOre ?? 0),
            hhmm(now.add(const Duration(hours: 2))),
          ),
        ),
      for (final sl in _planlagte(g))
        KasseSlot(
          id: sl.id,
          label: DispatchTid.klokke(sl.from),
          line: KasseCopy.dsp_hos_deg(DispatchTid.vindu(sl.from, sl.to)),
          // Oslo's clock fields: `schedule_date_time` is the slot's Oslo time, as the server reads it.
          at: DispatchTid.oslo(sl.from),
        ),
    ];
  }

  /// v3 Step 9 (D37): the quote's sellable slots on today's Oslo date (the design's «18:30» / «19:30»; the server sells
  /// further ahead, but the sheet has no words for another day yet).
  List<DispatchSlot> _planlagte(DispatchQuote g) {
    final idag = DispatchTid.oslo(DateTime.now());
    return [
      for (final sl in g.scheduledSlots ?? const <DispatchSlot>[])
        if (DispatchTid.oslo(sl.from) case final o when o.year == idag.year && o.month == idag.month && o.day == idag.day) sl,
    ];
  }

  List<KasseSlot> get _slots => _tidFraQuote ? _slotsFor(pickup: false) : _slots0;

  /// Today's slots (the fixed 30 min) — the fallback whenever the gate is off, and pickup's times.
  List<KasseSlot> get _slots0 {
    final now = DateTime.now();
    final eta = _preview == null ? 30 : 30;
    final asapEnd = now.add(Duration(minutes: eta + 5));
    String hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    DateTime nextHalf(DateTime from) {
      final m = from.minute < 30 ? 30 : 60;
      return DateTime(from.year, from.month, from.day, from.hour, 0).add(Duration(minutes: m));
    }

    final first = nextHalf(now.add(Duration(minutes: eta)));
    final second = first.add(const Duration(hours: 1));
    return [
      KasseSlot(
        id: 'asap',
        label: _stengt ? KasseCopy.a1_kasse_stengt : KasseCopy.a1_kasse_tid_asap,
        line: _stengt
            ? _stengtLine
            : KasseCopy.a1_kasse_tid_innen(hhmm(asapEnd), eta - 5, eta + 5),
      ),
      KasseSlot(id: 'slot1', label: hhmm(first), line: KasseCopy.a1_kasse_lev_middag_line, at: first),
      KasseSlot(id: 'slot2', label: hhmm(second), line: KasseCopy.a1_kasse_lev_kveld_line, at: second),
      // Customer v2 Step 1 (D2-3): «Innen 2 timer» — default off, the discount from the engine's flex quote.
      if (_flexOn && !_stengt)
        KasseSlot(
          id: 'flex',
          label: languages.flex_window_short,
          line: languages.flex_window_line(
            feeAmount((_flex ? _preview?.feeQuote : _flexQuote)?.lines.where((l) => l.key == 'flex').firstOrNull?.amountOre ?? 0),
            hhmm(now.add(const Duration(hours: 2))),
          ),
        ),
    ];
  }

  // ── actions ────────────────────────────────────────────────────────────

  Future<void> _changeQty(KurvLine l, int delta) async {
    final cart = _cart;
    final q = (cart?.lines.where((x) => x.cartId == l.cartId).firstOrNull?.quantity ?? l.quantity) + delta;
    if (q <= 0 || cart == null) {
      await _remove(l);
      return;
    }
    setState(() => _cart = KurvState(lines: KurvSync.apply(cart.lines, l.cartId, q), storeId: cart.storeId, serviceCategoryId: cart.serviceCategoryId, count: cart.count));
    _sync.set(l.cartId, q);
    // Insights v1.0 (spec §3.4): − / + in the basket.
    Insights.i.track(delta > 0 ? 'cart.item_added' : 'cart.item_removed', <String, Object?>{'quantity': delta.abs(), 'cart_total': _cart?.subtotal}, null, cart.storeId, l.productId);
  }

  Future<void> _remove(KurvLine l) async {
    if (await _api.remove(l.cartId)) {
      Insights.i.track('cart.item_removed', <String, Object?>{'quantity': l.quantity}, null, l.storeId, l.productId);
      prefSetInt(prefCartCount, (prefGetInt(prefCartCount) - 1).clamp(0, 999));
      if (mounted) BergenCart.syncBadge(context);
      await _load();
    }
  }

  Future<void> _undoAegil() async {
    final lines = _cart?.aegilLines ?? const [];
    for (final l in lines) {
      // Customer Step 7: through Ægil's own undo (the receipt closes too); the plain remove as before otherwise.
      if (!OpsCustomerApi.networkEnabled || !await kurvAegilApi().undoLine(l.cartId)) await _api.remove(l.cartId);
    }
    if (!mounted) return;
    setState(() => _undone = lines);
    showBergenToast(context, KasseCopy.a1_kasse_angret);
    await _load();
  }

  /// «Endre» on the address: the same «Hvor skal ærendet?» sheet as Hjem's
  /// (Step 3), on a short-lived Hjem bloc; the choice comes back through
  /// `prefNewDeliveryAddressId`.
  Future<void> _openAddress() async {
    if (!await showGuestLoginSheet(context, prompt: GuestLoginPrompt.address)) return;
    if (!mounted) return;
    final bloc = HomeBloc(context, this, false);
    try {
      await visAdresseArk(context, BergenAdrKilde(bloc));
    } finally {
      bloc.dispose();
    }
    if (!mounted) return;
    // The Ægil tip «Du kan endre adresse og leveringstid …» has done its job.
    aegilGuideFerdig(const [kAeTipKurvEndre]);
    final addresses = await _api.addresses();
    final id = prefGetInt(prefNewDeliveryAddressId);
    if (!mounted) return;
    setState(() {
      _address = addresses.where((a) => a.addressId == id).firstOrNull ?? _address;
    });
    // Dispatch v1: a new address, a new gate.
    unawaited(_hentGate());
    await _requote(sett: true);
  }

  /// Customer v2 Step 1: the fee again for the address and the window (pricing spec §11 — «Address changed
  /// after quote: re-quote; if the fee rises the customer confirms»; Kassen shows the new fee before paying).
  Future<void> _requote({bool sett = false}) async {
    final preview = await _api.preview(flex: _flex, useFreeDelivery: _brukPremie);
    if (!mounted) return;
    setState(() {
      _preview = preview ?? _preview;
      if (preview != null) _premieData = _api.lastFreeDeliveryPremie;
      _outOfCoverage = _api.lastPreviewError == 'OUT_OF_COVERAGE';
    });
    // [sett]: the customer changed the address or the window and sees the new fee now.
    if (sett) _feeSettOre = _feeNaaOre;
    _afterQuote();
  }

  /// The flex line for the Levering sheet (its own quote, so the discount is the engine's) and a silent refresh
  /// when the quote's time runs out while Kassen is open.
  /// Points plan Step 1: the order's «+N poeng» as the server computes it (`POST points/preview`: goods only,
  /// excluded categories out, the new-store bonus) — null until it answers, and then the line is hidden.
  int? _poengServer;
  String? _poengFor;

  Future<void> _hentPoeng() async {
    final cart = _cart;
    if (cart == null || cart.lines.isEmpty || !OpsCustomerApi.networkEnabled) return;
    final lines = [for (final l in cart.lines) {'product_id': l.productId, 'qty': l.quantity}];
    final key = '${cart.storeId}:${lines.map((l) => '${l['product_id']}x${l['qty']}').join(',')}';
    if (key == _poengFor) return;
    _poengFor = key;
    final n = await _customer.pointsPreview(storeId: cart.storeId, lines: lines);
    if (mounted && key == _poengFor) setState(() => _poengServer = n);
  }

  void _afterQuote() {
    _hentPoeng();
    _quoteTimer?.cancel();
    final exp = _preview?.feeQuote?.expiresAt;
    if (exp != null) {
      final wait = exp.difference(DateTime.now()) + const Duration(seconds: 1);
      _quoteTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
        if (mounted && !_placing) _requote();
      });
    }
    if (_flexOn && !_flex && _preview?.feeQuote != null) {
      _api.preview(flex: true, useFreeDelivery: _brukPremie).then((p) {
        if (mounted) setState(() => _flexQuote = p?.feeQuote);
      });
    }
  }

  /// 03 test pass (CUS-B11): «Del dørnotatet med budene dine» saves the door profile on the server
  /// (`me/door-profile`: the consent and this address's door line); off removes it. The toast only says it once the
  /// server has it; a failure puts the switch back.
  Future<void> _delDorProfil() async {
    final paa = !_doorShared;
    setState(() => _doorShared = paa);
    final linje = _door.text.trim();
    final ok = await CusApi().dorProfil(samtykke: paa, adresseId: _address?.addressId, dorLinje: paa && linje.isNotEmpty ? linje : null);
    if (!mounted) return;
    if (!ok) {
      setState(() => _doorShared = !paa);
      showBergenToast(context, BergenRoutes.ikkeSendt);
      return;
    }
    showBergenToast(context, paa ? KasseCopy.dor_delt(_egenLevering) : KasseCopy.dor_ikke_delt(_egenLevering));
  }

  bool get _flexOn => ClientFlags.on('pricing.flex_window') && !_pickup;

  void _dorEndret() => OnbTips.instance.sett('dor', _door.text);

  /// The harness's `onbTips: adresse` and the tip's own action: the door row open (empty, so the coach mark shows).
  void _kurvFlere() {
    if (!mounted) return;
    _settDorAapen(true);
  }

  /// Design 21 Nov (A2): the door row's state also feeds the coach mark, which shows only while the row is open and
  /// empty («Skriv hvordan budet finner frem …»).
  void _settDorAapen(bool v) {
    setState(() => _dorAapen = v);
    OnbTips.instance.sett('dorAapen', v);
    if (v) _naarApnet(_dorKey);
  }

  /// After a row's fold (`AeKollaps`, 360 ms) has opened — at once with reduced motion — keep it clear of the slider.
  void _naarApnet(GlobalKey key) {
    final d = BergenTokens.motion(context, const Duration(milliseconds: 400));
    void maal() {
      // Measured on a fresh frame, so the layout is the opened one.
      WidgetsBinding.instance.addPostFrameCallback((_) => _visApnetRad(key));
      WidgetsBinding.instance.scheduleFrame();
    }
    d == Duration.zero ? maal() : Future.delayed(d, () => mounted ? maal() : null);
  }

  /// V1-KAS-02: the opened door field can land under the pay slider (the design's shorter screen keeps it above the
  /// dock) — then nothing seemed to happen. Scroll it up just clear of the slider. V1-KAS-03: the store-note row too.
  void _visApnetRad(GlobalKey key) {
    if (!mounted || !_rull.hasClients) return;
    final rad = key.currentContext?.findRenderObject();
    final betal = _betalKey.currentContext?.findRenderObject();
    if (rad is! RenderBox || betal is! RenderBox || !rad.attached || !betal.attached) return;
    final radBunn = rad.localToGlobal(Offset(0, rad.size.height)).dy;
    final betalTopp = betal.localToGlobal(Offset.zero).dy;
    final mangler = radBunn + 12 * context.bs - betalTopp;
    if (mangler <= 0) return;
    final p = _rull.position;
    final til = (p.pixels + mangler).clamp(p.minScrollExtent, p.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _rull.jumpTo(til);
    } else {
      _rull.animateTo(til, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  /// Enter, «Ferdig» or «Lagre» on the door row: trim, close, say it (`kDorLagre`).
  void _lagreDor() {
    FocusManager.instance.primaryFocus?.unfocus();
    final tx = _door.text.trim();
    if (tx != _door.text) _door.text = tx;
    _settDorAapen(false);
    showBergenToast(context, tx.isNotEmpty ? KasseCopy.dor_lagret(_egenLevering) : KasseCopy.dor_ingen(_egenLevering));
  }

  /// Enter or the chevron on the store row: trim, close, say it (`hentLagre`).
  void _lagreButikk(String butikk) {
    FocusManager.instance.primaryFocus?.unfocus();
    final ctrl = _pickup ? _pickupNote : _levNote;
    final tx = ctrl.text.trim();
    if (tx != ctrl.text) ctrl.text = tx;
    setState(() => _butikkAapen = false);
    showBergenToast(context, tx.isNotEmpty ? KasseCopy.a1_kasse_bk_lagret(butikk) : KasseCopy.a1_kasse_bk_ingen);
  }

  /// Review K4: the scheduled slot the customer chose is gone — v1's toast, the choice cleared and the time sheet again.
  Future<void> _tidBorte() async {
    AeHaptikk.feil();
    showBergenToast(context, KasseCopy.dsp_unavailable);
    setState(() => _slot = null);
    await _openLevering();
  }

  Future<void> _openLevering() async {
    // Dispatch v1: with the gate on, delivery offers «Så fort som mulig» (the quote's window) and the flex window
    // only, pickup every time; the busy or the closed line stands at the top of the sheet.
    final gate = _courierFirst;
    final g = _gate;
    final fraQuote = gate || g?.hasActor == true;
    final chosen = await showLeveringSheet(
      context,
      slots: fraQuote ? _slotsFor(pickup: false) : _slots,
      hentSlots: fraQuote ? _slots0 : null,
      selected: _valgtSlot,
      pickup: _pickup,
      onModeChanged: _settModus,
      // Dispatch v1.1 (guide §3): later — the busy line; closed — «Så fort som mulig» leaves the sheet and its
      // sub-line reads «Ingen ledige bud akkurat nå.» (Levering stays selectable).
      leveringMerknad: gate && _gateSenere ? KasseCopy.dsp_busy : null,
      leveringStengt: gate && _gateStengt,
      stengtLinje: gate && _gateStengt ? KasseCopy.dsp_stengt_linje(_gate, ark: true) : null,
      leveringLinje: g?.hasActor == true
          ? (valgt) => (valgt?.at == null ? g!.isOwn : g!.scheduledOwn)
                ? (g.outsideRadius ? KasseCopy.a1_kasse_utenfor_line : KasseCopy.egen_lev_sub(_butikkNavn))
                : null
          : null,
    );
    if (chosen != null && mounted) {
      _slotForLevering = !_pickup;
      aegilGuideFerdig(const [kAeTipKurvEndre]);
      final flex = chosen.id == 'flex';
      setState(() => _slot = chosen);
      if (flex != _flex) {
        setState(() => _flex = flex);
        await _requote(sett: true);
      }
    }
  }

  /// «Ny total {kr}» (pricing spec §11): the fee rose after the quote ran out; nothing is charged before this.
  Future<bool> _bekreftNyTotal(int beforeOre, FeeQuoteView fresh, KurvState cart) async {
    final total = KasseCopy.kr(_total(cart));
    final ok = await showBergenArk<bool>(
      context,
      title: languages.fee_requote_title(total),
      subtitle: languages.fee_requote_line(KasseCopy.kr(beforeOre / 100), KasseCopy.kr(fresh.totalKr)),
      primary: BergenArkAction(label: languages.fee_requote_confirm(total), onTap: () => Navigator.of(context).pop(true)),
      secondary: BergenArkAction(label: languages.cancel, onTap: () => Navigator.of(context).pop(false)),
    );
    return ok == true;
  }

  /// The engine has no zone for the address (422 `OUT_OF_COVERAGE`): pickup, or the waitlist.
  Future<void> _utenforDekning() async {
    final a = _address;
    await showBergenArk<void>(
      context,
      title: languages.fee_out_of_coverage_title,
      subtitle: languages.fee_out_of_coverage_line,
      primary: BergenArkAction(label: KasseCopy.a1_kasse_velg_henting, onTap: () {
        Navigator.of(context).pop();
        setState(() => _pickup = true);
      }),
      secondary: a == null
          ? null
          : BergenArkAction(
              label: languages.fee_out_of_coverage_waitlist,
              onTap: () async {
                Navigator.of(context).pop();
                final lat = double.tryParse(a.lat), lng = double.tryParse(a.long);
                if (lat != null && lng != null) await _customer.waitlist(lat, lng, address: a.address);
                if (mounted) showBergenToast(context, languages.fee_out_of_coverage_on_list);
              },
            ),
    );
  }

  Future<void> _openBetaling() async {
    final chosen = await showBetalingSheet(context, selected: _paymentType);
    if (chosen != null && mounted) {
      setState(() => _paymentType = chosen);
      prefSetInt(kPrefBetaling, chosen);
      Insights.i.track('payment.method_chosen', <String, Object?>{'method': _insightsMetode(chosen)});
    }
  }

  /// `tilButikk`: back to the basket's store; an empty basket goes to Hjem.
  /// From the Kurv tab the shell turns to Hjem underneath first: the store's
  /// back goes to Hjem (`tilHjem` in the prototype), not into Kassen again —
  /// popping the store onto the Kurv tab made Kassen ⇄ store a loop.
  void _tilButikk() {
    final cart = _cart;
    if (cart != null && !cart.isEmpty) {
      if (widget.embedded) context.findAncestorStateOfType<HomeMainV1State>()?.switchToTab(BergenTab.home.index);
      BergenRoutes.push(context, '/bergen/butikk/${cart.storeId}', arguments: {'name': _preview?.storeName ?? ''});
      return;
    }
    if (!widget.embedded) {
      Navigator.of(context).maybePop();
      return;
    }
    context.findAncestorStateOfType<HomeMainV1State>()?.switchToTab(0);
  }

  /// The back key. A pushed Kassen (from the store's «Til kassen», a push,
  /// …) goes back where it came from; pushing the store here instead made
  /// store ⇄ Kassen a loop with Hjem out of reach. The cart tab has nothing
  /// below it, so it still opens the basket's store.
  void _tilbake() {
    final nav = Navigator.of(context);
    if (!widget.embedded && nav.canPop()) {
      nav.pop();
      return;
    }
    _tilButikk();
  }

  String get _fullNote {
    final parts = <String>[
      // Design 21 Nov (A2): the one courier note (the chips and the text, « · » between) — delivery only.
      if (!_pickup && _door.text.trim().isNotEmpty) _door.text.trim(),
      if (_pickup && _pickupChips.isNotEmpty) _pickupChips.join(' · '),
      if (_pickup && _pickupNote.text.trim().isNotEmpty) _pickupNote.text.trim(),
      // Onboarding Step 7 (D8): the store note travels on delivery orders too.
      if (!_pickup && KasseValg.notat(_levChips, _levNote.text).isNotEmpty) KasseValg.notat(_levChips, _levNote.text),
    ];
    return parts.join(' · ');
  }

  /// True when the order went through (Vipps opened / the card checkout
  /// opened); false sends the slider back.
  /// The slider: Betalt grows out of it (`betOvergang`, `data-betspor`).
  final GlobalKey _betalKey = GlobalKey();

  Rect? get _betalRect {
    final box = _betalKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  // ── Insights v1.0 (spec §3.4 Kunde, §5.4 unmet demand) ───────────────────

  /// `checkout.blocked`: the reason in the spec's words, with the cart total (lost sales in kroner).
  void _blokkert(String reason, KurvState cart) =>
      Insights.i.track('checkout.blocked', <String, Object?>{'reason': reason, 'cart_total': cart.subtotal}, null, cart.storeId);

  /// The method as the plan names it (never the card).
  static String _insightsMetode(int paymentType) => switch (kasseApiPaymentType(paymentType)) {
        3 => 'vipps',
        2 => 'wallet',
        _ => 'card',
      };

  String? _etaMeldt;

  /// `cart.viewed` and `checkout.eta_shown`: once per basket (its lines and total), when the fee and the gate's window
  /// are known. ETA in minutes from now to the window's start; pickup has no fee.
  void _meldKurv() {
    final cart = _cart;
    if (cart == null || cart.isEmpty || _preview == null) return;
    if (!_pickup && _gate == null) return;
    final String sig = '${cart.storeId}|${cart.lines.length}|${cart.subtotal}|$_pickup';
    if (_etaMeldt == sig) return;
    final DateTime? fra = _gate?.windowFrom;
    final bool forste = _etaMeldt == null || !_etaMeldt!.startsWith('${cart.storeId}|');
    _etaMeldt = sig;
    if (forste) Insights.i.track('cart.viewed', <String, Object?>{'cart_total': cart.subtotal, 'items': cart.lines.length}, null, cart.storeId);
    Insights.i.track('checkout.eta_shown', <String, Object?>{
      if (fra != null) 'eta_min': fra.difference(DateTime.now()).inMinutes.clamp(0, 24 * 60),
      'fee': _pickup ? 0 : (_preview?.deliveryCost ?? 0),
      'pickup': _pickup,
    }, null, cart.storeId);
  }

  Future<bool> _pay() async {
    final cart = _cart;
    if (cart == null || cart.isEmpty || _placing) return false;
    if (_quoteRetry == 0 && _dspRetry == 0) Insights.i.track('checkout.started', <String, Object?>{'cart_total': cart.subtotal}, null, cart.storeId);
    if (_stengt) {
      _blokkert('store_closed', cart);
      showBergenToast(
        context,
        _store!.paused ? KasseCopy.a1_kasse_pause_toast(_store!.name, _store!.reopensAt) : KasseCopy.a1_kasse_stengt_toast(_store!.name, _aapner),
      );
      return false;
    }
    if (!await showGuestLoginSheet(context, prompt: GuestLoginPrompt.checkout)) return false;
    if (!mounted) return false;
    if (!_pickup && _address == null) {
      showBergenToast(context, KasseCopy.a1_kasse_velg_adresse_forst);
      return false;
    }
    // V1-KAS-11: no quote (`order-preview` failed) — the slider's total has no fee or avgifter, the server's charge
    // would. Read it again; no answer → nothing is placed; an answer → the real total is confirmed first.
    if (_preview == null) {
      await _requote();
      if (!mounted) return false;
      if (_preview == null && !_outOfCoverage) {
        showBergenToast(context, BergenRoutes.provIgjen);
        return false;
      }
      if (_preview != null && _quoteRetry == 0) {
        final total = KasseCopy.kr(_total(cart));
        final ok = await showBergenArk<bool>(
          context,
          title: languages.fee_requote_title(total),
          primary: BergenArkAction(label: languages.fee_requote_confirm(total), onTap: () => Navigator.of(context).pop(true)),
          secondary: BergenArkAction(label: languages.cancel, onTap: () => Navigator.of(context).pop(false)),
        );
        if (ok != true || !mounted) return false;
        _feeSettOre = _feeNaaOre;
      }
    }
    // Customer v2 Step 1: the engine has no zone for this address — pickup or the waitlist, before anything is placed.
    if (!_pickup && _outOfCoverage) {
      _blokkert('zone_closed', cart);
      await _utenforDekning();
      return false;
    }
    // Partner Self-Delivery v2.1: a store with own delivery only does not deliver to this address, at any time.
    if (!_pickup && _gate?.outsideRadius == true) {
      _blokkert('zone_closed', cart);
      await _utenforRadius();
      return false;
    }
    // v2.1: the store delivers, and takes no orders right now.
    if (_egenSnarest && _gateStengt) {
      _blokkert('store_closed', cart);
      await _stengtArk();
      return false;
    }
    // Dispatch v1: delivery the gate has closed is not offered — nothing is placed (v1.1: the slider is locked then;
    // this guards a tap that comes through anyway). v3 Step 9 (review K1): a chosen scheduled slot is sold while
    // «Så fort som mulig» is closed — only ASAP is refused here.
    if (_gateLevering && _gateStengt && _valgtSlot.at == null) {
      _blokkert('no_courier', cart);
      await _stengtArk();
      return false;
    }
    // Review K4: the chosen scheduled slot is no longer sold (a refresh dropped it) — never pay «Så fort som mulig» in
    // its place without the customer choosing it.
    // v2.1: the same for any later time picked for delivery, when who delivers changed meanwhile.
    if ((_tidFraQuote && (_slot?.id.startsWith('dsp:') ?? false) || _aktorKjent && _slotForLevering && _slot?.at != null) && _valgtSlot.id != _slot!.id) {
      await _tidBorte();
      return false;
    }
    // 03 test pass (CUS-A12): the fee went up in a silent refresh since the customer last looked — «Ny total» first.
    final sett = _feeSettOre;
    final fq = _preview?.feeQuote;
    if (!_pickup && sett != null && fq != null && _feeNaaOre > sett && _quoteRetry == 0) {
      if (!await _bekreftNyTotal(sett, fq, cart)) return false;
      if (!mounted) return false;
      _feeSettOre = _feeNaaOre;
    }
    final min = _preview?.minOrderAmount ?? 0;
    if (!_pickup && min > 0 && cart.subtotal < min) {
      _blokkert('under_minimum', cart);
      showBergenToast(context, KasseCopy.a1_kasse_min_ordre(KasseCopy.kr(min)));
      return false;
    }
    // The method picked in Betaling decides the API's payment_type: card and
    // Google / Apple Pay pay here through Stripe, Vipps in the Vipps app.
    final apiPaymentType = kasseApiPaymentType(_paymentType);
    setState(() {
      _placing = true;
      _departing = true;
    });
    AeHaptikk.fast();
    prefSetString(prefTip, '$_tipNaa');
    final response = await _api.placeOrder(
      storeId: cart.storeId,
      addressId: _pickup ? 0 : (_address?.addressId ?? 0),
      paymentType: apiPaymentType,
      pickup: _pickup,
      cartIds: [for (final l in cart.lines) l.cartId],
      note: _fullNote,
      scheduleDateTime: _tidFraQuote ? _valgtSlot.scheduleDateTime : _slot?.scheduleDateTime,
      tip: _tipNaa.toDouble(),
      quoteId: _pickup ? null : _preview?.feeQuote?.quoteId,
      flex: !_pickup && _flex,
      companyName: _harFirma ? _firmaNavn.text.trim() : null,
      companyOrgNr: _harFirma ? _orgnr : null,
      useFreeDelivery: _pickup ? null : _brukPremie,
      premieLineClaimId: _medKodePremie ? _kodePremie?.id : null,
      // Dispatch v1 (CONTRACT §1.2): the gate's quote for courier delivery in a courier_first region; v2.1: and the
      // store's own.
      dispatchQuoteId: _quoteTilBetaling,
    );
    if (!mounted) return false;
    if (response == null || response['status'] != 1) {
      setState(() {
        _placing = false;
        _departing = false;
      });
      final code = '${response?['error'] ?? response?['code'] ?? ''}';
      final http = (response?['http_status'] as num?)?.toInt();
      // Dispatch v1 (CONTRACT §1.2): 422 `DELIVERY_UNAVAILABLE` — nothing created or authorised; the closed state.
      if (code == 'DELIVERY_UNAVAILABLE' && (http == null || http == 422)) {
        _blokkert('no_courier', cart);
        await _leveringOpptatt(DispatchQuote.fromJson(response?['quote']));
        return false;
      }
      // 409 `QUOTE_CHANGED`: the new window first («Tiden er oppdatert»), then once more with the new quote.
      if (code == 'QUOTE_CHANGED' && (http == null || http == 409) && _dspRetry == 0) {
        final ny = DispatchQuote.fromJson(response?['quote']);
        if (ny != null && ny.isClosed) {
          await _leveringOpptatt(ny);
          return false;
        }
        if (ny != null && ny.hasWindow) {
          // Review R-K K5: the sheet «Tiden er oppdatert» only for «Så fort som mulig» (guide §4); any other time takes
          // the new window and payment goes on.
          final bool ark = _budForKjokken || _egenSnarest;
          setState(() => _gate = ny);
          if (ark && !await _bekreftNyTid(ny)) return false;
          if (!mounted) return false;
          _dspRetry = 1;
          try {
            return await _pay();
          } finally {
            _dspRetry = 0;
          }
        }
      }
      // v3 Step 9 (D37): the scheduled slot was sold out meanwhile (422 `SLOT_TAKEN`, nothing created or charged). No
      // sheet (guide §9: the two sheets are for «Så fort som mulig» only): the fresh slots, and v1's toast.
      if (code == 'SLOT_TAKEN') {
        final ny = DispatchQuote.fromJson(response?['quote']);
        if (ny != null) setState(() => _gate = ny);
        await _tidBorte();
        return false;
      }
      // Customer v2 Step 1 (pricing spec §11): the quote ran out — a new fee that is not higher is used at once;
      // a higher one is shown first («Ny total»). One retry.
      if (code == 'QUOTE_EXPIRED' && _quoteRetry == 0) {
        final raw = response?['quote'];
        final fresh = FeeQuoteView.fromApi(raw is Map ? Map<String, dynamic>.from(raw) : null);
        if (fresh != null && _preview != null) {
          final before = (response?['previous_total_ore'] as num?)?.toInt() ?? _preview!.feeQuote?.totalOre ?? fresh.totalOre;
          setState(() {
            _preview!.feeQuote = fresh;
            _preview!.deliveryCost = fresh.totalKr;
          });
          if (fresh.totalOre > before && !await _bekreftNyTotal(before, fresh, cart)) return false;
          _quoteRetry = 1;
          try {
            return await _pay();
          } finally {
            _quoteRetry = 0;
          }
        }
      }
      // Kunde Glatt D6: the order was refused — a short buzz.
      AeHaptikk.feil();
      if (code == 'OUT_OF_COVERAGE') {
        _blokkert('zone_closed', cart);
        await _utenforDekning();
        return false;
      }
      if (code == 'PD_OUTSIDE_RADIUS') {
        _blokkert('zone_closed', cart);
        // v2.1: the answer carries the fresh quote, so the time row says it too.
        final ny = DispatchQuote.fromJson(response?['quote']);
        if (ny != null) setState(() => _gate = ny);
        await _utenforRadius();
        return false;
      }
      // V1-KAS-09: the server's own sentence when it sent one, else «Prøv igjen» — never an empty toast.
      final melding = response?['message'];
      showBergenToast(context, melding is String && melding.trim().isNotEmpty ? melding : BergenRoutes.provIgjen);
      return false;
    }
    final orderId = (response['order_id'] as num?)?.toInt() ?? 0;
    // Insights v1.0 (spec §3.4, §3.6): the app's own word that an order was placed — checked each night against the
    // server's orders per app version (the payment itself is a server fact).
    Insights.i.track('order.placed_ui', <String, Object?>{'method': _insightsMetode(_paymentType)}, orderId > 0 ? orderId : null, cart.storeId);
    if (_codeAtDoor && orderId > 0) {
      await _customer.requestCode(orderId);
    }
    // Customer Step 9 (C1): the gift line onto the order (tracking shows «gave»).
    if (GiftPending.current case final g? when g.storeId == cart.storeId && orderId > 0) {
      unawaited(A3Services.aegil().giftAttach(g.requestId, orderId));
      GiftPending.current = null;
    }
    if (apiPaymentType != 3) {
      return _payWithStripe(response, orderId, apiPaymentType, cart);
    }
    final vipps = orderId > 0 ? await _api.vippsInitiate(orderId, dispatchQuoteId: _quoteTilBetaling) : null;
    final url = vipps?.url;
    if (!mounted) return false;
    setState(() => _placing = false);
    // Dispatch v1 (CONTRACT §1.2): Vipps' start re-runs the gate — 422 `DELIVERY_UNAVAILABLE` cancelled the unpaid
    // order and authorised nothing.
    if (url == null && vipps?.error == 'DELIVERY_UNAVAILABLE' && vipps!.status == 422) {
      setState(() => _departing = false);
      await _leveringOpptatt(vipps.quote);
      return false;
    }
    if (url == null) {
      AeHaptikk.feil();
      showBergenToast(context, KasseCopy.a1_kasse_vipps);
      return orderId > 0;
    }
    // D9: the Vipps return (its own screen) plays «Reservert · {kr} kr» for this order when the server holds the money —
    // marked only once Vipps has the payment (review R-K K9: not for a card payment or a Vipps start that failed).
    if (orderId > 0 && _reserveres) KjopBekreftetScreen.merkReservert(orderId);
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      AeHaptikk.feil();
      showBergenToast(context, KasseCopy.a1_kasse_vipps);
    }
    // 03 test pass (CUS-A37 c / A18): Vipps finishes the order through its own return (the Vipps return screen), so
    // the slider goes back here — a payment left in Vipps used to leave it stuck on «Slipp for å betale».
    return false;
  }

  /// Spec §8.2: the store does not deliver here — offer pickup, where the store has it.
  Future<void> _utenforRadius() => showBergenArk<void>(
    context,
    title: KasseCopy.a1_kasse_utenfor,
    subtitle: _hentMulig ? KasseCopy.a1_kasse_utenfor_line : null,
    primary: _hentMulig
        ? BergenArkAction(
            label: KasseCopy.a1_kasse_velg_henting,
            onTap: () {
              Navigator.of(context).pop();
              setState(() => _pickup = true);
            },
          )
        : null,
  );

  /// Card / Google Pay: Stripe's sheet here, then the API's re-check marks
  /// the order paid, then Bekreftet. Closing the sheet leaves it unpaid and
  /// sends the slider back.
  Future<bool> _payWithStripe(Map<String, dynamic> response, int orderId, int apiPaymentType, KurvState cart) async {
    void reset() {
      if (mounted) {
        setState(() {
          _placing = false;
          _departing = false;
        });
      }
    }

    final total = (response['total_pay'] as num?)?.toDouble() ?? double.tryParse('${response['total_pay']}') ?? 0;
    // D9: the server holds (authorises) the card for a courier_first store (`capture_method = manual`).
    final reservert = BudForKjokken.reserveres(quote: _gate, total: total);
    if (total > 0) {
      try {
        final intent = response['payment_intent'];
        await kasseStripePay(
          apiPaymentType: apiPaymentType,
          intent: intent is Map ? Map<String, dynamic>.from(intent) : const {},
          orderNo: '${response['order_no'] ?? orderId}',
          total: total,
        );
      } on StripeException catch (_) {
        reset();
        CusBeacons.melde('payment_failed', code: 'stripe_cancelled', screen: 'kasse');
        if (mounted) showBergenToast(context, KasseCopy.a1_kasse_betaling_avbrutt);
        return false;
      } catch (e) {
        reset();
        CusBeacons.melde('payment_failed', code: 'stripe_sheet', screen: 'kasse');
        debugPrint('kasse stripe: $e');
        if (mounted) AeHaptikk.feil();
        // V1-KAS-09: a fixed line, not the exception («Bad state: Missing payment intent», PlatformException …).
        if (mounted) showBergenToast(context, BergenRoutes.provIgjen);
        return false;
      }
    }

    final paid = total <= 0 ||
        await _api.confirmStripePaid(
          orderId: orderId,
          storeId: cart.storeId,
          addressId: _pickup ? 0 : (_address?.addressId ?? 0),
          paymentType: apiPaymentType,
          pickup: _pickup,
          cartIds: [for (final l in cart.lines) l.cartId],
        );
    if (!mounted) return false;
    if (!paid) {
      reset();
      showBergenToast(context, KasseCopy.a1_kasse_betaling_venter);
      return false;
    }
    // 03 test pass (CUS-A18): the basket is now an order — Kassen empties itself here, so coming back from Sporing
    // shows the empty basket, not the paid lines with a stale «Gratis over» stamp and a slider stuck on «Slipp».
    setState(() {
      _placing = false;
      _departing = false;
      _cart = const KurvState();
      _preview = null;
      _feeSettOre = null;
      _linjerSett = -1;
    });
    if (widget.embedded) kurvSkjulerNav.value = false;
    prefSetInt(prefCartCount, 0);
    BergenCart.syncBadge(context, 0);
    // Over Kassen, growing out of the slider (`betOvergang`); Kassen leaves
    // when Betalt hands over to Sporing.
    final fra = _betalRect;
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: '${appRoutePrefix}betalt'),
        opaque: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, a, b) => KjopBekreftetScreen(orderId: orderId, sum: total, fra: fra, fjernUnder: true, reservert: reservert),
      ),
    );
    return true;
  }

  // ── Bedriftskvittering (payments spec v1.3 §2.1) ────────────────────────

  Future<void> _editFirma() async {
    String? feil;
    // Lys plan: the dark sheet turns light; the fields as the design's light
    // inputs (`.mkc3`: `--lys-dis`, `--lys-kant`, `--lys-tittel`; placeholder #9A9188).
    InputDecoration felt(BuildContext ctx, String hint) => InputDecoration(
          filled: true,
          fillColor: ctx.aeM(rgba(255, 255, 255, .1), LysPalett.dis),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14 * ctx.bs), borderSide: BorderSide(color: ctx.aeM(rgba(255, 255, 255, .2), LysPalett.kantFarge))),
          hintText: hint,
          hintStyle: bText(ctx, 13, weight: FontWeight.w600, color: ctx.aeM(rgba(255, 255, 255, .5), const Color(0xFF9A9188))),
        );
    await showBergenSheet<void>(
      context,
      onDark: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(KasseCopy.a1_kasse_bedrift, style: bDisplay(ctx, 16, letterSpacingEm: -.02, color: ctx.aeM(Colors.white, ArkTone.lys.tittel))),
              SizedBox(height: 10 * ctx.bs),
              TextField(key: const Key('a1_kasse_bedrift_navn'), controller: _firmaNavn, style: bText(ctx, 13, weight: FontWeight.w600, color: ctx.aeM(Colors.white, LysPalett.tittel)), decoration: felt(ctx, KasseCopy.a1_kasse_bedrift_navn)),
              SizedBox(height: 8 * ctx.bs),
              TextField(
                key: const Key('a1_kasse_bedrift_orgnr'),
                controller: _firmaOrg,
                keyboardType: TextInputType.number,
                style: bText(ctx, 13, weight: FontWeight.w600, color: ctx.aeM(Colors.white, LysPalett.tittel)),
                decoration: felt(ctx, KasseCopy.a1_kasse_bedrift_orgnr),
              ),
              if (feil != null) Padding(padding: EdgeInsets.only(top: 6 * ctx.bs), child: Text(feil!, style: bText(ctx, 12, weight: FontWeight.w700, color: const Color(0xFFF26D3D)))),
              SizedBox(height: 12 * ctx.bs),
              BergenCta3d(
                label: KasseCopy.a1_kasse_bruk_dette,
                onPressed: () {
                  if (_orgnr.isNotEmpty && !_harFirma) {
                    set(() => feil = KasseCopy.a1_kasse_bedrift_feil);
                    return;
                  }
                  prefSetString('kasse_firma_navn', _firmaNavn.text.trim());
                  prefSetString('kasse_firma_org', _orgnr);
                  Navigator.of(ctx).pop();
                },
              ),
              if (_harFirma)
                TextButton(
                  key: const Key('a1_kasse_bedrift_fjern'),
                  onPressed: () {
                    _firmaNavn.clear();
                    _firmaOrg.clear();
                    prefSetString('kasse_firma_navn', '');
                    prefSetString('kasse_firma_org', '');
                    Navigator.of(ctx).pop();
                  },
                  child: Text(KasseCopy.a1_kasse_bedrift_fjern, style: bText(ctx, 13, weight: FontWeight.w700, color: ctx.aeM(rgba(255, 255, 255, .7), ArkTone.lys.linje))),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  // ── build ──────────────────────────────────────────────────────────────

  double _delivery() => _pickup ? 0.0 : (_preview?.deliveryCost ?? 0);

  /// 03 test pass (CUS-A14): a courier tip has no one to go to on a pickup order — it is neither shown nor charged.
  int get _tipNaa => _pickup ? 0 : _tip;

  /// 03 test pass (CUS-A13): the store's own «Gratis levering over» level from the preview (the one the price engine
  /// applies), in kroner; 0 = none. Not `offerMinAmountKr`, which is the old «N kr off over Y» offer.
  double get _gratisOver => _api.lastFreeDeliveryOverKr;
  double _fees() => (_preview?.taxCost ?? 0) + (_preview?.packagingCost ?? 0);
  double _discount() =>
      (_preview?.discountCost ?? 0) + (_preview?.promocodeDiscount ?? 0) + (_preview?.referDiscount ?? 0);

  double _total(KurvState cart) =>
      (cart.subtotal + _delivery() + _fees() - _discount() + _tipNaa).clamp(0, double.infinity);

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final safeTop = MediaQuery.paddingOf(context).top;
    final cart = _cart;
    final hasCart = cart != null && !cart.isEmpty;
    // With lines the nav steps aside and the slider sits 16 from the bottom.
    final bottom = hasCart || !widget.embedded
        ? math.max(16 * s, MediaQuery.paddingOf(context).bottom)
        : bergenNavReserve(context);

    return Scaffold(
      backgroundColor: BergenTokens.teal,
      body: BergenOnce(
        durationMs: 340,
        builder: (context, p, child) {
          final q = kSkjermInn.transform(p);
          return Opacity(
            opacity: q.clamp(0, 1),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..translate(0.0, 10 * (1 - q) * s)
                ..scale(.985 + .015 * q),
              child: child,
            ),
          );
        },
        child: Stack(
          children: [
            // `radial-gradient(80% 50% at 14% 0%, white .22 → 0 60%)` over the
            // screen gradient.
            const Positioned.fill(
              child: DecoratedBox(decoration: BoxDecoration(gradient: kBergenScreenGradient)),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-.72, -1),
                      radius: .8,
                      colors: [rgba(255, 255, 255, .22), rgba(255, 255, 255, 0)],
                      stops: const [0, .6],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: math.max(0.0, safeTop - 20 * s) + 98 * s,
              bottom: 0,
              child: _Panel(
                controller: _rull,
                onRefresh: _load,
                bottomReserve: hasCart ? 290 * s : bottom + 16 * s,
                child: _cartFeilet && cart == null
                    ? _feilet(context)
                    : cart == null
                    ? Padding(
                        padding: EdgeInsets.all(30 * s),
                        child: Center(child: CircularProgressIndicator(color: context.aeM(Colors.white, LysPalett.fjord))),
                      )
                    : !hasCart
                    ? _empty(context)
                    : _filled(context, cart),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: ModusStatusMork(child: KurvSeilas(
                safeTop: safeTop,
                departing: _departing,
                tom: cart != null && !hasCart,
                onBack: _tilbake,
                storeName: _preview?.storeName,
                storeLogoUrl: _store?.logoUrl,
              )),
            ),
            if (hasCart)
              Positioned(
                left: 16 * s,
                right: 16 * s,
                bottom: bottom,
                child: OnbMaal(id: 'betspor', radius: 30, child: InsightsTap(element: 'checkout.pay', withPosition: true, child: KurvBetal(key: _betalKey, total: _total(cart), busy: _placing, onPay: _pay, laastTekst: _betalingLaast ? KasseCopy.dsp_stengt_tittel(_gate) : null))),
              ),
            // The Ægil-guide (L9495): what is missing to free delivery.
            if (cart != null)
              Positioned.fill(
                child: AegilGuide(
                  skjerm: 'kurv',
                  tips: aegilGuideTips('kurv', sum: cart.subtotal, gratisOver: _gratisOver > 0 ? _gratisOver : null),
                  sum: cart.subtotal,
                  gratisOver: _gratisOver > 0 ? _gratisOver : null,
                  nav: widget.embedded && !hasCart,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// V1-KAS-10 (no design): the first read of the basket failed. The empty state's glass card and orange CTA, with a
  /// retry instead of «Kurven er tom» — the basket may well hold lines.
  Widget _feilet(BuildContext context) {
    final s = context.bs;
    return Padding(
      key: const Key('a1_kasse_feil'),
      padding: EdgeInsets.only(top: 12 * s),
      child: KurvGlass(
        radius: 22 * s,
        padding: EdgeInsets.fromLTRB(18 * s, 22 * s, 18 * s, 22 * s),
        transparent: true,
        child: Column(
          children: [
            Text(
              KasseCopy.a1_kasse_feil_title,
              textAlign: TextAlign.center,
              style: bDisplay(context, 17, letterSpacingEm: -.015, color: context.aeM(Colors.white, LysPalett.tittel)),
            ),
            SizedBox(height: 6 * s),
            Text(
              KasseCopy.a1_kasse_feil_text,
              textAlign: TextAlign.center,
              style: bText(context, 13, weight: FontWeight.w600, height: 1.45, color: context.aeM(rgba(255, 255, 255, .66), LysPalett.sekundar)),
            ),
            SizedBox(height: 16 * s),
            OnbPressable(
              onTap: () {
                setState(() => _cartFeilet = false);
                _load();
              },
              pressDy: 3,
              child: Container(
                key: const Key('a1_kasse_feil_cta'),
                padding: EdgeInsets.symmetric(horizontal: 22 * s, vertical: 12 * s),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16 * s),
                  gradient: cssLinear(160, const [Color(0xFFF2884E), Color(0xFFE0662C)]),
                  boxShadow: [BoxShadow(color: rgba(150, 60, 15, .8), offset: Offset(0, 3 * s))],
                ),
                child: Text(KasseCopy.a1_kasse_feil_cta, style: bDisplay(context, 13.5, letterSpacingEm: 0)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final s = context.bs;
    return Padding(
      padding: EdgeInsets.only(top: 12 * s),
      child: KurvGlass(
        radius: 22 * s,
        padding: EdgeInsets.symmetric(horizontal: 12 * s, vertical: 4 * s),
        transparent: true,
        child: KurvTom(
          tilbud: [
            for (final p in _tilbud)
              // Insights v1.0 Step 7: the cart / checkout tap map (spec §3.5).
              InsightsTap(element: 'cart.offer', withPosition: true, child: KurvTilbudRad(
                key: Key('a1_kasse_tilbud_${p.productId}'),
                navn: p.productName,
                pris: KasseCopy.kr(p.amount),
                foer: KasseCopy.kr(p.originalAmount),
                rabatt:
                    '−${p.discountPercent > 0 ? p.discountPercent : ((1 - p.amount / p.originalAmount) * 100).round()} %',
                imageUrl: p.productImage.isEmpty ? null : p.productImage,
                onOpen: () => BergenRoutes.push(
                  context,
                  '/bergen/butikk/${p.storeId}',
                  arguments: {'product_id': '${p.productId}'},
                ),
                onAdd: () async {
                  // Owner 2026-12-22: an offer with something to choose opens in its store with its sheet.
                  if (await OpsButikkApi().trengerArk(p.productId)) {
                    if (!context.mounted) return;
                    BergenRoutes.push(
                      context,
                      '/bergen/butikk/${p.storeId}',
                      arguments: {'product_id': '${p.productId}'},
                    );
                    return;
                  }
                  if (!context.mounted) return;
                  final ok = await BergenCart.add(
                    context,
                    storeId: p.storeId,
                    productId: p.productId,
                    toast: KasseCopy.a1_kasse_lagt_i(p.productName),
                  );
                  if (ok) await _load();
                },
              )),
          ],
          onBrowse: () {
            final shell = context.findAncestorStateOfType<HomeMainV1State>();
            if (shell != null) {
              shell.switchToTab(0);
            } else {
              BergenRoutes.push(context, '/bergen/utforsk');
            }
          },
        ),
      ),
    );
  }

  /// `kMot` (mot egen interesse): within 60 kr of the store's free-delivery
  /// threshold, Ægil says what is missing — and that paying the fee is
  /// cheaper unless something more is really needed — with the store's
  /// cheapest item that closes the gap.
  ({String tekst, String cta, BergenMenuItem vare})? _motInteresse(KurvState cart) {
    final store = _store;
    final terskel = _gratisOver;
    final fee = _delivery();
    if (store == null || _pickup || terskel <= 0 || fee <= 0) return null;
    final mangler = (terskel - cart.subtotal).ceil();
    if (mangler <= 0 || mangler > 60) return null;
    final kandidater = [
      for (final i in store.allItems)
        if (i.price >= mangler) i,
    ]..sort((x, y) => x.price.compareTo(y.price));
    final vare = kandidater.firstOrNull;
    if (vare == null) return null;
    return (
      tekst: KasseCopy.a1_kasse_mot(mangler, store.name, KasseCopy.kr(fee)),
      cta: KasseCopy.a1_kasse_mot_cta(vare.name, KasseCopy.kr(vare.price)),
      vare: vare,
    );
  }

  Widget _filled(BuildContext context, KurvState cart) {
    final s = context.bs;
    final slot = _valgtSlot;
    final address = _address;
    final delivery = _delivery();
    final fees = _fees();
    final discount = _discount();
    final total = _total(cart);
    final aegil = cart.aegilLines;
    final storeName = _preview?.storeName ?? '';
    // Design 21 Nov (A2): the address row's line is the recipient and phone («Didrik · 412 34 567»).
    final fornavn = prefGetString(prefUserName).trim().split(RegExp(r'\s+')).first;
    final tlf = KasseValg.tlf(prefGetString(prefContactNumber));
    final mottaker = [if (fornavn.isNotEmpty) fornavn, if (tlf.isNotEmpty) tlf].join(' · ');
    final antall = cart.lines.fold<int>(0, (a, l) => a + l.quantity);
    final mot = _motInteresse(cart);
    final terskel = _gratisOver;
    final vanligFrakt = _store?.deliveryChargeKr ?? 0;
    // V1-KAS-01: what a switched-on «Gratis levering» premie takes off the fee (shown struck on the delivery line).
    final premieDekker = switch (_premie?['covers']) {
      final num c when _brukPremie && c > 0 && delivery <= 0 => c.toDouble(),
      _ => null,
    };
    // Points plan Step 1: the server's preview of this basket (goods only — never the fee or the courier's tip — at
    // the panel's rate, excluded categories out). The app computes no points of its own; 0 hides the line.
    final tilbake = _poengServer ?? 0;
    final kode = 'Æ-${(cart.lines.first.cartId % 46656).toRadixString(36).toUpperCase().padLeft(3, '0')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 10 * s),
        OnbMaal(id: 'levhent', radius: 30, child: KurvModus(pickup: _pickup, onMode: _settModus)),
        SizedBox(height: 12 * s),
        KurvGlass(
          key: const Key('a1_kasse_linjer'),
          radius: 22 * s,
          padding: EdgeInsets.symmetric(horizontal: 12 * s, vertical: 4 * s),
          child: Column(
            children: [
              for (final l in cart.lines)
                InsightsTap(element: 'cart.line', withPosition: true, child: KurvLinje(line: l, onMinus: () => _changeQty(l, -1), onPlus: () => _changeQty(l, 1))),
              InsightsTap(element: 'cart.add_more', withPosition: true, child: KurvLeggMer(onTap: _tilButikk)),
            ],
          ),
        ),
        SizedBox(height: 12 * s),
        KurvGlass(
          radius: 22 * s,
          padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 4 * s),
          // `.mk79`: no shadow in Lys.
          lysSkygge: false,
          child: Column(
            children: [
              KurvEndreRad(
                keyName: 'a1_kasse_rad_adresse',
                first: true,
                icon: KurvIcons.pin,
                title: _pickup
                    ? [
                        if (storeName.isNotEmpty) storeName,
                        if (_preview?.storeAddress != null && _preview!.storeAddress!.isNotEmpty)
                          _preview!.storeAddress!.split(',').first,
                      ].join(' · ').ifEmpty(KasseCopy.a1_kasse_hent_tittel)
                    : address == null
                    ? KasseCopy.a1_kasse_adr_velg
                    // «Hjem · Nygårdsgaten 5, 3. etasje»: the API's type (home/work/…) as the sheet names it, the
                    // street and the flat.
                    : [
                        if (address.type.isNotEmpty) adrMerkeVis(address.type),
                        [address.address.split(',').first, if (KasseValg.flatNo(address.flatNo) case final f?) f].join(', '),
                      ].join(' · '),
                line: _pickup
                    ? KasseCopy.a1_kasse_hent_selv
                    : (address == null
                          ? KasseCopy.a1_kasse_adr_tittel
                          : mottaker.isNotEmpty
                          ? mottaker
                          : (address.landmark.isNotEmpty ? '«${address.landmark}»' : KasseCopy.a1_kasse_adr_tittel)),
                action: _pickup ? KasseCopy.a1_kasse_se_kart : KasseCopy.a1_kasse_endre,
                actionIcon: _pickup ? KurvIcons.map : null,
                onTap: _pickup
                    ? () {
                        if (_store != null) visHentKart(context, store: _store!);
                      }
                    : _openAddress,
              ),
              OnbMaal(
                id: 'lev',
                radius: 22,
                child: KurvEndreRad(
                keyName: 'a1_kasse_rad_tid',
                icon: KurvIcons.clock,
                title: _pickup ? '${KasseCopy.a1_kasse_henting} · ${kasseTidNavn(slot)}' : kasseTidNavn(slot),
                line: slot.line,
                // Dispatch v1: later — the busy line, in the time row's text column (V1-KAS-05, design `mk33`). Dispatch
                // v1.1 (guide §3): closed has no «Hent selv» pill any more — the row says «… eller hent selv», the
                // slider is locked, the toggle switches.
                // Partner Self-Delivery v2.1 §9: «Leveres av {butikk}» in the same place, when the store delivers.
                // «Så fort som mulig» closed says nothing of it; a chosen time the store delivers does (the quote can be
                // closed for a courier now while the store delivers later today).
                merknad: _egenLevering && (!_gateStengt || _valgtSlot.at != null)
                    ? KasseCopy.egen_leveres_av(_butikkNavn)
                    : _gateLevering && _gateSenere
                    ? KasseCopy.dsp_busy
                    : null,
                merknadKey: Key(_egenLevering ? 'pd_kasse_leveres_av' : 'dsp_kasse_travelt'),
                action: KasseCopy.a1_kasse_endre,
                onTap: _openLevering,
              )),
              KurvEndreRad(
                keyName: 'a1_kasse_rad_betaling',
                icon: KurvIcons.card,
                title: kasseBetalingNavn(_paymentType),
                // D9: «Reserveres nå · trekkes når maten hentes» only where the server will authorise the payment.
                line: _reserveres ? KasseCopy.dsp_pay_reserved_line : KasseCopy.a1_kasse_betaling_ved,
                lineMaxLines: _reserveres ? 2 : 1,
                action: KasseCopy.a1_kasse_endre,
                onTap: _openBetaling,
              ),
              // Design 21 Nov plan Step 2 (A2): «Beskjed til budet» (delivery) and «Beskjed til butikken» as
              // collapsible rows; the tips card follows, always.
              if (!_pickup)
                InsightsTap(element: 'checkout.door_row', withPosition: true, child: KurvDorRad(
                  key: _dorKey,
                  aapen: _dorAapen,
                  onAapen: _settDorAapen,
                  controller: _door,
                  onEndret: () => setState(() {}),
                  onLagre: _lagreDor,
                  delt: _doorShared,
                  onDelt: _delDorProfil,
                  kode: _codeAtDoor,
                  onKode: () => setState(() => _codeAtDoor = !_codeAtDoor),
                  // v3 §11.4.6 (Customer Step 11): a code order is never left at the door — without a receiver it goes back to the store.
                  kodeLinje: _codeAtDoor ? KasseCopy.cus_kasse_kode_retur : (total >= 300 ? KasseCopy.kode_over('300', _egenLevering) : KasseCopy.kode_under(_egenLevering)),
                  egen: _egenLevering,
                )),
              // Customer Step 9 (C1): the gift picked with Ægil rides with this store's order.
              if (GiftPending.current case final g? when g.storeId == cart.storeId)
                KvGave(navn: g.name, til: g.toLabel, kort: g.cardText),
              _butikkRad(context, slot, storeName),
            ],
          ),
        ),
        if (!_pickup) ...[
          SizedBox(height: 10 * s),
          KurvTips(
            tip: _tip,
            onTip: (t) => setState(() {
              _tip = t;
              _tipEget.clear();
            }),
            butikk: _egenNavn,
            egetController: _tipEget,
            onEget: (v) => setState(() => _tip = int.tryParse(v) ?? 0),
          ),
        ],
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: KurvKvittering(
          antall: antall,
          total: total,
          kode: kode,
          tilbake: tilbake,
          rader: [
            KvRad(label: KasseCopy.a1_kasse_varer, value: KasseCopy.kr(cart.subtotal)),
            if (!_pickup && _preview?.feeQuote != null)
              // Customer v2 Step 1 (D2-2): «Levering {fee} ›» opens the engine's lines.
              GestureDetector(
                key: const Key('a1_kasse_frakt'),
                behavior: HitTestBehavior.opaque,
                onTap: () => visLeveringsprisArk(context, _preview!.feeQuote!, premieKr: premieDekker, selfDeliveryStore: _egenNavn),
                // V1-KAS-13: with the engine's quote too, the premie's row is the design's — fee struck, «0 kr» stamp.
                child: premieDekker != null
                    ? KvRad(label: KasseCopy.a1_kasse_premie_frakt, trailing: KvStempel(tekst: KasseCopy.kr(0), foer: KasseCopy.kr(premieDekker)))
                    : KvRad(label: languages.fee_breakdown_row, value: KasseCopy.kr(delivery)),
              )
            else
            KvRad(
              key: _pickup ? null : const Key('a1_kasse_frakt'),
              label: _pickup
                  ? KasseCopy.a1_kasse_henting
                  : premieDekker != null
                  ? KasseCopy.a1_kasse_premie_frakt
                  : KasseCopy.a1_kasse_frakt,
              value: !_pickup && !_outOfCoverage && delivery > 0 ? KasseCopy.kr(delivery) : null,
              trailing: _pickup
                  ? KvStempel(tekst: KasseCopy.a1_kasse_frakt_chip_hent)
                  // V1-KAS-01: the premie covers the fee — the design's «Premie: gratis levering», fee struck, «0 kr».
                  : premieDekker != null
                  ? KvStempel(tekst: KasseCopy.kr(0), foer: KasseCopy.kr(premieDekker))
                  // 422 `OUT_OF_COVERAGE`: no fee and no «gratis» — the address is outside the delivery area.
                  : _outOfCoverage
                  ? KvStempel(tekst: languages.fee_out_of_coverage_title)
                  // V1-KAS-11: no quote yet (or it failed) — the fee is not known, so never «Gratis».
                  : _preview == null
                  ? KvStempel(key: const Key('a1_kasse_frakt_ukjent'), tekst: KasseCopy.a1_kasse_frakt_ukjent)
                  : delivery > 0
                  ? null
                  : KvStempel(
                      tekst: terskel > 0
                          ? KasseCopy.a1_kasse_frakt_over(KasseCopy.kr(terskel))
                          : KasseCopy.a1_kasse_frakt_fri,
                      foer: vanligFrakt > 0 ? KasseCopy.kr(vanligFrakt) : null,
                    ),
            ),
            // Points plan Step 4 (points spec §6.2 `auto`): the «Gratis levering» premie — what it covers, and the switch
            // to keep it for later (then the fee is charged and the premie stays ready).
            if (_premie != null)
              KvRad(
                key: const Key('a1_kasse_premie'),
                label: _brukPremie ? KasseCopy.a1_kasse_premie : KasseCopy.a1_kasse_premie_av,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KvBryter(
                      key: const Key('a1_kasse_premie_bryter'),
                      on: _brukPremie,
                      onTap: () {
                        setState(() => _brukPremie = !_brukPremie);
                        _requote(sett: true);
                      },
                    ),
                  ],
                ),
              ),
            // Points plan follow-up (points spec §6.2 kode): «Legg til premien din» — a 0 kr line marked PREMIE on the order.
            if (_kodePremie case final k?)
              KvRad(
                key: const Key('a1_kasse_kodepremie'),
                label: KasseCopy.a1_kasse_kodepremie(k.prizeName ?? ''),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(KasseCopy.kr(0), style: kvMono(context, 12.5, weight: FontWeight.w700, color: const Color(0xFF2E6B47))),
                    SizedBox(width: 8 * context.bs),
                    KvBryter(key: const Key('a1_kasse_kodepremie_bryter'), on: _medKodePremie, onTap: () => setState(() => _medKodePremie = !_medKodePremie)),
                  ],
                ),
              ),
            // 03 test pass (CUS-A13 b): the store's minimum order, said before the slider instead of by the server.
            if (!_pickup && (_preview?.minOrderAmount ?? 0) > cart.subtotal)
              KvRad(
                key: const Key('a1_kasse_min_ordre'),
                label: KasseCopy.a1_kasse_min_ordre(KasseCopy.kr(_preview!.minOrderAmount)),
                trailing: KvStempel(tekst: KasseCopy.a1_kasse_min_mangler(KasseCopy.kr(_preview!.minOrderAmount - cart.subtotal))),
              ),
            if (fees > 0) KvRad(label: KasseCopy.a1_kasse_avgifter, value: KasseCopy.kr(fees)),
            if (discount > 0) KvRad(label: KasseCopy.a1_kasse_rabatt, value: '−${KasseCopy.kr(discount)}'),
            if (_tipNaa > 0)
              KvRad(
                key: const Key('a1_kasse_tips_rad'),
                label: KasseCopy.tips_rad(_egenNavn),
                value: KasseCopy.kr(_tipNaa.toDouble()),
              ),
          ],
          notater: [
            if (!_pickup && _outOfCoverage)
              KvNotat(
                key: const Key('a1_kasse_utenfor_dekning'),
                tekst: '${languages.fee_out_of_coverage_title}. ${languages.fee_out_of_coverage_line}',
                cta: languages.fee_out_of_coverage_waitlist,
                onTap: _utenforDekning,
              ),
            if (aegil.isNotEmpty)
              KvNotat(
                key: const Key('a1_kasse_aegil_linjer'),
                oransje: false,
                tekst: KasseCopy.a1_kasse_aegil_linjer(
                  aegil.map((l) => l.name).join(', '),
                  KasseCopy.kr(aegil.fold<double>(0, (a, l) => a + l.sum)),
                ),
                cta: KasseCopy.a1_kasse_angre,
                onTap: _undoAegil,
              ),
            if (mot != null)
              KvNotat(
                key: const Key('a1_kasse_mot'),
                tekst: mot.tekst,
                cta: mot.cta,
                onTap: () async {
                  final ok = await BergenCart.add(
                    context,
                    storeId: mot.vare.storeId,
                    productId: mot.vare.id,
                    toast: KasseCopy.a1_kasse_lagt_i(mot.vare.name),
                  );
                  if (ok) await _load();
                },
              ),
          ],
        ),
        ),
        if (_undone.isNotEmpty) ...[
          SizedBox(height: 8 * s),
          BergenUndoPill(
            message: KasseCopy.a1_kasse_angret,
            onUndo: () async {
              for (final l in _undone) {
                await BergenCart.add(context, storeId: l.storeId, productId: l.productId, quantity: l.quantity);
              }
              setState(() => _undone = const []);
              await _load();
            },
          ),
        ],
      ],
    );
  }

  /// «Beskjed til butikken» / «Beskjed og hentetid» (Design 21 Nov A2; the chips and texts of Onboarding Step 7 per
  /// mode), with the Bedriftskvittering row at the foot of its panel.
  Widget _butikkRad(BuildContext context, KasseSlot slot, String storeName) {
    final hent = _pickup;
    final valgte = hent ? _pickupChips : _levChips;
    final ctrl = hent ? _pickupNote : _levNote;
    final chips = hent ? KasseCopy.a1_kasse_hent_chips : KasseCopy.a1_kasse_lev_chips;
    final n = KasseValg.antall(valgte, ctrl.text);
    final navn = storeName.isEmpty ? KasseCopy.a1_kasse_beskjed_butikk : storeName;
    // «Klar 18:20»: a clock time — «Så fort som mulig» / «Stengt nå» read the time out of their line.
    final klar = KasseValg.klokke(slot.at != null ? slot.label : slot.line) ?? slot.label;
    final String? kvitt;
    if (hent) {
      kvitt = n == 0 ? KasseCopy.a1_kasse_hent_kvitt_klar(klar, prefGetString(prefUserName).split(' ').first) : KasseCopy.a1_kasse_hent_kvitt_n(n, klar);
    } else {
      kvitt = n == 0 ? null : KasseCopy.a1_kasse_lev_kvitt_n(n, navn);
    }
    return InsightsTap(element: 'checkout.store_row', withPosition: true, child: KurvButikkRad(
      key: _butikkKey,
      aapen: _butikkAapen,
      onAapen: (v) {
        setState(() => _butikkAapen = v);
        if (v) _naarApnet(_butikkKey);
      },
      hent: hent,
      egen: _egenLevering,
      butikk: navn,
      chips: chips,
      valgte: valgte,
      onChip: (c) => setState(() {
        if (!valgte.remove(c)) valgte.add(c);
      }),
      controller: ctrl,
      onEndret: () => setState(() {}),
      onLagre: () => _lagreButikk(navn),
      allergiPaa: !hent && valgte.contains(KasseCopy.a1_kasse_lev_chip_allergi),
      kvittering: kvitt,
      tidLabel: klar,
      tider: [for (final sl in _slots.take(3)) KurvHentetid(sl.id, sl.label)],
      tidId: slot.id,
      onTid: (t) => setState(() => _slot = _slots.firstWhere((sl) => sl.id == t.id, orElse: () => slot)),
      // Payments plan Step 3 (payments spec v1.3 §2.1): Bedriftskvittering — company name and org.nr on the receipt.
      bunn: KurvEndreRad(
        keyName: 'a1_kasse_rad_bedrift',
        icon: KurvIcons.card,
        title: KasseCopy.a1_kasse_bedrift,
        line: _harFirma ? '${_firmaNavn.text.trim()} · $_orgnr'.replaceFirst(RegExp(r'^ · '), '') : KasseCopy.a1_kasse_bedrift_line,
        action: KasseCopy.a1_kasse_endre,
        onTap: _editFirma,
      ),
    ));
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// The scrolling panel (design L5047): `r28 28 0 0`, `180deg #22586A →
/// #1B4854 140px`, the inset highlight and the two upward shadows.
class _Panel extends StatelessWidget {
  const _Panel({required this.bottomReserve, required this.child, this.controller, this.onRefresh});

  final double bottomReserve;
  final ScrollController? controller;
  final Widget child;

  /// Bergen 29 Oct: the 3D-logo pull reloads the cart.
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return LayoutBuilder(
      builder: (context, box) {
        final stop = (140 * s / box.maxHeight).clamp(0.05, 1.0);
        // Lys plan (`.mk70`): `--lys-ull` with `--lys-arkskygge`, no inset (the
        // ring stays, transparent, so the size does not move).
        final lys = context.lys;
        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: CssDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28 * s)),
            color: lys ? LysPalett.ull : null,
            gradient: lys
                ? null
                : LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [Color(0xFF22586A), Color(0xFF1B4854)],
                    stops: [0, stop],
                  ),
            border: Border.all(color: lys ? const Color(0x00000000) : rgba(255, 255, 255, .14)),
            boxShadow: lys
                ? kurvLysSkygger(LysPalett.arkskygge, s)
                : [
                    BoxShadow(
                      color: rgba(4, 18, 26, .6),
                      offset: Offset(0, -12 * s),
                      blurRadius: onbBlur(18 * s),
                      spreadRadius: -10 * s,
                    ),
                    BoxShadow(
                      color: rgba(4, 18, 26, .7),
                      offset: Offset(0, -34 * s),
                      blurRadius: onbBlur(52 * s),
                      spreadRadius: -26 * s,
                    ),
                  ],
          ),
          child: Stack(
            children: [
              BergenDraLaster(
                onRefresh: onRefresh,
                child: ListView(
        physics: BergenDraLaster.physics,
                controller: controller,
                padding: EdgeInsets.fromLTRB(16 * s, 10 * s, 16 * s, bottomReserve),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [child],
              )),
              bergenInsetTop(radius: 28 * s, height: 1.5 * s, alpha: lys ? 0 : .28),
            ],
          ),
        );
      },
    );
  }
}
