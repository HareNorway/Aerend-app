import 'package:flutter/widgets.dart';

import '../../../ui/kit/kfolelse.dart';
import 'bergen_motion.dart' show BergenOnce;

/// V3-P8: the design's `prisTikk .28s ease-out` (opacity .3 → 1, 6 px up → 0; `_PrisTikk` on the product sheet)
/// for an amount elsewhere: it plays when [verdi] changes, never on the first show. The new amount is there from the
/// first frame (it only rises in), so the real number is never hidden. P8 off or Reduce Motion: the plain child.
class BergenPrisTikk extends StatefulWidget {
  const BergenPrisTikk({super.key, required this.verdi, required this.child});

  final Object? verdi;
  final Widget child;

  @override
  State<BergenPrisTikk> createState() => _BergenPrisTikkState();
}

class _BergenPrisTikkState extends State<BergenPrisTikk> {
  int _n = 0;

  @override
  void didUpdateWidget(BergenPrisTikk old) {
    super.didUpdateWidget(old);
    if (old.verdi != widget.verdi) _n++;
  }

  @override
  Widget build(BuildContext context) {
    if (_n == 0 || !KFolelse.tall || MediaQuery.maybeDisableAnimationsOf(context) == true) return widget.child;
    return BergenOnce(
      key: ValueKey(_n),
      durationMs: 280,
      child: widget.child,
      builder: (context, p, child) {
        final e = Curves.easeOut.transform(p);
        return Opacity(opacity: .3 + .7 * e, child: Transform.translate(offset: Offset(0, 6 * (1 - e)), child: child));
      },
    );
  }
}
