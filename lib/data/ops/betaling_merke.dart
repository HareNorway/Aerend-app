/// Dispatch v1.1 (design pass, customer guide §6; plan Step 4.1): the order's payment badge as the server reads it from
/// the money state (`payment_badge {state, at}` on the order details and the tracking snapshot, CONTRACT-V1 «v1.1»).
/// One reader for the three places of §6 — the badge in «Bestillingsdetaljer», the heading and the badge in
/// «Ordresammendrag» — for every order (delivery, pickup, «Butikken leverer»).
library;

enum BetalingTilstand {
  /// Authorised, not captured: «Reservert».
  reservert,

  /// Captured, or paid the old way: «Betalt».
  betalt,

  /// Released, or stopped before anything was captured: «Ikke belastet».
  ikkeBelastet,
}

class BetalingMerke {
  const BetalingMerke({this.tilstand, this.at});

  /// Null: no badge from the server (an older server, an unpaid or refunded order) — today's «Betalt» texts.
  final BetalingTilstand? tilstand;

  /// The moment of that state (authorised / captured / released): the time the badge shows.
  final DateTime? at;

  static const BetalingMerke ingen = BetalingMerke();

  static BetalingMerke fra(Object? raw) {
    if (raw is! Map) return ingen;
    final tilstand = switch ('${raw['state'] ?? ''}') {
      'reserved' => BetalingTilstand.reservert,
      'paid' => BetalingTilstand.betalt,
      'not_charged' => BetalingTilstand.ikkeBelastet,
      _ => null,
    };
    final at = raw['at'] == null ? null : DateTime.tryParse('${raw['at']}');
    return BetalingMerke(tilstand: tilstand, at: at);
  }
}
