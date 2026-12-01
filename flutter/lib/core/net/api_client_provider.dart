import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';
import 'api_client.dart';

final Provider<ApiClient> apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    getToken: () => ref.read(authControllerProvider)?.token,
    refresh: (staleToken) => ref
        .read(authControllerProvider.notifier)
        .refresh(staleToken: staleToken),
    onAuthFailed: () => ref.read(authControllerProvider.notifier).clearLocal(),
  );
});
