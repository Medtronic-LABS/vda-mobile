import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// online · offline · restored (shown for 6 s after the connection comes back), as in the PWA
/// (VdaTab.tsx:89-90, 147-162).
enum NetworkState { online, offline, restored }

final networkStatusProvider = NotifierProvider<NetworkStatusController, NetworkState>(NetworkStatusController.new);

/// Watches the phone's connection and drives the amber "no internet" message in the chat.
class NetworkStatusController extends Notifier<NetworkState> {
  static const restoredDuration = Duration(seconds: 6);

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _restoredTimer;

  @override
  NetworkState build() {
    ref.onDispose(() {
      _subscription?.cancel();
      _restoredTimer?.cancel();
    });
    Future.microtask(_start);
    return NetworkState.online;
  }

  static bool _isOffline(List<ConnectivityResult> results) =>
      results.isEmpty || results.every((result) => result == ConnectivityResult.none);

  Future<void> _start() async {
    try {
      final connectivity = Connectivity();
      if (_isOffline(await connectivity.checkConnectivity())) state = NetworkState.offline;
      _subscription = connectivity.onConnectivityChanged.listen(_onChanged);
    } catch (_) {
      // No connectivity plugin (for example in tests): stay "online".
    }
  }

  void _onChanged(List<ConnectivityResult> results) {
    _restoredTimer?.cancel();
    if (_isOffline(results)) {
      state = NetworkState.offline;
    } else if (state == NetworkState.offline) {
      state = NetworkState.restored;
      _restoredTimer = Timer(restoredDuration, () => state = NetworkState.online);
    }
  }
}
