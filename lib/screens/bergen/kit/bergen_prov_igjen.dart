import 'package:flutter/material.dart';

import '../aegil/aegil_bits.dart' show AePress;
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../../common/auth/launch/lf_css.dart' show inter, jakarta;
import 'bergen_routes.dart';

/// V3-P9-04/05: the mint «Prøv igjen» pill under a failed load (the look of
/// Ordrehistorikk's retry, V3-P9-03): `#A6F8DD → #3CC79F`, a 3 px `#23946F`
/// ledge, radius 16, the AePress nudge.
class BergenProvIgjen extends StatelessWidget {
  const BergenProvIgjen({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AePress(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFA6F8DD), Color(0xFF3CC79F)]),
            boxShadow: const [BoxShadow(color: Color(0xFF23946F), offset: Offset(0, 3))],
          ),
          child: Text(BergenRoutes.provIgjenKort, style: jakarta(13.5, color: const Color(0xFF0F2A33))),
        ),
      );
}

/// V3-P9-10: a list that could not be read (offline / 5xx), said in its place
/// instead of an empty state that would not be true — Premiehylla's look
/// (V2-NET-01): the title, «Sjekk nettet og prøv igjen.» and [BergenProvIgjen].
class BergenLastFeil extends StatelessWidget {
  const BergenLastFeil({super.key, required this.tittel, required this.linje, required this.onTap, this.knappKey});

  final String tittel;
  final String linje;
  final VoidCallback onTap;
  final Key? knappKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(tittel, textAlign: TextAlign.center, style: jakarta(17, em: -.02, height: 1.2, color: context.aeM(Colors.white, LysPalett.tittel))),
        const SizedBox(height: 6),
        Text(linje, textAlign: TextAlign.center, style: inter(13, weight: FontWeight.w600, height: 1.45, color: context.aeM(const Color.fromRGBO(255, 255, 255, .7), LysPalett.sekundar))),
        const SizedBox(height: 16),
        BergenProvIgjen(key: knappKey, onTap: onTap),
      ],
    ),
  );
}
