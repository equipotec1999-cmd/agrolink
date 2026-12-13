import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/listing_repository.dart';
import '../domain/listing.dart';

final feedProvider = FutureProvider<List<Listing>>(
  (ref) => ref.watch(listingRepositoryProvider).feed(),
);

final listingByIdProvider = FutureProvider.family<Listing?, String>(
  (ref, id) => ref.watch(listingRepositoryProvider).byId(id),
);

/// Publicaciones activas de un usuario (perfil público).
final sellerListingsProvider = FutureProvider.autoDispose.family<List<Listing>, String>(
  (ref, sellerId) => ref.watch(listingRepositoryProvider).bySeller(sellerId),
);

/// Los dos carruseles de Inicio: «Destacados» (pagados) y «Tops de la semana» (por mérito).
final weeklyProvider = FutureProvider<({List<Listing> featured, List<Listing> topWeek})>(
  (ref) => ref.watch(listingRepositoryProvider).weekly(),
);

/// Recomendados al final del detalle de una publicación.
final recommendedProvider = FutureProvider.autoDispose.family<List<Listing>, String>(
  (ref, listingId) => ref.watch(listingRepositoryProvider).recommended(listingId),
);
