import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/couple_repository.dart';
import '../../features/auth/domain/models.dart';

final coupleWithUserProvider = FutureProvider<CoupleWithUser?>((ref) async {
  return ref.read(coupleRepositoryProvider).getMine();
});

final coupleProvider = Provider<Couple?>((ref) {
  final coupleWithUser = ref.watch(coupleWithUserProvider);
  return coupleWithUser.valueOrNull?.couple;
});

final currentUserProvider = Provider<OurUser?>((ref) {
  final coupleWithUser = ref.watch(coupleWithUserProvider);
  return coupleWithUser.valueOrNull?.user;
});

final currentPartnerProvider = Provider<OurUser?>((ref) {
  final coupleWithUser = ref.watch(coupleWithUserProvider);
  return coupleWithUser.valueOrNull?.partner;
});
