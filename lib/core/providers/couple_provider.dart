import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/couple_repository.dart';
import '../../features/auth/domain/models.dart';
import 'auth_provider.dart';

final coupleWithUserProvider = FutureProvider<CoupleWithUser?>((ref) async {
  // Asking without a session is refused, and would sign out the next person.
  final userId = ref.watch(authStateProvider.select((auth) => auth.userId));
  if (userId == null) return null;

  final repo = ref.read(coupleRepositoryProvider);
  final cached = await repo.takeCached();
  if (cached == null) return repo.getMine();

  var current = true;
  ref.onDispose(() => current = false);
  Future<void> update() async {
    try {
      final fresh = await repo.getMine();
      if (current) ref.state = AsyncData(fresh);
    } on DioException {
      // Offline. The chat connection asks again once it is back.
    }
  }

  // After this provider has returned the copy.
  Timer.run(update);
  return cached;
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
