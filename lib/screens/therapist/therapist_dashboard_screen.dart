import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../services/auth_service.dart';
import 'dashboard_tab.dart';
import 'patients_tab.dart';
import 'simulator_tab.dart';
import 'federated_tab.dart';
import 'message_inbox_screen.dart';
import 'treatment_response_dashboard.dart';
import 'engagement_monitoring_dashboard.dart';
import 'appointments_screen.dart';
import 'real_time_alerts_center_screen.dart';
import 'treatment_report_screen.dart';
import 'engagement_reminder_stats_screen.dart';
import '../shared/profile_screen.dart';
<<<<<<< HEAD
import '../../widgets/therapist_nav_rail.dart';
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)

class TherapistDashboardScreen extends StatefulWidget {
  const TherapistDashboardScreen({super.key});

  @override
  State<TherapistDashboardScreen> createState() => _TherapistDashboardScreenState();
}

class _TherapistDashboardScreenState extends State<TherapistDashboardScreen> {
  int _selectedIndex = 0;

  // The intervention simulator is a developer tool: it only exists in debug
  // builds and is never part of the release therapist app.
  final List<Widget> _tabs = [
    const DashboardTab(),
    const PatientsTab(),
    const AppointmentsScreen(),
    if (kDebugMode) const SimulatorTab(),
    const FederatedTab(),
  ];

  final List<NavigationRailDestination> _destinations = [
    const NavigationRailDestination(
      icon: Icon(Icons.dashboard),
      label: Text('Dashboard'),
    ),
    const NavigationRailDestination(
      icon: Icon(Icons.people),
      label: Text('Patients'),
    ),
    const NavigationRailDestination(
      icon: Icon(Icons.calendar_today),
      label: Text('Appointments'),
    ),
    if (kDebugMode)
      const NavigationRailDestination(
        icon: Icon(Icons.science),
        label: Text('Simulator (debug)'),
      ),
    const NavigationRailDestination(
      icon: Icon(Icons.hub),
      label: Text('Network'),
    ),
  ];

  Future<void> _handleQuickAction(String action) async {
    switch (action) {
      case 'invite':
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: AppTheme.cardDark,
            contentPadding: const EdgeInsets.all(12),
            content: const SizedBox(width: 420, child: TherapistInviteCodeCard()),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
            ],
          ),
        );
        break;
      case 'alerts':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const RealTimeAlertsCenterScreen(),
          ),
        );
        break;
      case 'reports':
        await _showPatientsForReports();
        break;
      case 'analytics':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const EngagementReminderStatsScreen(),
          ),
        );
        break;
      case 'profile':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const ProfileScreen()),
        );
        break;
<<<<<<< HEAD
      case 'treatment':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const TreatmentResponseDashboard(),
          ),
        );
        break;
      case 'engagement':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const EngagementMonitoringDashboard(),
          ),
        );
        break;
      case 'inbox':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const MessageInboxScreen()),
        );
        break;
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
      case 'logout':
        await _logout();
        break;
    }
  }

<<<<<<< HEAD
  // Bottom-navigation labels are much narrower than the rail's, so the
  // clinician shell uses short names when the window is phone-sized.
  static String _barLabel(String railLabel) {
    switch (railLabel) {
      case 'Dashboard':
        return 'Home';
      case 'Appointments':
        return 'Visits';
      case 'Simulator (debug)':
        return 'Simulator';
      default:
        return railLabel;
    }
  }

  List<NavigationDestination> get _barDestinations => _destinations.map((d) {
        final label = d.label;
        final text = label is Text ? (label.data ?? '') : '';
        return NavigationDestination(
          icon: d.icon,
          selectedIcon: d.selectedIcon,
          label: _barLabel(text),
        );
      }).toList();

  @override
  Widget build(BuildContext context) {
    // Below this width a permanent side rail leaves no room for clinical
    // content, so the shell switches to bottom navigation + a compact app bar.
    final isNarrow = MediaQuery.sizeOf(context).width < 760;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppTheme.cardDark,
        title: Text(isNarrow ? 'Therapist' : 'Therapist Dashboard'),
        actions: [
          if (!isNarrow) ...[
            IconButton(
              icon: const Icon(Icons.dashboard_customize_rounded),
              tooltip: 'Treatment Response Dashboard',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const TreatmentResponseDashboard(),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.people_outline_rounded),
              tooltip: 'Engagement Monitoring',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const EngagementMonitoringDashboard(),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.mail),
              tooltip: 'Message Inbox',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const MessageInboxScreen(),
                ),
              ),
            ),
          ],
=======
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Therapist Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.dashboard_customize_rounded),
            tooltip: 'Treatment Response Dashboard',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const TreatmentResponseDashboard(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.people_outline_rounded),
            tooltip: 'Engagement Monitoring',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const EngagementMonitoringDashboard(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.mail),
            tooltip: 'Message Inbox',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const MessageInboxScreen(),
              ),
            ),
          ),
>>>>>>> c33b9b9 (Add MindTwin prototype)
          PopupMenuButton<String>(
            tooltip: 'More actions',
            icon: const Icon(Icons.more_vert_rounded),
            color: AppTheme.cardDark,
            onSelected: _handleQuickAction,
            itemBuilder: (context) => [
<<<<<<< HEAD
              if (isNarrow) ...[
                PopupMenuItem<String>(
                  value: 'treatment',
                  child: Row(
                    children: [
                      Icon(Icons.dashboard_customize_rounded, color: AppColors.ink70, size: 18),
                      const SizedBox(width: 10),
                      Text('Treatment Response', style: TextStyle(color: AppColors.ink)),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'engagement',
                  child: Row(
                    children: [
                      Icon(Icons.people_outline_rounded, color: AppColors.ink70, size: 18),
                      const SizedBox(width: 10),
                      Text('Engagement Monitoring', style: TextStyle(color: AppColors.ink)),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'inbox',
                  child: Row(
                    children: [
                      Icon(Icons.mail, color: AppColors.ink70, size: 18),
                      const SizedBox(width: 10),
                      Text('Message Inbox', style: TextStyle(color: AppColors.ink)),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
              ],
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
              PopupMenuItem<String>(
                value: 'invite',
                child: Row(
                  children: [
                    Icon(Icons.qr_code_rounded, color: AppColors.ink70, size: 18),
                    SizedBox(width: 10),
                    Text('Your Invite Code', style: TextStyle(color: AppColors.ink)),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'alerts',
                child: Row(
                  children: [
                    Icon(Icons.notifications_active_rounded, color: AppColors.ink70, size: 18),
                    SizedBox(width: 10),
                    Text('Real-Time Alerts', style: TextStyle(color: AppColors.ink)),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'reports',
                child: Row(
                  children: [
                    Icon(Icons.description_rounded, color: AppColors.ink70, size: 18),
                    SizedBox(width: 10),
                    Text('Clinical Reports', style: TextStyle(color: AppColors.ink)),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'analytics',
                child: Row(
                  children: [
                    Icon(Icons.analytics_rounded, color: AppColors.ink70, size: 18),
                    SizedBox(width: 10),
                    Text('Reminder Analytics', style: TextStyle(color: AppColors.ink)),
                  ],
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem<String>(
                value: 'profile',
                child: Row(
                  children: [
                    Icon(Icons.person_outline_rounded, color: AppColors.ink70, size: 18),
                    SizedBox(width: 10),
                    Text('Profile', style: TextStyle(color: AppColors.ink)),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, color: Colors.redAccent, size: 18),
                    SizedBox(width: 10),
                    Text('Logout', style: TextStyle(color: Colors.redAccent)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
<<<<<<< HEAD
      bottomNavigationBar: isNarrow
          ? NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) {
                setState(() {
                  _selectedIndex = index;
                });
              },
              backgroundColor: AppTheme.cardDark,
              indicatorColor: AppTheme.primaryIndigo.withValues(alpha: 0.3),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: _barDestinations,
            )
          : null,
      body: isNarrow
          ? SafeArea(child: _tabs[_selectedIndex])
          : Row(
              children: [
                // Adaptive rail: scrolls its destinations on short windows
                // instead of throwing a "bottom overflowed" error.
                TherapistNavRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (index) {
                    setState(() {
                      _selectedIndex = index;
                    });
                  },
                  destinations: _destinations,
                  onLogout: _logout,
                ),
                const VerticalDivider(thickness: 1, width: 1),
                // Main Content
                Expanded(
                  child: _tabs[_selectedIndex],
                ),
              ],
            ),
=======
      body: Row(
        children: [
          // Navigation Rail for Web/Desktop
          NavigationRail(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() {
                _selectedIndex = index;
              });
            },
            backgroundColor: AppTheme.cardDark,
            indicatorColor: AppTheme.primaryIndigo.withValues(alpha: 0.3),
            leading: Padding(
              padding: EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Icon(
                    Icons.psychology,
                    size: 40,
                    color: AppTheme.primaryIndigo,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'MindTwin',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryIndigo,
                    ),
                  ),
                ],
              ),
            ),
            trailing: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Divider(color: AppColors.ink12, height: 12),
                  IconButton(
                    onPressed: _logout,
                    icon: const Icon(Icons.logout_rounded),
                    tooltip: 'Logout',
                    color: Colors.redAccent,
                  ),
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
            destinations: _destinations,
          ),
          const VerticalDivider(thickness: 1, width: 1),
          // Main Content
          Expanded(
            child: _tabs[_selectedIndex],
          ),
        ],
      ),
>>>>>>> c33b9b9 (Add MindTwin prototype)
    );
  }

  Future<void> _logout() async {
    final authService = AuthService();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout?'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.riskRed,
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await authService.logout();
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil(
          '/auth',
          (route) => false,
        );
      }
    }
  }

  Future<void> _showPatientsForReports() async {
    final therapistId = AuthService().currentUserId;
    if (therapistId == null) return;
    // The therapist's own roster from Firestore (never local SQLite).
    List<_RosterEntry> patients;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where('therapistId', isEqualTo: therapistId)
          .where('role', isEqualTo: 'patient')
          .get();
      patients = snap.docs
          .map((d) => _RosterEntry(d.id, (d.data()['name'] ?? 'Unnamed Patient').toString()))
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load patients: $error'), backgroundColor: AppTheme.riskRed),
      );
      return;
    }
    if (!mounted) return;

    if (patients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No patients found.')),
      );
      return;
    }

    final selected = await showDialog<_RosterEntry>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Generate Report For'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: patients
                .map(
                  (patient) => ListTile(
                    title: Text(patient.name),

                    onTap: () => Navigator.pop(context, patient),
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );

    if (selected != null && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => TreatmentReportScreen(
            patientId: selected.id,
            patientName: selected.name,
          ),
        ),
      );
    }
  }
}

class _RosterEntry {
  final String id;
  final String name;

  const _RosterEntry(this.id, this.name);
}
