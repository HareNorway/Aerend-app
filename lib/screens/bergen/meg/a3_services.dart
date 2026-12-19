import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../../utils/shared_pref_utill.dart';

import '../../../data/aegil/aegil_app_repo.dart';
import '../../../data/aegil/aegil_repo.dart';
import '../../../data/points/points_app_repo.dart';
import '../../../data/points/points_rules.dart';
import '../../../networking/ops/ops_customer_api.dart';
import '../../../networking/ops/ops_kasse_api.dart';
import '../../common/manageAddress/manage_address_dl.dart';
import '../../common/manageAddress/manage_address_repo.dart';
import '../../common/manageCard/manage_card_dl.dart';
import '../../common/manageCard/manage_card_repo.dart';

/// The agil-3 screens resolve their data sources here so widget tests can
/// swap in fakes without threading constructors through named routes.
abstract final class A3Services {
  static PointsAppApi Function() points = () => PointsAppRepo();
  static AegilAppApi Function() aegil = () => AegilAppRepo();
  static AegilRepo Function() aegilRepo = () => AegilRepo();

  /// "Roligere bevegelse" (Konto): honoured by every agil-3 screen through
  /// [A3Motion] until agil-1 lifts it into the app-wide MediaQuery.
  static final ValueNotifier<bool> reducedMotion = ValueNotifier<bool>(false);

  /// The Meg rows "Adresser" and "Betaling" read one line each from the
  /// legacy address and card lists (agil-4); tests swap these.
  static Future<String?> Function() addressLine = _defaultAddressLine;
  static Future<String?> Function() paymentLine = _defaultPaymentLine;
  static Future<List<String>> Function() addresses = _defaultAddresses;
  static Future<List<String>> Function() cards = _defaultCards;

  /// Konto lists the saved addresses whole (type, flat, landmark) so a
  /// radio can pick the delivery address the way Velg leveringsadresse does.
  static Future<List<AddressListItem>> Function() addressList = _defaultAddressList;

  /// `points/rules` (Slik får du poeng, Bergen Step 8).
  static Future<PointsRules?> Function() rules = () => OpsCustomerApi().rules();

  /// V2-NET-02: Meg's order rows, or null when the server did not answer — «no orders» is an answer, «offline» is
  /// not (as Hjem's saved state, perf review C4).
  static Future<List<Map<String, dynamic>>?> Function() orders = _defaultOrders;

  /// Customer Step 8: the Vipps redirect for an order the weekly checkout
  /// placed (the basket's own path, `OpsKasseApi.vippsRedirect`).
  static Future<String?> Function(int orderId) vippsUrl = (id) => OpsKasseApi().vippsRedirect(id);

  /// Customer Step 9 (C3): the photo for «Bestill fra bilde» — the camera,
  /// the library when there is none (the simulator). The path, or null.
  static Future<String?> Function() velgBilde = _defaultVelgBilde;

  @visibleForTesting
  static void reset() {
    points = () => PointsAppRepo();
    aegil = () => AegilAppRepo();
    aegilRepo = () => AegilRepo();
    reducedMotion.value = false;
    addressLine = _defaultAddressLine;
    paymentLine = _defaultPaymentLine;
    addresses = _defaultAddresses;
    cards = _defaultCards;
    addressList = _defaultAddressList;
    rules = () => OpsCustomerApi().rules();
    orders = _defaultOrders;
    vippsUrl = (id) => OpsKasseApi().vippsRedirect(id);
    velgBilde = _defaultVelgBilde;
  }
}

Future<List<Map<String, dynamic>>?> _defaultOrders() async {
  final json = await OpsCustomerApi().ordersJson(limit: 50);
  return json == null ? null : OpsCustomerApi.ordersOf(json);
}

Future<List<AddressListItem>> _defaultAddressList() async =>
    AddressListPojo.fromJson(await ManageAddressRepo().callAddressListApi()).addressList.where((a) => a.address.trim().isNotEmpty).toList();

Future<List<String>> _defaultAddresses() async {
  final pojo = AddressListPojo.fromJson(await ManageAddressRepo().callAddressListApi());
  return [
    for (final a in pojo.addressList)
      if (a.address.trim().isNotEmpty) a.flatNo.trim().isEmpty ? a.address : '${a.address}, ${a.flatNo.trim()}',
  ];
}

Future<List<String>> _defaultCards() async {
  final model = CardModel.fromJson(await ManageCardRepo().getCardList());
  return [
    for (final c in model.cardList)
      if (c.cardNumber.replaceAll(RegExp(r'\D'), '').length >= 4) 'Visa •• ${c.cardNumber.replaceAll(RegExp(r'\D'), '').substring(c.cardNumber.replaceAll(RegExp(r'\D'), '').length - 4)}',
  ];
}

/// Meg's «Adresser» line: the delivery address (the one Konto's radio and
/// Velg leveringsadresse pick), street only — the prototype's «Nygårdsgaten 5
/// · bare for deg».
Future<String?> _defaultAddressLine() async {
  final pojo = AddressListPojo.fromJson(await ManageAddressRepo().callAddressListApi());
  final list = pojo.addressList.where((a) => a.address.trim().isNotEmpty).toList();
  if (list.isEmpty) return null;
  final id = prefGetInt(prefNewDeliveryAddressId);
  final valgt = list.where((a) => a.addressId == id).firstOrNull ?? list.first;
  return valgt.address.split(',').first.trim();
}

Future<String?> _defaultPaymentLine() async {
  final model = CardModel.fromJson(await ManageCardRepo().getCardList());
  final first = model.cardList.firstOrNull;
  if (first == null) return null;
  final digits = first.cardNumber.replaceAll(RegExp(r'\D'), '');
  return digits.length >= 4 ? 'Visa •• ${digits.substring(digits.length - 4)}' : null;
}

/// Runs [f] and turns any failure — including a synchronous throw from an
/// uninitialised global such as the prefs — into `null`, so a screen can
/// always build its first frame.
Future<T?> a3Try<T>(Future<T?> Function() f) async {
  try {
    return await f();
  } catch (_) {
    return null;
  }
}

/// A pref read that returns '' instead of throwing before prefs are ready.
String a3Pref(String key) {
  try {
    return prefGetString(key);
  } catch (_) {
    return '';
  }
}

Future<String?> _defaultVelgBilde() async {
  final picker = ImagePicker();
  try {
    final f = await picker.pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 85);
    if (f != null) return f.path;
  } catch (_) {
    // No camera (the simulator): the library.
  }
  try {
    final f = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    return f?.path;
  } catch (_) {
    return null;
  }
}
