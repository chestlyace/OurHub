import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import 'api_client.dart';

final apiClientProvider = Provider<Dio>((ref) {
  return createApiDio(
    onSessionExpired: () => ref.read(authStateProvider.notifier).refresh(),
  );
});
