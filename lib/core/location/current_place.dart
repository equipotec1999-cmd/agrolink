import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'device_location.dart';
import 'reverse_geocode.dart';

enum PlaceStatus { loading, ready, noPermission, blocked, serviceOff, unknown }

/// Dónde está el teléfono ahora, en palabras («Tizimín, Yucatán»), para el encabezado del inicio.
class CurrentPlace {
  const CurrentPlace(this.status, {this.label, this.position});
  final PlaceStatus status;
  final String? label;
  final Position? position;

  /// Texto corto para mostrar.
  String get text => switch (status) {
        PlaceStatus.loading => 'Buscando tu ubicación…',
        PlaceStatus.ready => label ?? 'Ubicación actual',
        PlaceStatus.noPermission => 'Activar ubicación',
        PlaceStatus.blocked => 'Permitir ubicación',
        PlaceStatus.serviceOff => 'Enciende tu ubicación',
        PlaceStatus.unknown => 'Ubicación no disponible',
      };
}

/// Sigue la ubicación real mientras la app está abierta: la toma al entrar y la vuelve a
/// convertir en municipio cada vez que el teléfono se mueve más de 1 km.
class CurrentPlaceController extends Notifier<CurrentPlace> {
  StreamSubscription<Position>? _sub;
  Position? _geocodedAt;

  @override
  CurrentPlace build() {
    ref.onDispose(() => _sub?.cancel());
    Future.microtask(() => _start(askPermission: false));
    return const CurrentPlace(PlaceStatus.loading);
  }

  /// Al tocar el texto: pide permiso, o abre los ajustes si está bloqueado o apagado.
  Future<void> request() async {
    switch (state.status) {
      case PlaceStatus.serviceOff:
        await Geolocator.openLocationSettings();
      case PlaceStatus.blocked:
        await Geolocator.openAppSettings();
      default:
        break;
    }
    state = CurrentPlace(PlaceStatus.loading, label: state.label, position: state.position);
    await _start(askPermission: true);
  }

  Future<void> _start({required bool askPermission}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (ref.mounted) state = const CurrentPlace(PlaceStatus.serviceOff);
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && askPermission) {
        permission = await Geolocator.requestPermission();
      }
      if (!ref.mounted) return;
      if (permission == LocationPermission.deniedForever) {
        state = const CurrentPlace(PlaceStatus.blocked);
        return;
      }
      if (permission == LocationPermission.denied) {
        state = const CurrentPlace(PlaceStatus.noPermission);
        return;
      }

      // Primero la última conocida (instantánea) y luego la real.
      final last = await DeviceLocation.lastKnown();
      if (last != null) await _update(last);
      final now = await DeviceLocation.current();
      if (now != null) {
        await _update(now);
      } else if (last == null && ref.mounted) {
        state = const CurrentPlace(PlaceStatus.unknown);
      }

      _sub ??= Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, distanceFilter: 1000),
      ).listen(_update, onError: (_) {});
    } catch (_) {
      if (ref.mounted && state.status == PlaceStatus.loading) state = const CurrentPlace(PlaceStatus.unknown);
    }
  }

  Future<void> _update(Position p) async {
    // Solo se vuelve a preguntar el nombre si se movió más de 1 km (Nominatim pide no abusar).
    final prev = _geocodedAt;
    if (prev != null &&
        state.status == PlaceStatus.ready &&
        DeviceLocation.distanceKm(prev.latitude, prev.longitude, p.latitude, p.longitude) < 1) {
      state = CurrentPlace(PlaceStatus.ready, label: state.label, position: p);
      return;
    }
    final place = await reverseGeocode(p.latitude, p.longitude);
    if (!ref.mounted) return;
    final label = [place?.municipality, place?.state].whereType<String>().join(', ');
    if (label.isNotEmpty) _geocodedAt = p;
    state = CurrentPlace(
      PlaceStatus.ready,
      label: label.isEmpty ? (state.label ?? 'Ubicación actual') : label,
      position: p,
    );
  }
}

final currentPlaceProvider = NotifierProvider<CurrentPlaceController, CurrentPlace>(CurrentPlaceController.new);
