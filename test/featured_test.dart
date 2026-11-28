import 'package:agrolink/features/featured/data/featured_repository.dart';
import 'package:agrolink/features/search/data/user_search_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('precio de destacar: 20 el primer día, 1 peso menos cada día, mínimo 8', () {
    expect(FeaturedPricing.total(1), 20);
    expect(FeaturedPricing.total(2), 39);
    expect(FeaturedPricing.total(3), 57);
    expect(FeaturedPricing.total(4), 74);
    expect(FeaturedPricing.dayPrice(13), 8);
    expect(FeaturedPricing.dayPrice(30), 8);
    expect(FeaturedPricing.total(15), 174 + 8 * 3);
    expect(FeaturedPricing.savings(3), 3);
  });

  test('lee resultados de búsqueda de perfiles', () {
    final u = UserSearchResult.fromJson({
      'id': 4,
      'name': 'Ana Pech',
      'state': 'Yucatán',
      'municipality': 'Espita',
      'is_verified': true,
      'is_featured': true,
      'listings_count': 3,
    });
    expect(u.id, '4');
    expect(u.initials, 'AP');
    expect(u.place, 'Espita, Yucatán');
    expect(u.featured, isTrue);
    expect(u.listingsCount, 3);
  });

  test('solicitud de destacado', () {
    final r = FeaturedRequestItem.fromJson({
      'id': 9, 'type': 'listing', 'listing_id': 12, 'listing_title': 'Becerros', 'days': 2, 'amount': 59, 'status': 'pendiente_pago',
    });
    expect(r.isProfile, isFalse);
    expect(r.listingId, '12');
    expect(r.amount, 59);
  });
}
