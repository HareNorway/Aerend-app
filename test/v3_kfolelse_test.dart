import 'package:aerend_customer/ui/kit/kfolelse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(KFolelse.nullstill);

  test('V3 switches: absent keys = on, folelse:false = all off, folPn:false = one off', () {
    KFolelse.sett({});
    expect([for (var n = 1; n <= 12; n++) KFolelse.p(n)], everyElement(isTrue));
    KFolelse.sett({'folelse': false});
    expect([for (var n = 1; n <= 12; n++) KFolelse.p(n)], everyElement(isFalse));
    KFolelse.sett({'folP3': false});
    expect(KFolelse.trykk, isFalse);
    expect(KFolelse.skjelett, isTrue);
    expect(KFolelse.ark, isTrue);
    KFolelse.nullstill();
    expect(KFolelse.trykk, isTrue);
  });
}
