import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Adaptive vertical navigation rail for the clinician workspace.
///
/// Standard `NavigationRail` silently overflows ("BOTTOM OVERFLOWED") when the
/// window is shorter than its leading + destinations + trailing column (small
/// laptops, split-screen browsers, a phone-sized web window). This rail:
///   * scrolls its destinations when vertical space runs out, and
///   * drops the branding/logout captions on short screens so the tappable
///     items and their labels are never clipped.
class TherapistNavRail extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationRailDestination> destinations;
  final VoidCallback onLogout;

  const TherapistNavRail({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 640;
        return NavigationRail(
          selectedIndex: selectedIndex,
          onDestinationSelected: onDestinationSelected,
          backgroundColor: AppTheme.cardDark,
          indicatorColor: AppTheme.primaryIndigo.withValues(alpha: 0.3),
          scrollable: true,
          leading: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 8,
              vertical: compact ? 4 : 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.psychology,
                  size: compact ? 30 : 40,
                  color: AppTheme.primaryIndigo,
                ),
                if (!compact) ...[
                  const SizedBox(height: 8),
                  Text(
                    'MindTwin',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryIndigo,
                    ),
                  ),
                ],
              ],
            ),
          ),
          trailing: Padding(
            padding: EdgeInsets.only(bottom: compact ? 4 : 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Divider(color: AppColors.ink12, height: 12),
                IconButton(
                  onPressed: onLogout,
                  icon: const Icon(Icons.logout_rounded),
                  tooltip: 'Logout',
                  color: Colors.redAccent,
                ),
                if (!compact)
                  const Text(
                    'Logout',
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          labelType: NavigationRailLabelType.all,
          destinations: destinations,
        );
      },
    );
  }
}
