import 'package:flutter/widgets.dart';

import '../../../theme/bergen_tokens.dart';
import 'vann_overganger.dart' show OvE;

/// V3-P11: a tap on the tab you are already on takes its main list to the top (420 ms `OvE.ut`; Reduce Motion:
/// at once). The design is silent; the shell sends ([send]) only for a nav tap on the active tab and only while
/// `KFolelse.faner` is on, and each tab listens with its own controller ([lytt]). A list already at the top is
/// left alone.
abstract final class FaneTopp {
  static final ValueNotifier<(int, int)> _trykk = ValueNotifier((-1, 0));

  /// The nav's active tab [fane] was tapped again.
  static void send(int fane) => _trykk.value = (fane, _trykk.value.$2 + 1);

  /// Listens for [fane] and scrolls [c] to its start; call in `initState`, call the result in `dispose`.
  static VoidCallback lytt(int fane, ScrollController c, BuildContext Function() kontekst) {
    void l() {
      if (_trykk.value.$1 != fane || !c.hasClients) return;
      final d = BergenTokens.motion(kontekst(), const Duration(milliseconds: 420));
      for (final p in c.positions.toList()) {
        if (p.pixels <= p.minScrollExtent) continue;
        d == Duration.zero ? p.jumpTo(p.minScrollExtent) : p.animateTo(p.minScrollExtent, duration: d, curve: OvE.ut);
      }
    }

    _trykk.addListener(l);
    return () => _trykk.removeListener(l);
  }
}
