import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../services/realtime_status_service.dart';

/// Wraps the app shell with an honest realtime status banner.
///
/// While the device has no network the banner stays pinned above the app bar.
/// Firestore continues to serve cached data and queues writes, so this tells
/// the user what is happening instead of letting stale data look live.
class RealtimeStatusBanner extends StatelessWidget {
  final Widget child;

  const RealtimeStatusBanner({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: RealtimeStatusService.instance,
      builder: (context, _) {
        final offline = RealtimeStatusService.instance.isOffline;
        return Column(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: offline
                  ? const _OfflineBar(key: ValueKey('offline'))
                  : const SizedBox.shrink(key: ValueKey('online')),
            ),
            Expanded(child: child),
          ],
        );
      },
    );
  }
}

class _OfflineBar extends StatelessWidget {
  const _OfflineBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.riskRed,
      child: SafeArea(
        bottom: false,
        child: Semantics(
          liveRegion: true,
          label: 'You are offline. Changes are saved on this device and will '
              'sync automatically when the connection returns.',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(Icons.cloud_off_rounded, size: 18, color: Colors.white),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Offline — changes are saved and will sync automatically',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
