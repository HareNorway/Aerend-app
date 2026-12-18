import 'package:location/location.dart';

import 'utils.dart';

class GetLocationUtils {
  Location location = Location();
  LocationData? locationData;
  String? address;

  getLocationUtils(
      Function(LocationData locationData) onLocationDataGet, Function(LocationData locationData, String address) onLocationDataGetWithAddress,
      {bool getForceFully = false, bool isGetAddress = true, void Function()? onIngen}) async {
    if (!getForceFully && locationData != null && address != null) {
      onLocationDataGet(locationData!);
      onLocationDataGetWithAddress(locationData!, address!);
      return;
    }
    bool serviceEnabled;
    PermissionStatus permissionGranted;
    serviceEnabled = await location.serviceEnabled();
    if (!serviceEnabled) {
      serviceEnabled = await location.requestService();
      if (!serviceEnabled) {
        onIngen?.call();
        return;
      }
    }

    permissionGranted = await location.hasPermission();
    if (permissionGranted == PermissionStatus.denied) {
      permissionGranted = await location.requestPermission();
    }
    // V1-L-03: «Don't Allow» for good (deniedForever) used to fall through to
    // [fetchCurrentLocation], which retried every 2 s for ever; and every
    // «no» returned without a word, so the caller waited for ever.
    if (permissionGranted != PermissionStatus.granted && permissionGranted != PermissionStatus.grantedLimited) {
      onIngen?.call();
      return;
    }

    final LocationData? l = await fetchCurrentLocation(location);
    if (l == null) {
      onIngen?.call();
      return;
    }
    locationData = l;
    onLocationDataGet(l);
    if (isGetAddress) {
      try {
        getStringAddress(l.latitude!, l.longitude!).then((addressLine) {
          address = addressLine;
          onLocationDataGetWithAddress(l, addressLine);
        });
      } catch (e) {
        getStringAddress(l.latitude!, l.longitude!).then((addressLine) {
          address = addressLine;
          onLocationDataGetWithAddress(l, addressLine);
        });
      }
    } else {
      onLocationDataGetWithAddress(l, address ?? "");
    }
  }

  /// Tries for a fix up to [forsok] times, 2 s each (a phone's first fix
  /// indoors can take a while); null when none came.
  Future<LocationData?> fetchCurrentLocation(Location location, {int forsok = 8}) async {
    LocationData? l;
    try {
      l = await Future.any<LocationData?>([
        location.getLocation(),
        Future.delayed(const Duration(seconds: 2), () => null),
      ]);
    } catch (_) {}
    if (l != null || forsok <= 1) return l;
    return fetchCurrentLocation(location, forsok: forsok - 1);
  }
}
