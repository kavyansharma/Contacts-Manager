import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connectivity_service.dart';

/// Streams live network connectivity (`true` = online, `false` = offline),
/// emitting the current status immediately on subscription.
final connectivityStreamProvider = StreamProvider<bool>((ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield await service.isConnected;
  yield* service.onConnectivityChanged;
});

/// Convenience synchronous connectivity state derived from [connectivityStreamProvider].
///
/// Defaults to `true` until the first connectivity check resolves so startup
/// does not flash a false offline banner.
final isOnlineProvider = Provider<bool>((ref) {
  return ref.watch(connectivityStreamProvider).asData?.value ?? true;
});
