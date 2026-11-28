import 'package:agrolink/features/profile/data/public_profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lee el perfil público de la API', () {
    final p = PublicProfile.fromJson({
      'id': 7,
      'name': 'Adán Ancona',
      'avatar_url': null,
      'bio': '  Ganado brahman  ',
      'state': 'Yucatán',
      'municipality': 'Tizimín',
      'is_verified': true,
      'member_since': 2026,
      'completed_operations': 3,
      'reviews_count': 2,
      'average': '4.50',
      'listings_count': 5,
    });
    expect(p.id, '7');
    expect(p.initials, 'AA');
    expect(p.place, 'Tizimín, Yucatán');
    expect(p.bio, 'Ganado brahman');
    expect(p.verified, isTrue);
    expect(p.average, 4.5);
    expect(p.listingsCount, 5);
  });

  test('perfil sin datos opcionales', () {
    final p = PublicProfile.fromJson({'id': 1, 'name': ''});
    expect(p.name, 'Usuario');
    expect(p.place, '');
    expect(p.memberSince, isNull);
  });
}
