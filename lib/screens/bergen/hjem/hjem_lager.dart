import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../networking/ops/ops_customer_api.dart';
import '../../../utils/shared_pref_utill.dart';
import '../../common/home/home_repo.dart';
import '../../common/manageAddress/manage_address_repo.dart';
import '../../common/swipeAerend/swipe_aerend_repo.dart';
import '../aegil/brett_entry.dart';
import '../meg/borte_entry.dart';
import 'hjem_varsler.dart';

// Perf plan Step 2 (review 2026-12-01, C2 + C4): Hjem's data starts loading
// while the splash plays, and the sections that paint the first screen are
// remembered between launches.
//
//   HjemLager    the saved copy of each section's last answer (per user)
//   HjemForhent  the requests the splash starts for Hjem, handed over once
//   HjemFersk    which sections still show a saved copy — and the rule that
//                nothing is acted on until the server has answered
//   HjemKilder   what each section asks the server for

/// The Hjem sections whose last answer is saved between launches.
enum HjemSeksjon {
  /// `GET /api/catalog/home`: the hero offers and the FRAKT card.
  katalog,

  /// `GET /api/offers/mine`: the personal / mystery coupon.
  tilbud,

  /// `GET /api/ops/products?kind=pose`: tonight's Forundringsposer.
  poser,

  /// `GET /api/ops/customer/orders`: the two shops of «Bestill igjen».
  igjen,

  /// `GET /api/catalog/launch-categories`: which wheel slots are «Kommer snart».
  snart,

  /// The bell's count.
  varsler,
}

/// The saved copy of each section's last successful answer.
///
/// One small JSON envelope per section in the app's prefs, so it can be read
/// before the first frame: `{v, u, t, d}` — the shape [versjon], the user it
/// belongs to, when it was saved, and the data. A copy is only handed back to
/// the user who saved it, in the shape this build knows, and while it is
/// younger than [maksAlder]; logout clears the prefs and with them every copy
/// ([tom] is there for the same purpose).
///
/// What comes out of here is for DISPLAY ONLY — see [HjemFersk].
abstract final class HjemLager {
  /// Bump when the shape a section saves changes: a newer build then ignores
  /// the copies an older build left behind.
  static const int versjon = 1;

  /// Older copies are not shown (yesterday's bags and «kun i kveld» offers
  /// are not worth a flash of wrong content).
  static const Duration maksAlder = Duration(hours: 24);

  /// A section larger than this is not saved (prefs are read whole at start).
  static const int maksTegn = 48 * 1024;

  @visibleForTesting
  static DateTime Function() klokke = DateTime.now;

  static String nokkel(HjemSeksjon s) => 'hjemLager.${s.name}';

  /// The logged-in user's id, or 0 (a guest has no saved state). A caller that
  /// saves an answer reads this before it asks and again when the answer is
  /// in: an answer that outlived its user's session is dropped, not saved
  /// under the next user.
  static int get bruker {
    try {
      return prefGetString(prefAccessToken).trim().isEmpty ? 0 : prefGetInt(prefUserId);
    } catch (_) {
      return 0;
    }
  }

  static int get _bruker => bruker;

  /// The saved answer for [s], or null: none, another user's, another
  /// version's, too old or unreadable.
  static Map<String, dynamic>? les(HjemSeksjon s) {
    try {
      final uid = _bruker;
      if (uid == 0) return null;
      final raw = prefGetString(nokkel(s));
      if (raw.isEmpty) return null;
      final m = jsonDecode(raw);
      if (m is! Map<String, dynamic>) return null;
      if (m['v'] != versjon || m['u'] != uid) return null;
      final t = m['t'];
      if (t is! int) return null;
      final alder = klokke().difference(DateTime.fromMillisecondsSinceEpoch(t));
      if (alder.isNegative || alder > maksAlder) return null;
      final d = m['d'];
      return d is Map<String, dynamic> ? d : null;
    } catch (_) {
      return null;
    }
  }

  /// Saves a fresh answer for [s] (never called with a saved copy).
  static void lagre(HjemSeksjon s, Map<String, dynamic> data) {
    try {
      final uid = _bruker;
      if (uid == 0) return;
      final raw = jsonEncode({'v': versjon, 'u': uid, 't': klokke().millisecondsSinceEpoch, 'd': data});
      if (raw.length > maksTegn) {
        unawaited(prefRemove(nokkel(s)));
        return;
      }
      unawaited(prefSetString(nokkel(s), raw));
    } catch (_) {
      // Saving must never get in the way of showing.
    }
  }

  /// Forgets every saved section (logout).
  static void tom() {
    try {
      for (final s in HjemSeksjon.values) {
        unawaited(prefRemove(nokkel(s)));
      }
    } catch (_) {}
  }
}

/// What each saved section asks the server for. Every function answers the raw
/// JSON, or null when the server did not answer — so «nothing tonight» (an
/// answer) can replace a saved copy while «offline» (no answer) leaves it.
abstract final class HjemKilder {
  static Future<Map<String, dynamic>?> hent(HjemSeksjon s) => switch (s) {
        HjemSeksjon.katalog => OpsCustomerApi().catalogHome(),
        HjemSeksjon.tilbud => OpsCustomerApi().myOffersJson(),
        HjemSeksjon.poser => OpsCustomerApi().poserJson(),
        HjemSeksjon.igjen => OpsCustomerApi().ordersJson(limit: 20),
        HjemSeksjon.snart => OpsCustomerApi().launchCategoriesJson(),
        HjemSeksjon.varsler => varsler(),
      };

  /// The bell's count lives in [HjemVarsler.uleste] (and [HjemVarsler.oppdater]
  /// saves it); the answer here is that count once the server gave one.
  static Future<Map<String, dynamic>?> varsler() async => await HjemVarsler.oppdater() ? {'n': HjemVarsler.uleste.value} : null;

  /// The two shops this customer last ordered from, with that order's lines
  /// (what Vindu «Bestill igjen» shows), from an `orders` answer — or from the
  /// saved copy of one, which holds just these rows.
  static List<Map<String, dynamic>> igjenAv(Map<String, dynamic>? json) {
    final seen = <int>{};
    final out = <Map<String, dynamic>>[];
    for (final r in OpsCustomerApi.ordersOf(json)) {
      final store = r['store'] is Map ? r['store'] as Map : const {};
      final id = (store['id'] as num?)?.toInt() ?? 0;
      final items = r['items'] is List ? r['items'] as List : const [];
      if (id == 0 || items.isEmpty || r['state'] == 'cancelled' || !seen.add(id)) continue;
      out.add(r);
      if (out.length == 2) break;
    }
    return out;
  }

  /// What is kept of an answer: the part Hjem shows, nothing more.
  static Map<String, dynamic> tilLager(HjemSeksjon s, Map<String, dynamic> json) => switch (s) {
        // Twenty orders with their lines are large; Hjem shows two shops.
        HjemSeksjon.igjen => {'orders': igjenAv(json)},
        _ => json,
      };
}

/// The requests the splash starts for Hjem (perf review C2).
///
/// [start] asks for everything Hjem asks for when it builds; each answer waits
/// here under a key. Hjem's own loaders call [ta] with the same key and the
/// request they would have made: they are handed the answer already under way
/// — once — and otherwise make the request themselves, exactly as before. So
/// nothing is fetched twice, and a start without a splash (after login) works
/// as it always did.
abstract final class HjemForhent {
  /// A prefetched answer is only handed over this soon after it was asked for
  /// (the splash lasts 1–3 s). After a longer stop on the way to Hjem — the
  /// update dialog, a login — Hjem asks afresh.
  static const Duration levetid = Duration(seconds: 20);

  @visibleForTesting
  static DateTime Function() klokke = DateTime.now;

  static final Map<String, ({Future<Object?> svar, DateTime da, int uid})> _m = {};

  static const String kTrack = 'bloc.track';
  static const String kAdresser = 'bloc.adresser';
  static const String kFrakt = 'frakt';
  static const String kUnderKaien = 'underKaien';
  static const String kFunn = 'funn';
  static const String kBorte = 'borte';
  static String kHome(double lat, double lng) => 'bloc.home@$lat,$lng';
  static String kSwipe(double lat, double lng) => 'bloc.swipe@$lat,$lng';
  static String kExplore(double lat, double lng) => 'bloc.explore@$lat,$lng';
  static String kSeksjon(HjemSeksjon s) => 'seksjon.${s.name}';

  static int get _bruker => prefGetInt(prefUserId);

  /// True while an answer for [key] is held (asked for, not yet taken).
  static bool har(String key) => _m.containsKey(key);

  /// Starts [hent] now and keeps its answer for the first [ta] of [key].
  static void sett(String key, Future<Object?> Function() hent) {
    final Future<Object?> svar = Future<Object?>.sync(hent);
    // Nobody may ever take it: a failure must not surface as an unhandled error.
    svar.ignore();
    _m[key] = (svar: svar, da: klokke(), uid: _bruker);
  }

  /// The answer the splash asked for under [key] — once, for the same user,
  /// while it is recent — else [hent]'s. A prefetch that failed with an error
  /// is asked again through [hent], so the caller sees its own request's
  /// outcome as before.
  static Future<T> ta<T>(String key, Future<T> Function() hent) async {
    final e = _m.remove(key);
    if (e == null || e.uid != _bruker || klokke().difference(e.da) > levetid) return hent();
    try {
      final v = await e.svar;
      if (v is T) return v;
    } catch (_) {
      // Fall through to the caller's own request.
    }
    return hent();
  }

  /// Drops everything held (logout; a new [start]).
  static void tom() => _m.clear();

  /// Starts the logged-in user's Hjem requests. Called when the splash starts;
  /// a no-op for a guest or a logged-out start.
  static void start() {
    tom();
    final uid = _bruker;
    if (uid == 0 || prefGetString(prefAccessToken).trim().isEmpty || prefGetInt(prefUserVerified) != 1) return;

    // The bell shows its saved count while the fresh one is on its way.
    malVarsler();

    // The sections Hjem keeps a saved copy of, and its other first calls.
    for (final s in HjemSeksjon.values) {
      sett(kSeksjon(s), () => HjemKilder.hent(s));
    }
    sett(kFrakt, () => OpsCustomerApi().freeDelivery());
    sett(kUnderKaien, () => OpsCustomerApi().underKaien());
    sett(kFunn, () => refreshAegilFindCount());
    sett(kBorte, () => refreshMensDuVarBorte());

    // HomeBloc's calls: the same repos with the same arguments. The bloc
    // checks the connection before each of its calls; so does this.
    final ll = prefGetLatLng();
    Future<Object?> medNett(Future<Object?> Function() hent) async {
      final nett = await Connectivity().checkConnectivity();
      if (nett.contains(ConnectivityResult.none)) throw StateError('offline');
      return hent();
    }

    sett(kHome(ll.latitude, ll.longitude), () => medNett(() async {
          final versjon = (await PackageInfo.fromPlatform()).version;
          return HomeRepo().homeApi(appVersion: versjon, lat: ll.latitude, lng: ll.longitude);
        }));
    sett(kSwipe(ll.latitude, ll.longitude), () => medNett(() async => SwipeAerendRepo().callHareSwipeApi(ll.latitude, ll.longitude)));
    sett(kExplore(ll.latitude, ll.longitude), () => medNett(() async => SwipeAerendRepo().callHareExploreApi(ll.latitude, ll.longitude)));
    sett(kTrack, () => medNett(() async => HomeRepo().homeTrackOrderApi()));
    sett(kAdresser, () => medNett(() async => ManageAddressRepo().callAddressListApi()));
  }

  static bool _varslerMalt = false;

  /// Paints the bell's saved count — at most once per app start, and only
  /// before this start's fresh count has been asked for: a saved number must
  /// never replace a fresh one. ([start] calls it; so does Hjem, for a start
  /// that did not come through the splash.)
  static void malVarsler() {
    if (_varslerMalt) return;
    _varslerMalt = true;
    final n = HjemLager.les(HjemSeksjon.varsler)?['n'];
    if (n is int && n >= 0) HjemVarsler.uleste.value = n;
  }

  @visibleForTesting
  static void nullstill() {
    _m.clear();
    _varslerMalt = false;
    klokke = DateTime.now;
  }
}

/// Which sections of one Hjem still show their saved copy, and the SAFETY RULE
/// that goes with it (perf review C4, §7.3 «ordering waits for the fresh
/// answer»):
///
///   A saved copy is display only. Anything a tap leads to — a shop, an order,
///   a price the customer can act on — goes through [vent], which lets the tap
///   through only when the server has answered for that section in this
///   session, waiting for the request under way (or asking once more) first.
///   The action then reads what the server said NOW, never the copy.
class HjemFersk {
  final Set<HjemSeksjon> _lagret = {};
  final Map<HjemSeksjon, Future<void>> _henter = {};

  /// [s] now shows its saved copy.
  void merkLagret(HjemSeksjon s) => _lagret.add(s);

  /// The server answered for [s]: what is shown is fresh.
  void merkFersk(HjemSeksjon s) => _lagret.remove(s);

  /// True while [s] shows a saved copy the server has not confirmed.
  bool erLagret(HjemSeksjon s) => _lagret.contains(s);

  /// Remembers the request under way for [s] so a tap can wait for it.
  Future<void> spor(HjemSeksjon s, Future<void> henter) {
    _henter[s] = henter;
    return henter.whenComplete(() {
      if (identical(_henter[s], henter)) _henter.remove(s);
    });
  }

  /// True when [s] is fresh — at once, or after the request under way, or
  /// after one more try through [hentIgjen]. False: the server did not answer,
  /// and the caller must not act.
  Future<bool> vent(HjemSeksjon s, Future<void> Function() hentIgjen) async {
    if (!erLagret(s)) return true;
    final underVeis = _henter[s];
    if (underVeis != null) {
      await underVeis.catchError((Object _) {});
      if (!erLagret(s)) return true;
    }
    await hentIgjen().catchError((Object _) {});
    return !erLagret(s);
  }
}
