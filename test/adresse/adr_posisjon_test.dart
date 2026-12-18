import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:rxdart/rxdart.dart';

import 'package:aerend_customer/screens/common/home/bergen/bergen_adr_kilde.dart';
import 'package:aerend_customer/screens/common/home/home_bloc.dart';
import 'package:aerend_customer/screens/common/manageAddress/manage_address_dl.dart';

import '../layout/reduced_motion_harness.dart';

/// The parts of [HomeBloc] the address source uses.
class _Bloc implements HomeBloc {
  _Bloc(List<AddressListItem> l) {
    liste.add(l);
  }

  final liste = BehaviorSubject<List<AddressListItem>>();
  final valgt = <int>[];
  int hentet = 0;

  @override
  Stream<List<AddressListItem>?> get addressList => liste.stream;

  @override
  Future<void> getAddressList() async => hentet++;

  @override
  void updateDeliveryAddress({int addressId = 0}) => valgt.add(addressId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AddressListItem _adr(int id, String type, String address) =>
    AddressListItem(addressId: id, type: type, address: address, lat: '60.39', long: '5.32', flatNo: 'N/A', landmark: '');

void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  /// Runs «Bruk posisjonen min» with the phone at [her]; returns the
  /// `add-address` calls and whether the sheet was told «ok».
  Future<({List<({String adresse, String type})> lagt, bool? ok})> trykk(_Bloc bloc, String her) async {
    final lagt = <({String adresse, String type})>[];
    bool? ok;
    final k = BergenAdrKilde(
      bloc,
      finnPosisjon: (svar, ingen) => svar(const LatLng(60.3913, 5.3221), her),
      leggTilApi: (adresse, type, p, flat, landmark) async {
        lagt.add((adresse: adresse, type: type));
        bloc.liste.add([...bloc.liste.value, _adr(77, type, adresse)]);
        return {'status': 1, 'address_id': 77};
      },
    );
    k.minPosisjon((v) => ok = v);
    await pumpEventQueue();
    return (lagt: lagt, ok: ok);
  }

  test('V1-S8-01 «Bruk posisjonen min» never saves a second «Hjem»: the position is «Annet» (other)', () async {
    final bloc = _Bloc([_adr(1, 'home', 'Nygårdsgaten 5, 5015 Bergen')]);
    final r = await trykk(bloc, 'Torgallmenningen 2, 5014 Bergen');
    expect(r.ok, isTrue);
    expect(r.lagt, hasLength(1));
    expect(r.lagt.single.type, 'other');
    expect(bloc.liste.value.where((a) => a.type == 'home'), hasLength(1));
    expect(bloc.valgt.last, 77);
  });

  test('V1-S8-01 «Bruk posisjonen min» at an address already saved picks that place, adds nothing', () async {
    final bloc = _Bloc([_adr(1, 'home', 'Nygårdsgaten 5, 5015 Bergen'), _adr(2, 'work', 'Bryggen 11, 5003 Bergen')]);
    final r = await trykk(bloc, ' nygårdsgaten 5,  5015 Bergen ');
    expect(r.ok, isTrue);
    expect(r.lagt, isEmpty);
    expect(bloc.liste.value, hasLength(2));
    expect(bloc.valgt.last, 1);
  });

  test('V1-S8-01 a second tap at the same new place does not add it twice', () async {
    final bloc = _Bloc([_adr(1, 'home', 'Nygårdsgaten 5, 5015 Bergen')]);
    await trykk(bloc, 'Torgallmenningen 2, 5014 Bergen');
    final r = await trykk(bloc, 'Torgallmenningen 2, 5014 Bergen');
    expect(r.lagt, isEmpty);
    expect(bloc.liste.value, hasLength(2));
    expect(bloc.valgt.last, 77);
  });
}
