import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// App-wide realtime connectivity state.
///
/// Firestore keeps working while offline (its local cache serves reads and
/// queues writes), so the UI must never *look* live when it is not. This
/// service exposes a single boolean that the shell uses to show an honest
/// "offline / reconnecting" banner until the device has a network again.
///
/// It is intentionally lightweight: one platform connectivity subscription for
/// the lifetime of the app, no polling and no extra Firestore reads.
class RealtimeStatusService extends ChangeNotifier {
  RealtimeStatusService._();
  static final RealtimeStatusService instance = RealtimeStatusService._();

  StreamSubscription<ConnectivityResult>? _subscription;
  bool _started = false;
  bool _online = true;

  bool get isOnline => _online;
  bool get isOffline => !_online;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      final initial = await Connectivity().checkConnectivity();
      _setOnline(_hasNetwork(initial));
      _subscription = Connectivity()
          .onConnectivityChanged
          .listen((result) => _setOnline(_hasNetwork(result)));
    } catch (error) {
      // Platform channel unavailable (tests, unsupported platform): assume
      // online rather than showing a permanent false alarm.
      debugPrint('RealtimeStatusService unavailable: $error');
    }
  }

  void _setOnline(bool value) {
    if (_online == value) return;
    _online = value;
    notifyListeners();
  }

  static bool _hasNetwork(ConnectivityResult result) =>
      result != ConnectivityResult.none;

  @override
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }
}
