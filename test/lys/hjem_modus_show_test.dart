import 'package:aerend_customer/theme/lys/bergen_modus.dart';
import 'package:aerend_customer/theme/lys/hjem_modus_show.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Leaving Hjem while the switch moment plays ends the show from
/// didUpdateWidget, mid-build. The toast goes into the navigator's overlay, so
/// inserting it there and then was «setState() or markNeedsBuild() called
/// during build» (the red screen on the sim, 2026-11-30). The toast must
/// come after the frame instead.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  setUp(() => BergenModus.i.tilbakestill());

  testWidgets('leaving Hjem mid-show toasts after the frame, not during build', (t) async {
    SharedPreferences.setMockInitialValues({});
    final overlay = GlobalKey<OverlayState>();
    final aktiv = ValueNotifier(true);
    final toasts = <bool>[];
    BergenModus.i.visToast = (lys) {
      toasts.add(lys);
      overlay.currentState!.insert(OverlayEntry(builder: (_) => const SizedBox()));
    };
    await t.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Overlay(key: overlay, initialEntries: [
        OverlayEntry(
          builder: (_) => ValueListenableBuilder<bool>(
            valueListenable: aktiv,
            builder: (_, a, __) => SizedBox.expand(child: HjemModusShow(aktiv: a)),
          ),
        ),
      ]),
    ));

    BergenModus.i.bytt();
    await t.pump(const Duration(milliseconds: 300));
    expect(toasts, isEmpty, reason: 'the show is still playing');

    aktiv.value = false; // another tab
    await t.pump();
    expect(t.takeException(), isNull);
    expect(toasts, [true], reason: 'the Lys toast, once, after the frame');
    expect(BergenModus.i.lys, isTrue);

    BergenModus.i.visToast = null;
  });
}
