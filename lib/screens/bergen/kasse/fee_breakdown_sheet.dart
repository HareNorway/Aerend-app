import 'package:flutter/material.dart';

import '../../../data/ops/fee_quote.dart';
import '../../../main.dart' show languages;
import '../../../theme/bergen_tokens.dart';
import '../../../theme/lys/modus_scope.dart';
import '../../../utils/utils.dart';
import '../kit/bergen_ark.dart';
import 'kasse_copy.dart';

/// «Levering {fee} ›» (Customer v2 Step 1, D2-2; pricing spec §2.4): the engine's lines in the spec's
/// words, one tap from Kassen, the agentic basket and the tracking details — the same sheet in all
/// three, so the customer reads one fee everywhere. Nothing is computed here: the lines and the total
/// come from the quote. NEW UI (no design for the sheet itself; the generic Ark).
///
/// V1-KAS-14: [premieKr] — a «Gratis levering» premie covers the fee. The sheet then ends on what is paid (0 kr) with
/// the premie as its own line, as the receipt does; it used to say «Levering 35 kr» under a receipt that said 0 kr.
Future<void> visLeveringsprisArk(BuildContext context, FeeQuoteView quote, {String? selfDeliveryStore, DateTime? now, double? premieKr}) {
  final premie = premieKr != null && premieKr > 0 ? premieKr : null;
  final betales = premie == null ? quote.totalKr : (quote.totalKr - premie).clamp(0, double.infinity);
  final held = quote.expiresAt;
  final heldText = held == null || held.isBefore(now ?? DateTime.now()) ? null : languages.fee_breakdown_held_until(_hhmm(held.toLocal()));
  // Dark or light by the app's own mode; every text has a Bergen style, so none falls back to Material's lavender.
  final dark = !context.lys;
  final ink = dark ? Colors.white : BergenTokens.ink;
  final muted = dark ? const Color(0xFFDCE9EC) : BergenTokens.inkSecondary;
  final small = BergenTokens.text(BergenTokens.textSmall, weight: FontWeight.w500, color: muted);
  return showBergenArk<void>(
    context,
    onDark: dark,
    title: languages.fee_breakdown_title(KasseCopy.kr(betales)),
    subtitle: languages.fee_breakdown_subtitle,
    rows: [
      for (final l in quote.lines) BergenArkRow(label: l.label, value: l.detail.isEmpty ? null : l.detail, trailing: feeAmount(l.amountOre)),
      if (premie != null) BergenArkRow(label: KasseCopy.a1_kasse_premie_frakt, trailing: '−${KasseCopy.kr(premie)}'),
      BergenArkRow(label: languages.fee_breakdown_total, trailing: KasseCopy.kr(betales)),
    ],
    body: Column(
      key: const Key('fee_breakdown_sheet'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selfDeliveryStore != null && selfDeliveryStore.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(languages.fee_breakdown_self_delivery(selfDeliveryStore), style: BergenTokens.text(BergenTokens.textBody, weight: FontWeight.w700, color: ink)),
          ),
        Text(languages.fee_breakdown_no_hidden, style: small),
        if (heldText != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(heldText, style: small)),
      ],
    ),
  );
}

/// «+6 kr», «−10 kr», «35 kr» for a line (the base has no sign).
String feeAmount(int ore) {
  final kr = KasseCopy.kr(ore.abs() / 100);
  return ore < 0 ? '−$kr' : kr;
}

String _hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
