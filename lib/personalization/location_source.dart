import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum LocationStatus { ok, denied, deniedForever, serviceOff, unavailable }

class LocationFix {
  const LocationFix(this.lat, this.lng);
  final double lat;
  final double lng;
}

class LocationOutcome {
  const LocationOutcome(this.status, [this.fix]);
  final LocationStatus status;
  final LocationFix? fix;
}

/// Where the device is, as precisely as a region lookup needs and no more.
abstract class LocationSource {
  /// [prompt] allows showing the system permission dialog. Without it the
  /// source only reports a position when permission is already granted.
  Future<LocationOutcome> coarse({required bool prompt});
}

/// Low-accuracy fix from the platform. Prefers the cached position so no
/// radio is switched on when a recent one exists.
class DeviceLocationSource implements LocationSource {
  const DeviceLocationSource();

  static const _maxCachedAge = Duration(days: 2);

  @override
  Future<LocationOutcome> coarse({required bool prompt}) async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && prompt) {
        permission = await Geolocator.requestPermission();
      }
      switch (permission) {
        case LocationPermission.denied:
          return const LocationOutcome(LocationStatus.denied);
        case LocationPermission.deniedForever:
          return const LocationOutcome(LocationStatus.deniedForever);
        case LocationPermission.unableToDetermine:
          return const LocationOutcome(LocationStatus.unavailable);
        case LocationPermission.whileInUse:
        case LocationPermission.always:
          break;
      }

      final last = await Geolocator.getLastKnownPosition();
      if (last != null &&
          DateTime.now().difference(last.timestamp) < _maxCachedAge) {
        return LocationOutcome(
          LocationStatus.ok,
          LocationFix(last.latitude, last.longitude),
        );
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationOutcome(LocationStatus.serviceOff);
      }
      final now = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 8),
        ),
      );
      return LocationOutcome(
        LocationStatus.ok,
        LocationFix(now.latitude, now.longitude),
      );
    } catch (e) {
      debugPrint('Location unavailable: $e');
      return const LocationOutcome(LocationStatus.unavailable);
    }
  }
}
