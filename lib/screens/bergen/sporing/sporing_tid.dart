/// Live Tracking v1.1 §5 and MSA §5.3 (step plan Step 6): one time, shown one way — pure functions and one small
/// state holder, no Flutter, so every rule is unit-tested and two phones show the same thing.
///
/// Every «now» here is the server's clock (`TrackingSync.serverNow`, T16), never the phone's own.
library;

/// What the minute pill says.
enum SpMinTekst {
  /// «om 16 min» (a point, whole minutes rounded up).
  om,

  /// «om ca. 25 min» (a window's middle rounded to 5, or an old position).
  omCa,

  /// «under 1 min».
  under1,

  /// «straks» (past the time, not yet at the door).
  straks,
}

/// The minute pill's text kind and number.
typedef SpMinutter = ({SpMinTekst tekst, int n});

abstract final class SpTid {
  /// «18:15» (24-hour, local time of the phone's time zone — the clock the customer reads).
  static String klokke(DateTime t) {
    final l = t.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  /// «11:02–11:16».
  static String vindu(DateTime fra, DateTime til) => '${klokke(fra)}–${klokke(til)}';

  /// The window's pill: «om ca. 25 min», the middle of the window from now, rounded to 5 (at least 5).
  static SpMinutter vinduMinutter(DateTime fra, DateTime til, DateTime naa) {
    final midt = fra.add(Duration(milliseconds: til.difference(fra).inMilliseconds ~/ 2));
    final s = midt.difference(naa).inSeconds;
    if (s <= 0) return (tekst: SpMinTekst.straks, n: 0);
    final m = (s / 60 / 5).round() * 5;
    return (tekst: SpMinTekst.omCa, n: m < 5 ? 5 : m);
  }

  /// A point's pill: whole minutes rounded up, «under 1 min» under 60 s, «straks» past the time. [gammel] (an old
  /// position) says «om ca. N min».
  static SpMinutter punktMinutter(DateTime at, DateTime naa, {bool gammel = false}) {
    final s = at.difference(naa).inMilliseconds / 1000;
    if (s <= 0) return (tekst: SpMinTekst.straks, n: 0);
    if (s < 60) return (tekst: SpMinTekst.under1, n: 0);
    final m = (s / 60).ceil();
    return (tekst: gammel ? SpMinTekst.omCa : SpMinTekst.om, n: m);
  }

  /// V1-SPO-01: the old payload's pill (no snapshot) counts whole minutes to the window's end, as before; under a
  /// minute it says «under 1 min» and past the end «straks» — never «om 0 min» (a late order showed it for hours).
  static SpMinutter sluttMinutter(DateTime slutt, DateTime naa) {
    final s = slutt.difference(naa).inSeconds;
    if (s <= 0) return (tekst: SpMinTekst.straks, n: 0);
    if (s < 60) return (tekst: SpMinTekst.under1, n: 0);
    return (tekst: SpMinTekst.om, n: s ~/ 60);
  }

  /// Ægil's line counts in words (MSA §5.3): «6 minutter», «1 minutt», «Under ett minutt» — the number for the copy.
  static int linjeMinutter(DateTime at, DateTime naa) {
    final s = at.difference(naa).inMilliseconds / 1000;
    return s < 60 ? 0 : (s / 60).ceil();
  }

  /// The box's first line and the fullscreen pill (v1.1 §5, MSA §5.3): from 975 m one decimal with a comma
  /// («1,3 km»), 150–974 m the nearest 50 («450 m»); under that the words. [desimal] is the language's decimal mark.
  static SpAvstand avstand(int meter) {
    if (meter < 40) return const SpAvstand(SpAvstandSort.likeUtenfor, 0, '');
    if (meter < 150) return const SpAvstand(SpAvstandSort.rundtHjornet, 0, '');
    if (meter < 975) return SpAvstand(SpAvstandSort.meter, ((meter / 50).round() * 50), '');
    final km = (meter / 100).round() / 10;
    return SpAvstand(SpAvstandSort.km, meter, km.toStringAsFixed(1));
  }

  /// «1,3» / «1.3»: the kilometres with the language's decimal mark.
  static String km(SpAvstand a, {String desimal = ','}) => a.km.replaceAll('.', desimal);
}

enum SpAvstandSort { km, meter, rundtHjornet, likeUtenfor }

class SpAvstand {
  const SpAvstand(this.sort, this.meter, this.km);

  final SpAvstandSort sort;

  /// The rounded metres (for [SpAvstandSort.meter]).
  final int meter;

  /// «1.3» (point decimal; [SpTid.km] writes the language's mark).
  final String km;
}

/// The calm clock (v1.1 §5): the shown time changes only when the new value is a whole minute or more away from the
/// one shown — the server reissues at ≥ 30 s, and a minute's flicker back and forth never reaches the screen (T15).
/// And when it moves `tracking.later_line_min` (3) minutes or more later, «Ny tid {kl}» shows for
/// `tracking.later_line_s` (10 s).
///
/// Dispatch v1.1 (customer guide §11, «time never goes backwards»): every time shown is clamped — never earlier than
/// the start of the latest window the customer saw ([hevGulv]: the checkout's `dispatch.promised_from`, and every
/// window [vindu] shows), and never earlier than the last time shown. Both are kept per order ([ordre], [SpTidMinne]),
/// so reopening Sporing does not start over.
class SpRoligKlokke {
  SpRoligKlokke({this.senereMin = 3, this.senereS = 10});

  int senereMin;
  int senereS;

  DateTime? _vist;
  DateTime? _nyTidTil;
  DateTime? _nyTid;
  DateTime? _gulv;

  /// The order this clock shows; its floor and last time live on in [SpTidMinne].
  int? _ordre;
  int? get ordre => _ordre;
  set ordre(int? id) {
    if (id == _ordre) return;
    _ordre = id;
    if (id != null) {
      _gulv = SpTidMinne.gulv(id) ?? _gulv;
      _vist = SpTidMinne.vist(id) ?? _vist;
    }
  }

  DateTime? get vist => _vist;

  /// The start of the latest window the customer saw.
  DateTime? get gulv => _gulv;

  /// A window the customer saw (checkout's promise): later times never go before its start.
  void hevGulv(DateTime? fra) {
    if (fra == null) return;
    final g = _gulv;
    if (g == null || fra.isAfter(g)) {
      _gulv = fra;
      if (_ordre != null) SpTidMinne._gulv[_ordre!] = fra;
    }
  }

  /// A window to show: moved (both ends, by the same amount) so it never starts before the floor; it raises the floor.
  ({DateTime fra, DateTime til}) vindu(DateTime fra, DateTime til) {
    final g = _gulv;
    final skift = g != null && fra.isBefore(g) ? g.difference(fra) : Duration.zero;
    final v = (fra: fra.add(skift), til: til.add(skift));
    hevGulv(v.fra);
    return v;
  }

  void _settVist(DateTime t) {
    _vist = t;
    if (_ordre != null) SpTidMinne._vist[_ordre!] = t;
  }

  /// Feed the server's `eta.at`; returns the time to show.
  DateTime? oppdater(DateTime? at0, DateTime naa) {
    if (at0 == null) {
      _vist = null;
      return null;
    }
    // Never before the latest window's start.
    final g = _gulv;
    final at = g != null && at0.isBefore(g) ? g : at0;
    final vist = _vist ?? (_ordre == null ? null : SpTidMinne.vist(_ordre!));
    if (vist == null) {
      _settVist(at);
      return at;
    }
    // Never earlier than the last time shown.
    if (at.isBefore(vist)) return vist;
    final diff = at.difference(vist);
    if (diff.inSeconds.abs() < 60) return vist;
    if (diff.inMinutes >= senereMin) {
      _nyTid = at;
      _nyTidTil = naa.add(Duration(seconds: senereS));
    }
    _settVist(at);
    return at;
  }

  /// «Ny tid 11:14» while it is to be shown, else null.
  DateTime? nyTid(DateTime naa) {
    final til = _nyTidTil;
    return til != null && naa.isBefore(til) ? _nyTid : null;
  }

  void nullstill() {
    _vist = null;
    _nyTid = null;
    _nyTidTil = null;
  }
}

/// Dispatch v1.1 (customer guide §11): per order, the start of the latest window the customer saw and the last time
/// shown — kept for the app's run, so a Sporing opened again (from Hjem's pill, a push, the list) clamps the same way.
abstract final class SpTidMinne {
  static final Map<int, DateTime> _gulv = {};
  static final Map<int, DateTime> _vist = {};

  static DateTime? gulv(int ordre) => _gulv[ordre];
  static DateTime? vist(int ordre) => _vist[ordre];

  /// Tests.
  static void glem() {
    _gulv.clear();
    _vist.clear();
  }
}

/// «Sist oppdatert for 35 s siden» (MSA §4): in steps of 5 s up to two minutes, then whole minutes.
abstract final class SpAlder {
  /// `(sekunder, minutter)`: one of them is set.
  static ({int? s, int? min}) tekst(Duration alder) {
    final s = alder.inSeconds;
    if (s < 120) return (s: (s ~/ 5) * 5, min: null);
    return (s: null, min: s ~/ 60);
  }
}
