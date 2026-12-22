import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' as geo;

import '../domain/store.dart' show Position;

enum LocationAccess { granted, ask, blocked, off }

/// Where the phone is, only when the person asks for shops nearby. Never in the background.
abstract interface class PhoneLocation {
  /// What is possible now, without asking anything.
  Future<LocationAccess> access();

  /// Shows the system question.
  Future<LocationAccess> request();
  Future<Position> current();
  Future<void> openSettings();
}

class DeviceLocation implements PhoneLocation {
  LocationAccess _read(geo.LocationPermission permission) => switch (permission) {
    geo.LocationPermission.always || geo.LocationPermission.whileInUse => LocationAccess.granted,
    geo.LocationPermission.deniedForever => LocationAccess.blocked,
    _ => LocationAccess.ask,
  };

  @override
  Future<LocationAccess> access() async => _on(_read(await geo.Geolocator.checkPermission()));

  @override
  Future<LocationAccess> request() async => _on(_read(await geo.Geolocator.requestPermission()));

  Future<LocationAccess> _on(LocationAccess access) async =>
      access == LocationAccess.granted && !await geo.Geolocator.isLocationServiceEnabled()
      ? LocationAccess.off
      : access;

  @override
  Future<Position> current() async {
    // A recent answer is plenty for shops around, and costs no battery.
    final last = await geo.Geolocator.getLastKnownPosition();
    final recent = last != null && DateTime.now().difference(last.timestamp).inMinutes.abs() < 15;
    final p = recent
        ? last
        : await geo.Geolocator.getCurrentPosition(
            locationSettings: const geo.LocationSettings(
              accuracy: geo.LocationAccuracy.low,
              timeLimit: Duration(seconds: 15),
            ),
          );
    return (lat: p.latitude, lng: p.longitude);
  }

  @override
  Future<void> openSettings() async {
    if (await geo.Geolocator.isLocationServiceEnabled()) {
      await geo.Geolocator.openAppSettings();
    } else {
      await geo.Geolocator.openLocationSettings();
    }
  }
}

final phoneLocationProvider = Provider<PhoneLocation>((ref) => DeviceLocation());
