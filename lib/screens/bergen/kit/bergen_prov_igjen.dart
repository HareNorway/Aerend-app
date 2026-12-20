import 'package:flutter/material.dart';

import '../aegil/aegil_bits.dart' show AePress;
import '../../common/auth/launch/lf_css.dart' show jakarta;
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
