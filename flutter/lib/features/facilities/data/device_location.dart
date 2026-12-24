import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

/// The phone's position, for "nearest hospitals first" (not in the PWA). Tests replace it.
final deviceLocationProvider = Provider<DeviceLocation>((ref) => GeolocatorDeviceLocation());

/// Why there is no position: the phone's location is off, the app may not use it (Android can still ask), the
/// patient said "Don't allow" for good (only the phone's settings can change it), or the phone found none in time.
enum LocationProblem { off, notAllowed, blocked, notFound }

/// Where the phone is, rounded to about 100 m. Never throws: null when location is off, not allowed, or too slow,
/// and the hospital list then stays as it was (the patient's registered area).
abstract class DeviceLocation {
  /// With [ask], Android's "allow location?" question is shown if the patient was not asked yet.
  Future<RoundedPosition?> current({required bool ask});

  /// Android's question was shown in this run of the app, whatever the answer. The app asks by itself once (when it
  /// opens); after a "Don't allow" only the patient's own "Allow location" asks again.
  bool get asked;

  /// Why the last [current] gave no position; null after one that gave a position.
  LocationProblem? get problem;

  /// Opens the phone's settings where [problem] is fixed: the location switch, or this app's permission.
  Future<void> openSettings(LocationProblem problem);
}

/// The `geolocator` package. Android asks "precise or approximate?"; the patient decides. About 100 m is enough to
/// know the village (approximate, about 2 km, is not), and either way only the position rounded to about 100 m
/// leaves the phone, once, to our own server.
class GeolocatorDeviceLocation implements DeviceLocation {
  /// A position this recent is used without waking the GPS. Otherwise a new one, with GPS too
  /// (high): a village often has no Wi-Fi, and Wi-Fi and cell towers alone may find nothing. With "approximate",
  /// Android still gives only the approximate position.
  static const _recent = Duration(minutes: 15);
  static const _timeLimit = Duration(seconds: 10);

  bool _asked = false;
  LocationProblem? _problem;

  @override
  bool get asked => _asked;

  @override
  LocationProblem? get problem => _problem;

  @override
  Future<RoundedPosition?> current({required bool ask}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _problem = LocationProblem.off;
        return null;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && ask) {
        _asked = true;
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        _problem = LocationProblem.blocked;
        return null;
      }
      if (permission != LocationPermission.whileInUse && permission != LocationPermission.always) {
        _problem = LocationProblem.notAllowed;
        return null;
      }
      final last = await Geolocator.getLastKnownPosition();
      final position = last != null && DateTime.now().difference(last.timestamp) < _recent
          ? last
          : await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: _timeLimit),
            );
      _problem = null;
      return RoundedPosition.rounded(position.latitude, position.longitude, accuracyM: position.accuracy);
    } catch (_) {
      _problem = LocationProblem.notFound;
      return null; // No location: the list keeps the registered area.
    }
  }

  @override
  Future<void> openSettings(LocationProblem problem) async {
    try {
      if (problem == LocationProblem.off) {
        await Geolocator.openLocationSettings();
      } else {
        await Geolocator.openAppSettings();
      }
    } catch (_) {
      // No settings screen to open: the card stays, and "try again" is still there.
    }
  }
}
