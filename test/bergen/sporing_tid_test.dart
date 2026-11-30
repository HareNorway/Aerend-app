import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/sporing/sporing_tid.dart';

/// Live Tracking Step 6 (v1.1 §5, MSA §5.3): every time and distance text, the calm rule, «Ny tid», and the server's
/// clock with the phone's five minutes wrong (T16).
void main() {
  final naa = DateTime.utc(2026, 11, 29, 17, 0, 0);

  group('the window before pickup', () {
    test('«Kommer 11:02–11:16» and «om ca. 25 min», the middle rounded to 5', () {
      final fra = naa.add(const Duration(minutes: 20));
      final til = naa.add(const Duration(minutes: 34));
      expect(SpTid.vinduMinutter(fra, til, naa), (tekst: SpMinTekst.omCa, n: 25));
      expect(SpTid.vinduMinutter(naa.add(const Duration(minutes: 1)), naa.add(const Duration(minutes: 3)), naa), (tekst: SpMinTekst.omCa, n: 5), reason: 'never under 5');
      expect(SpTid.vindu(fra.toLocal(), til.toLocal()), matches(RegExp(r'^\d\d:\d\d–\d\d:\d\d$')));
    });
  });

  group('the point after pickup', () {
    test('whole minutes rounded up, «under 1 min», «straks», «om ca.» when old', () {
      expect(SpTid.punktMinutter(naa.add(const Duration(minutes: 15, seconds: 1)), naa), (tekst: SpMinTekst.om, n: 16));
      expect(SpTid.punktMinutter(naa.add(const Duration(minutes: 16)), naa), (tekst: SpMinTekst.om, n: 16));
      expect(SpTid.punktMinutter(naa.add(const Duration(seconds: 59)), naa), (tekst: SpMinTekst.under1, n: 0));
      expect(SpTid.punktMinutter(naa.subtract(const Duration(seconds: 5)), naa), (tekst: SpMinTekst.straks, n: 0));
      expect(SpTid.punktMinutter(naa.add(const Duration(minutes: 6)), naa, gammel: true), (tekst: SpMinTekst.omCa, n: 6));
    });

    test('Ægil counts whole minutes, under a minute as 0', () {
      expect(SpTid.linjeMinutter(naa.add(const Duration(minutes: 5, seconds: 30)), naa), 6);
      expect(SpTid.linjeMinutter(naa.add(const Duration(seconds: 30)), naa), 0);
    });

    test('T16: the minutes are counted on the server\'s clock, whatever the phone says', () {
      // The phone is five minutes fast; the screen counts on server time (phone now + offset).
      final telefon = naa.add(const Duration(minutes: 5));
      const forskyvning = Duration(minutes: -5); // server_ms − phone now
      final at = naa.add(const Duration(minutes: 16));
      expect(SpTid.punktMinutter(at, telefon.add(forskyvning)), (tekst: SpMinTekst.om, n: 16));
      expect(SpTid.punktMinutter(at, telefon).n, 11, reason: 'the phone\'s own clock would have said 11');
    });
  });

  group('the calm clock (T15)', () {
    test('changes only by a whole minute or more, never flickers within it', () {
      final k = SpRoligKlokke();
      final t0 = naa.add(const Duration(minutes: 16));
      expect(k.oppdater(t0, naa), t0);
      expect(k.oppdater(t0.add(const Duration(seconds: 40)), naa), t0, reason: '40 s later is not a minute');
      expect(k.oppdater(t0.subtract(const Duration(seconds: 50)), naa), t0, reason: 'nor 50 s earlier');
      final t1 = t0.add(const Duration(seconds: 75));
      expect(k.oppdater(t1, naa), t1);
    });

    test('«Ny tid» for 10 s when the time moves 3 minutes or more later', () {
      final k = SpRoligKlokke();
      final t0 = naa.add(const Duration(minutes: 10));
      k.oppdater(t0, naa);
      k.oppdater(t0.add(const Duration(minutes: 2)), naa);
      expect(k.nyTid(naa), isNull, reason: 'two minutes later is not «Ny tid»');
      final t2 = t0.add(const Duration(minutes: 6));
      k.oppdater(t2, naa);
      expect(k.nyTid(naa.add(const Duration(seconds: 9))), t2);
      expect(k.nyTid(naa.add(const Duration(seconds: 10))), isNull);
      // Earlier is never «Ny tid».
      k.oppdater(t2.subtract(const Duration(minutes: 5)), naa.add(const Duration(seconds: 20)));
      expect(k.nyTid(naa.add(const Duration(seconds: 21))), isNull);
    });
  });

  group('distance', () {
    test('from 975 m one decimal, 150–974 m to 50, the words below', () {
      expect(SpTid.avstand(6416).sort, SpAvstandSort.km);
      expect(SpTid.km(SpTid.avstand(6416)), '6,4');
      expect(SpTid.km(SpTid.avstand(975)), '1,0');
      expect(SpTid.km(SpTid.avstand(1349), desimal: '.'), '1.3');
      expect(SpTid.avstand(974).meter, 950);
      expect(SpTid.avstand(426).meter, 450);
      expect(SpTid.avstand(150).meter, 150);
      expect(SpTid.avstand(149).sort, SpAvstandSort.rundtHjornet);
      expect(SpTid.avstand(40).sort, SpAvstandSort.rundtHjornet);
      expect(SpTid.avstand(39).sort, SpAvstandSort.likeUtenfor);
    });
  });

  test('the age chip counts in 5 s up to two minutes, then minutes', () {
    expect(SpAlder.tekst(const Duration(seconds: 37)), (s: 35, min: null));
    expect(SpAlder.tekst(const Duration(seconds: 119)), (s: 115, min: null));
    expect(SpAlder.tekst(const Duration(seconds: 200)), (s: null, min: 3));
  });
}
