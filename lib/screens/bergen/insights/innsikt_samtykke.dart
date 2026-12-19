import '../../../services/insights/kunde_insights.dart';
import 'dart:async';

import 'package:aerend_insights/aerend_insights.dart';
import 'package:flutter/material.dart';

import '../../../networking/ops/ops_customer_api.dart';
import '../../../utils/shared_pref_utill.dart';
import '../../common/auth/launch/lf_css.dart';
import '../aegil/aegil_bits.dart' show AeAvatar;
import '../meg/meg_ark.dart';

/// Insights v1.0 Step 5 (spec §4, §12; plan Q3): «Vil du hjelpe oss å gjøre appen bedre?», spoken by Ægil. Shown once
/// after login (the launch onboarding never reaches a customer who already has the app), with two buttons of equal
/// weight; the app works the same either way. The answer is stored with its time and app version on the server
/// (`PUT /api/v1/consent`). No design exists for it yet: it uses the house sheet and Ægil's avatar.
abstract final class InnsiktSamtykke {
  static bool _vist = false;

  @visibleForTesting
  static void reset() => _vist = false;

  static String _t(String no, String en) => prefGetStringWithDefaultValue(prefSelectedLanguageCode, 'no') == 'en' ? en : no;

  // Spec §12, word for word.
  static String get tittel => _t('Vil du hjelpe oss å gjøre appen bedre?', 'Will you help us make the app better?');
  static String get tekst => _t(
      'Vi ser hvilke skjermer og knapper som brukes, og hva folk søker etter. Vi bruker det bare selv, aldri til reklame, og vi selger det ikke. Du kan endre valget når som helst.',
      'We look at which screens and buttons are used, and what people search for. We use it ourselves only, never for advertising, and we do not sell it. You can change your choice at any time.');
  static String get ja => _t('Ja, det er greit', 'Yes, that is fine');
  static String get nei => _t('Nei takk', 'No thanks');
  static String get bryter => _t('Hjelp oss å forbedre appen', 'Help us improve the app');

  /// From the shell after the first frame: once per run, only for a logged-in customer who has not answered.
  static Future<void> visHvisTrengs(BuildContext context) async {
    // V1-NET-05: offline at start (or a 5xx) the earlier answer and the server's «collect» are unknown — ask next run.
    if (_vist || !Insights.i.needsConsent || OpsCustomerApi.authParams() == null || !KundeInsights.innstillingerLest) return;
    // Let the shell settle (the update prompt, a push route) first; never over another sheet.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (!context.mounted || _vist || !Insights.i.needsConsent || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _vist = true;
    await vis(context);
  }

  static Future<void> vis(BuildContext context) => showMegArk<void>(
        context,
        key: const Key('cus-innsikt-samtykke'),
        mork: true,
        title: tittel,
        body: (BuildContext ctx, StateSetter _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          Row(children: <Widget>[
            const AeAvatar(size: 36),
            const SizedBox(width: 10),
            Text('Ægil', style: inter(13, weight: FontWeight.w800)),
          ]),
          const SizedBox(height: 12),
          Text(tekst, key: const Key('cus-innsikt-tekst'), style: inter(14, weight: FontWeight.w500, height: 1.45)),
          const SizedBox(height: 18),
          Row(children: <Widget>[
            Expanded(child: _Knapp(key: const Key('cus-innsikt-ja'), label: ja, onTap: () => _svar(ctx, true))),
            const SizedBox(width: 10),
            Expanded(child: _Knapp(key: const Key('cus-innsikt-nei'), label: nei, onTap: () => _svar(ctx, false))),
          ]),
        ]),
      );

  static void _svar(BuildContext ctx, bool ja) {
    unawaited(Insights.i.setConsent(ja));
    Navigator.of(ctx).maybePop();
  }
}

/// One of the two answers: the same size, the same look (spec §4: «two buttons of equal weight»).
class _Knapp extends StatelessWidget {
  const _Knapp({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: const Color.fromRGBO(255, 255, 255, .12),
              border: Border.all(color: const Color.fromRGBO(255, 255, 255, .28)),
            ),
            child: Text(label, textAlign: TextAlign.center, style: inter(14, weight: FontWeight.w800)),
          ),
        ),
      );
}
