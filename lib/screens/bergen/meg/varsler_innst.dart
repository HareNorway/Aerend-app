import 'dart:async';

import 'package:flutter/material.dart';

import '../../../networking/ops/cus_api.dart';
import '../../../utils/shared_pref_utill.dart';
import '../../common/auth/launch/lf_css.dart';
import '../kit/bergen_routes.dart';
import '../kit/ae_primitiver.dart' show AeKnappPille;
import '../kit/bergen_ark.dart' show showBergenArk;
import '../kit/bergen_toast.dart';
import 'a3_scaffold.dart';
import 'mork_rad.dart' show MorkBryter;
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_prov_igjen.dart';
import '../../../ui/kit/kfolelse.dart';

/// Notifications plan Step 7: «Varsler» under Meg — every notification type the customer can get, from the server
/// (`GET api/customer/notification-prefs`), so a new type shows up without an app release. CRITICAL and the types
/// one may not switch off are «Alltid på» with a sound switch only; the rest have push on/off. Marketing consent at
/// the bottom. NEW UI without a design: the Meg scaffold and the kit's type.
abstract final class VarslerInnstCopy {
  static const tittel = 'Varsler';
  static const sub = 'Velg hva som får sende deg push. Det du slår av, ser du fortsatt i Varsler.';
  static const alltidPaa = 'Alltid på';
  static const lyd = 'Lyd';
  static const push = 'Push';
  static const markedsforing = 'Tilbud og nyheter fra Ærend';
  static const markedsforingSub = 'Kampanjer som push. Uten dette ser du dem bare i Varsler.';
  static const tomt = 'Fikk ikke hentet innstillingene. Prøv igjen.';
  static const lagret = 'Lagret';
  static const gruppe = {'critical': 'Viktig', 'operational': 'Bestillinger og svar', 'insight': 'Forslag og nyheter'};
}

/// Where the screen reads and writes; tests swap it.
class VarslerInnstKilde {
  const VarslerInnstKilde({required this.hent, required this.lagre, required this.samtykke});

  final Future<CusVarselPrefs?> Function() hent;
  final Future<CusVarselPrefs?> Function(String type, {bool? push, bool? lyd}) lagre;
  final Future<bool> Function(bool ja) samtykke;

  static VarslerInnstKilde standard() => VarslerInnstKilde(
    hent: () => CusApi().varselInnstillinger(),
    lagre: (t, {push, lyd}) => CusApi().varselInnstillingLagre(t, push: push, lyd: lyd),
    samtykke: (ja) => CusApi().markedsSamtykke(ja),
  );
}

class VarslerInnstScreen extends StatefulWidget {
  const VarslerInnstScreen({super.key});

  static VarslerInnstKilde kilde = VarslerInnstKilde.standard();

  @override
  State<VarslerInnstScreen> createState() => _VarslerInnstScreenState();
}

class _VarslerInnstScreenState extends State<VarslerInnstScreen> {
  CusVarselPrefs? _p;
  bool _laster = true;

  @override
  void initState() {
    super.initState();
    unawaited(_hent());
  }

  Future<void> _hent() async {
    final p = await VarslerInnstScreen.kilde.hent().catchError((_) => null);
    if (!mounted) return;
    setState(() {
      _p = p;
      _laster = false;
    });
  }

  /// The newest save; an older answer arriving late never overwrites a newer switch.
  int _skriv = 0;

  /// [t] with push / sound changed (push on also clears a mute: the switch shows `push && not muted`).
  static CusVarselType _med(CusVarselType t, {bool? push, bool? lyd, DateTime? Function()? demp}) => CusVarselType(
        type: t.type,
        cls: t.cls,
        label: t.label,
        alwaysOn: t.alwaysOn,
        push: push ?? t.push,
        inApp: t.inApp,
        sound: lyd ?? t.sound,
        mutedUntil: demp != null ? demp() : t.mutedUntil,
        less: t.less,
        promotional: t.promotional,
      );

  void _bytt(String type, CusVarselType Function(CusVarselType) f) {
    final p = _p;
    if (p == null) return;
    setState(() => _p = CusVarselPrefs(types: [for (final x in p.types) x.type == type ? f(x) : x], marketing: p.marketing));
  }

  Future<void> _sett(CusVarselType t, {bool? push, bool? lyd}) async {
    // V3-P12: a preference switch moves at once (it waited for the server); a failed save puts back only the
    // switch that was tapped, with the same «ikke lagret» toast. Preferences only — never money or order status.
    final opt = KFolelse.optimistisk;
    if (opt) _bytt(t.type, (x) => _med(x, push: push, lyd: lyd, demp: push == true ? () => null : null));
    final n = ++_skriv;
    final p = await VarslerInnstScreen.kilde.lagre(t.type, push: push, lyd: lyd).catchError((_) => null);
    if (!mounted) return;
    if (p == null) {
      if (opt) _bytt(t.type, (x) => _med(x, push: push != null ? t.push : null, lyd: lyd != null ? t.sound : null, demp: push != null ? () => t.mutedUntil : null));
      showBergenToast(context, BergenRoutes.ikkeLagret);
      return;
    }
    if (opt && n != _skriv) return;
    setState(() => _p = CusVarselPrefs(types: p.types, marketing: _p?.marketing));
  }

  Future<void> _samtykke(bool ja) async {
    final ok = await VarslerInnstScreen.kilde.samtykke(ja).catchError((_) => false);
    if (!mounted) return;
    if (!ok) {
      showBergenToast(context, BergenRoutes.ikkeLagret);
      return;
    }
    setState(() => _p = CusVarselPrefs(types: _p?.types ?? const [], marketing: ja));
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    // Lys (not in the design): the frame's paper look, `--lys-*` text on it.
    final lys = context.lys;
    return A3Scaffold(
      title: VarslerInnstCopy.tittel,
      subtitle: VarslerInnstCopy.sub,
      onDark: !lys,
      child: _laster
          ? const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          : p == null
          // V3-P9-05: the failure line gets a retry (it was text only).
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(VarslerInnstCopy.tomt, key: const Key('varsler-innst-tomt'), style: inter(13, color: lys ? LysPalett.brod : Colors.white)),
                  const SizedBox(height: 14),
                  BergenProvIgjen(
                    key: const Key('v3_vi_prov_igjen'),
                    onTap: () {
                      setState(() => _laster = true);
                      unawaited(_hent());
                    },
                  ),
                ],
              ),
            )
          : Column(
              key: const Key('varsler-innst'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final cls in const ['critical', 'operational', 'insight'])
                  if (p.types.where((t) => t.cls == cls).toList() case final del when del.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
                      child: Text(VarslerInnstCopy.gruppe[cls]!.toUpperCase(), style: inter(11, weight: FontWeight.w800, em: .08, color: lys ? LysPalett.dempet : const Color(0xFF9FD3DE))),
                    ),
                    for (final t in del) _Rad(t: t, onPush: (v) => _sett(t, push: v), onLyd: (v) => _sett(t, lyd: v)),
                  ],
                const SizedBox(height: 18),
                GestureDetector(
                  key: const Key('varsler-innst-markedsforing'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _samtykke(p.marketing != true),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(VarslerInnstCopy.markedsforing, style: inter(13.5, weight: FontWeight.w700, color: lys ? LysPalett.brod : Colors.white)),
                              const SizedBox(height: 2),
                              Text(VarslerInnstCopy.markedsforingSub, style: inter(11.5, color: lys ? LysPalett.sekundar : const Color(0xFFDCE9EC))),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        MorkBryter(paa: p.marketing == true),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _Rad extends StatelessWidget {
  const _Rad({required this.t, required this.onPush, required this.onLyd});

  final CusVarselType t;
  final ValueChanged<bool> onPush, onLyd;

  @override
  Widget build(BuildContext context) {
    final lys = context.lys;
    final c = lys ? LysPalett.brod : Colors.white;
    return Padding(
    key: Key('varsler-innst-${t.type}'),
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(t.label, style: inter(13.5, weight: FontWeight.w700, color: c))),
        if (t.alwaysOn) ...[
          Text(VarslerInnstCopy.alltidPaa, key: Key('alltid-${t.type}'), style: inter(11, weight: FontWeight.w700, color: lys ? LysPalett.mintTekst : const Color(0xFF9FE0C8))),
          const SizedBox(width: 10),
          Text(VarslerInnstCopy.lyd, style: inter(11, color: c)),
          _Bryter(key: Key('lyd-${t.type}'), paa: t.sound, onChanged: onLyd),
        ] else ...[
          Text(VarslerInnstCopy.push, style: inter(11, color: c)),
          _Bryter(key: Key('push-${t.type}'), paa: t.push && t.mutedUntil == null, onChanged: onPush),
        ],
      ],
    ),
  );
  }
}

/// V2-VAR-02: the Meg switch (`MorkBryter`, mint) in place of Material's purple
/// `Switch`, with a 48 px tap target.
class _Bryter extends StatelessWidget {
  const _Bryter({super.key, required this.paa, required this.onChanged});

  final bool paa;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => onChanged(!paa),
    child: SizedBox(height: 48, child: Padding(padding: const EdgeInsets.only(left: 10), child: Center(child: MorkBryter(paa: paa)))),
  );
}

/// Notifications plan Step 7 (D-10, Q-9): the marketing question, once — after the customer's first delivered order,
/// and only when they have never answered. Without a yes, campaigns reach them in-app only.
abstract final class NtfSamtykke {
  static const tittel = 'Vil du få tilbud fra Ærend?';
  static const tekst = 'Vi sender av og til et tilbud eller en nyhet fra butikkene i nærheten. Du kan skru det av under Meg › Varsler.';
  static const ja = 'Ja, gjerne';
  static const nei = 'Nei takk';

  /// The «asked» memory (a pref in the app; tests swap it).
  static const _prefKey = 'ntf_samtykke_spurt';
  static bool Function() spurt = () => prefGetInt(_prefKey) == 1;
  static void Function() markerSpurt = () => prefSetInt(_prefKey, 1);

  static VarslerInnstKilde Function() kilde = () => VarslerInnstScreen.kilde;

  /// True when the question was shown.
  static Future<bool> kanskje(BuildContext context) async {
    if (spurt()) return false;
    final p = await kilde().hent().catchError((_) => null);
    if (p == null || p.marketing != null) {
      if (p != null) markerSpurt();
      return false;
    }
    markerSpurt();
    if (!context.mounted) return false;
    // Owner, phone test 2026-12-23: the app's own sheet and pill, not Material's lavender FilledButton / TextButton.
    // No design exists for this question; it is the Ark sheet every branch uses (title, text, the orange CTA pill).
    final morkt = !context.lys;
    final svar = await showBergenArk<bool>(
      context,
      title: tittel,
      subtitle: tekst,
      onDark: morkt,
      body: Builder(
        builder: (ctx) => Column(
          key: const Key('ntf-samtykke'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 4),
            AeKnappPille(key: const Key('ntf-samtykke-ja'), label: ja, onPressed: () => Navigator.pop(ctx, true)),
            const SizedBox(height: 6),
            GestureDetector(
              key: const Key('ntf-samtykke-nei'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(ctx, false),
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Text(nei, style: inter(14, weight: FontWeight.w700, color: morkt ? const Color(0xFFDCE9EC) : LysPalett.sekundar)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (svar != null) await kilde().samtykke(svar).catchError((_) => false);
    return true;
  }
}
