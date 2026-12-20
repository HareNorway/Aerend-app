import 'dart:async';

import '../utforsk/butikk_profil.dart' show butikkProfilRute;
import 'package:flutter/material.dart';

import 'package:aerend_customer/utils/route_names.dart';
import '../../../services/oppstart.dart';
import '../../../utils/shared_pref_utill.dart' show resolveSelectedLanguage;
import '../../../theme/lys/modus_scope.dart';
import '../bergen_routes_agil1.dart';
import '../bergen_routes_agil3.dart';
import 'bergen_lagring.dart';
import 'bergen_perf.dart';
import 'bergen_toast.dart';
import 'drape_route.dart';
import 'vann_overganger.dart';

/// Named-route plumbing for the `/bergen/...` routes of both branches
/// (AGIL-CONTRACT §3.4).
///
/// A route name may carry a query (`/bergen/utforsk?tab=feed`) or a trailing
/// parameter (`/bergen/butikk/45`). `MaterialApp.routes` matches whole strings,
/// so [bergenRouteBuilder] strips those down to the registered key and hands
/// the rest over as `RouteSettings.arguments` — a `Map<String, String>` of the
/// query merged with the caller's own arguments — the same way for a push from
/// the Hjem and for a push from agil-3's Meg.
///
/// A name nobody has registered yet (the other branch's screen, before merge
/// day) is a toast rather than a crash: the seam is the route name, and the
/// customer should never see a red screen because two branches merge later.
abstract final class BergenRoutes {
  // V2 English: the shared toasts follow the language.
  static bool get _en {
    try {
      return resolveSelectedLanguage() == 'en';
    } catch (_) {
      return false;
    }
  }

  static String _t(String no, String en) => _en ? en : no;

  static String get kommerSnart => _t('Kommer snart', 'Coming soon');

  // What a failed call says (it used to say «Kommer snart», which reads as an
  // unbuilt feature).
  static String get provIgjen => _t('Det gikk ikke akkurat nå. Prøv igjen.', "That didn't work right now. Try again.");
  static String get provIgjenKort => _t('Prøv igjen', 'Try again');
  static String get ikkeSendt => _t('Fikk ikke sendt. Prøv igjen.', "Couldn't send. Try again.");
  static String get ikkeLagret => _t('Fikk ikke lagret. Prøv igjen.', "Couldn't save. Try again.");

  /// V2-DL-01: an app link or a push names a page this version does not have.
  static String get lenkeUkjent => _t('Fant ikke siden lenken peker til.', "Couldn't find the page the link points to.");
  static String get ikkeIKurven => _t('Fikk ikke lagt varene i kurven. Prøv igjen.', "Couldn't add the items to the basket. Try again.");

  /// The registered key for [name]: query removed, and the last path segment
  /// dropped when it is a parameter the map does not spell.
  /// Lys plan (§0.2): screens that are fjord-coloured in both modes.
  static const Set<String> fjordRuter = {'/bergen/sporing', '/bergen/levert', '/bergen/fjordfiske', '/bergen/lopet', '/bergen/liga', '/bergen/opprykk'};

  static String? resolve(String name) {
    final maps = <String, WidgetBuilder>{...bergenRoutesAgil1(), ...bergenRoutesAgil3()};
    final path = name.split('?').first;
    if (maps.containsKey(path)) return path;
    final cut = path.lastIndexOf('/');
    if (cut > 0) {
      final base = path.substring(0, cut);
      if (maps.containsKey(base)) return base;
      // `/bergen/sporing/{id}/hjelp` → `/bergen/sporing/hjelp`.
      final parent = base.lastIndexOf('/');
      if (parent > 0) {
        final rebuilt = '${base.substring(0, parent)}${path.substring(cut)}';
        if (maps.containsKey(rebuilt)) return rebuilt;
      }
    }
    return null;
  }

  /// The arguments a screen reads: the query, a trailing `id` / `slug`
  /// parameter, and whatever the caller passed (caller wins).
  static Map<String, String> arguments(String name, Object? extra) {
    final uri = Uri.parse(name);
    final out = <String, String>{...uri.queryParameters};
    final key = resolve(name);
    final path = name.split('?').first;
    if (key != null && key != path) {
      final tail = path.substring(key.length).split('/').where((s) => s.isNotEmpty);
      if (tail.isNotEmpty) {
        final value = tail.first;
        out['id'] = value;
        out['slug'] = value;
      }
    }
    if (extra is Map) {
      for (final e in extra.entries) {
        out['${e.key}'] = '${e.value}';
      }
    } else if (extra is String) {
      out['id'] = extra;
      out['slug'] = extra;
      out['q'] = extra;
    } else if (extra is int) {
      out['id'] = '$extra';
    }
    return out;
  }

  /// A route for [settings], or null when no map knows the name.
  static Route<dynamic>? generate(RouteSettings settings) {
    final name = settings.name ?? '';
    if (!name.startsWith('/bergen/')) return null;
    final key = resolve(name);
    if (key == null) return null;
    // Perf plan Step 7 (C8): Sporing draws a live map. The Maps renderer is asked for here, before the screen (and
    // its map) is built — it used to be chosen before the app's first frame.
    if (key.startsWith('/bergen/sporing')) unawaited(Oppstart.kart.klar());
    final skjerm0 = (bergenRoutesAgil1()[key] ?? bergenRoutesAgil3()[key])!;
    // Lys plan: Sporing, Fjordfiske, Bergen-ligaen and Nivåopprykk stay fjord in both modes.
    final WidgetBuilder skjerm = fjordRuter.contains(key) ? (c) => ModusFjord(child: skjerm0(c)) : skjerm0;
    final builder = _lagring(skjerm);
    final ruteSettings = RouteSettings(
      // `argsOf` reads the arguments, not the name.
      name: '$appRoutePrefix$name',
      arguments: arguments(name, settings.arguments),
    );
    // Bergen 29 Oct (`skjermOvergang`): forward and back between screens is
    // the Menisk, the store included; the "Dråpe" portal into a store and
    // Butikkprofil's `bpInn` stay as the alternatives.
    final menisk = BergenOverganger.skjerm == SkjermOvergang.menisk;
    if (key == '/bergen/butikk' && BergenOverganger.skjerm == SkjermOvergang.draape) {
      return DrapeRoute<dynamic>(settings: ruteSettings, builder: builder);
    }
    if (key == '/bergen/butikkprofil' && !menisk) return butikkProfilRute(ruteSettings, builder);
    // The Menisk puts the BergenLagring around its own transition layers.
    if (menisk) return MeniskRoute<dynamic>(settings: ruteSettings, builder: skjerm);
    return MaterialPageRoute<dynamic>(settings: ruteSettings, builder: builder);
  }

  /// A route for a Bergen screen pushed by widget (no name): the Menisk.
  static Route<T> rute<T>(WidgetBuilder builder, {RouteSettings? settings}) =>
      BergenOverganger.skjerm == SkjermOvergang.menisk ? MeniskRoute<T>(settings: settings, builder: builder) : MaterialPageRoute<T>(settings: settings, builder: _lagring(builder));

  /// Heat plan Step 8: with [BergenPerf.lagringPaa], the screen inside a
  /// [BergenLagring] (its unchanged bottom run from one cached image). Not
  /// for the Menisk: it wraps its own transition layers (see MeniskRoute).
  static WidgetBuilder _lagring(WidgetBuilder builder) =>
      BergenPerf.lagringPaa ? (context) => BergenLagring(child: builder(context)) : builder;

  /// Push [name]; a toast when the screen is not on this tree yet.
  static Future<T?> push<T>(BuildContext context, String name, {Object? arguments}) {
    final route = generate(RouteSettings(name: name, arguments: arguments));
    if (route == null) {
      showBergenToast(context, kommerSnart);
      return Future<T?>.value(null);
    }
    return Navigator.of(context).push<T>(route as Route<T>);
  }

  /// Push [name] when a map knows it; otherwise run [orElse] — the legacy
  /// screen that did the job before the Bergen one landed. Nothing regresses
  /// while a later phase (or the other branch) is still on its way.
  static Future<void> pushOr(
    BuildContext context,
    String name, {
    required VoidCallback orElse,
    Object? arguments,
  }) async {
    final route = generate(RouteSettings(name: name, arguments: arguments));
    if (route == null) {
      orElse();
      return;
    }
    await Navigator.of(context).push<dynamic>(route);
  }

  /// The arguments the current route carries (see [arguments]).
  static Map<String, String> argsOf(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map<String, String>) return args;
    if (args is Map) return {for (final e in args.entries) '${e.key}': '${e.value}'};
    if (args is String) return {'id': args, 'slug': args, 'q': args};
    if (args is int) return {'id': '$args'};
    return const {};
  }
}
