import 'package:agrolink/core/location/current_place.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el texto del encabezado depende del estado de la ubicación', () {
    expect(const CurrentPlace(PlaceStatus.ready, label: 'Valladolid, Yucatán').text, 'Valladolid, Yucatán');
    expect(const CurrentPlace(PlaceStatus.loading).text, 'Buscando tu ubicación…');
    expect(const CurrentPlace(PlaceStatus.noPermission).text, 'Activar ubicación');
    expect(const CurrentPlace(PlaceStatus.serviceOff).text, 'Enciende tu ubicación');
    // Ya no hay un municipio fijo.
    expect(const CurrentPlace(PlaceStatus.unknown).text, isNot(contains('Tizimín')));
  });
}
