import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/api_exceptions.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_screen.dart';

/// V1-NET-04: only «not yours / no such order» or no login is «Fant ikke bestillingen»; a read that failed on the way
/// (offline, a timeout, a 5xx) shows «Fikk ikke hentet bestillingen» while the poll goes on.
void main() {
  test('403 / 404 and no login are «not found»', () {
    expect(sporingIkkeFunnet('Feil fra serveren: 403'), isTrue);
    expect(sporingIkkeFunnet('Server error: 404'), isTrue);
    expect(sporingIkkeFunnet(UnauthorisedException('Ikke innlogget')), isTrue);
  });

  test('offline, timeouts and 5xx are not', () {
    expect(sporingIkkeFunnet('Feil fra serveren: 500'), isFalse);
    expect(sporingIkkeFunnet('Feil fra serveren: 503'), isFalse);
    expect(sporingIkkeFunnet('Tidsavbrudd ved tilkobling'), isFalse);
    expect(sporingIkkeFunnet(Exception('socket')), isFalse);
  });
}
