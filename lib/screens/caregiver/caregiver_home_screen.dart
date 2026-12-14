import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../services/caregiver_service.dart';
import '../../services/emergency_contacts.dart';
import '../../services/medication_service.dart';

/// Consent-gated Caregiver / Family Companion Dashboard.
///
/// Streams only what the patient explicitly enabled: crisis alerts,
/// overall wellness summary (never private journals/AI chats), and
/// medication adherence.
class CaregiverHomeScreen extends StatelessWidget {
  const CaregiverHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email ?? '';

    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Family / Caregiver Companion'),
      ),
      body: email.isEmpty
          ? Center(
              child: Text(
                'Sign in with the email your loved one invited.',
                style: TextStyle(color: AppColors.ink70),
              ),
            )
<<<<<<< HEAD
          : Column(
              children: [
                const _VerifyEmailBanner(),
                Expanded(
                  child: StreamBuilder<List<CaregiverLink>>(
                    stream: CaregiverService.instance
                        .streamLinksForCaregiverEmail(email),
                    builder: (context, snap) {
                      if (snap.hasError) {
                        return Center(
                            child: Text('Error: ${snap.error}',
                                style: TextStyle(color: AppTheme.riskRed)));
                      }
                      if (!snap.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final links = CaregiverService.visibleLinks(snap.data!,
                          byPatient: true);
                      if (links.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'No caregiver invites found for $email.\n\n'
                              'Ask the patient to invite you under Privacy & Ethics -> Family / Caregiver Access.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.ink70),
                            ),
                          ),
                        );
                      }

                      // Prefer the deterministic active doc (<patientId>_<uid>).
                      final activeLinks = links
                          .where(
                              (l) => l.isActive && l.caregiverUid == user?.uid)
                          .toList();
                      final pendingLinks =
                          links.where((l) => l.isPending).toList();

                      return ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          ...pendingLinks
                              .map((p) => _PendingInviteCard(link: p)),
                          ...activeLinks
                              .map((link) => _CaregiverPatientCard(link: link)),
                        ],
                      );
                    },
                  ),
                ),
              ],
=======
          : StreamBuilder<List<CaregiverLink>>(
              stream: CaregiverService.instance.streamLinksForCaregiverEmail(email),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}', style: TextStyle(color: AppTheme.riskRed)));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final links = snap.data!;
                if (links.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No caregiver invites found for $email.\n\n'
                        'Ask the patient to invite you under Privacy & Consent -> Family / Caregiver Access.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.ink70),
                      ),
                    ),
                  );
                }

                // Prefer the deterministic active doc (<patientId>_<uid>) if present.
                final activeLinks = links.where((l) => l.status == 'active' && l.caregiverUid == user?.uid).toList();
                final pendingLinks = links.where((l) => l.status == 'pending').toList();

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    ...pendingLinks.map((p) => AppCard(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Invitation from ${p.patientName}',
                                style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Accept to view consented safety alerts and wellness status.',
                                style: TextStyle(color: AppColors.ink70, fontSize: 13),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.safeGreen),
                                  onPressed: () => CaregiverService.instance.acceptPendingInvite(p),
                                  icon: const Icon(Icons.check_circle_outline),
                                  label: const Text('Accept Caregiver Access'),
                                ),
                              ),
                            ],
                          ),
                        )),
                    ...activeLinks.map((link) => _CaregiverPatientCard(link: link)),
                  ],
                );
              },
>>>>>>> c33b9b9 (Add MindTwin prototype)
            ),
    );
  }
}

<<<<<<< HEAD
/// Prompts email/password caregivers to prove ownership of the invited inbox.
/// Google/Apple sign-ins arrive already verified and never see this.
class _VerifyEmailBanner extends StatefulWidget {
  const _VerifyEmailBanner();

  @override
  State<_VerifyEmailBanner> createState() => _VerifyEmailBannerState();
}

class _VerifyEmailBannerState extends State<_VerifyEmailBanner> {
  bool _busy = false;
  late bool _verified;

  @override
  void initState() {
    super.initState();
    _verified = FirebaseAuth.instance.currentUser?.emailVerified ?? true;
  }

  Future<void> _send() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => _busy = true);
    try {
      await user.sendEmailVerification();
      _snack(
          'Verification email sent. Open the link, then tap "I\'ve verified".');
    } catch (_) {
      _snack('Could not send the verification email. Please try again.',
          error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => _busy = true);
    try {
      await user.reload();
    } catch (_) {
      // Offline; fall through to the cached claim.
    }
    if (!mounted) return;
    final verified = FirebaseAuth.instance.currentUser?.emailVerified ?? false;
    setState(() {
      _verified = verified;
      _busy = false;
    });
    if (verified) {
      _snack('Email verified. You can accept invitations now.');
    } else {
      _snack('Not verified yet. Open the link in your inbox first.',
          error: true);
    }
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppTheme.riskRed : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_verified) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: AppTheme.riskRed.withValues(alpha: 0.12),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Verify your email to accept an invitation',
            style: TextStyle(
                color: AppColors.ink,
                fontWeight: FontWeight.w600,
                fontSize: 13),
          ),
          const SizedBox(height: 2),
          Text(
            "We'll email a link to "
            "${FirebaseAuth.instance.currentUser?.email ?? 'your address'}. "
            'Only the owner of this inbox can activate caregiver access.',
            style: TextStyle(color: AppColors.ink70, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: _busy ? null : _send,
                child: const Text('Resend link'),
              ),
              TextButton(
                onPressed: _busy ? null : _refresh,
                child: const Text("I've verified"),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PendingInviteCard extends StatefulWidget {
  final CaregiverLink link;
  const _PendingInviteCard({required this.link});

  @override
  State<_PendingInviteCard> createState() => _PendingInviteCardState();
}

class _PendingInviteCardState extends State<_PendingInviteCard> {
  bool _busy = false;
  String? _error;

  Future<void> _accept() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await CaregiverService.instance.acceptPendingInvite(widget.link);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
            content:
                Text('Caregiver access accepted. Shared data is now live.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is CaregiverException
            ? e.message
            : 'Could not accept the invitation. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Invitation from ${link.patientName}',
            style: TextStyle(
                color: AppColors.ink,
                fontWeight: FontWeight.bold,
                fontSize: 16),
          ),
          const SizedBox(height: 6),
          Text(
            'Sent to ${link.caregiverEmail}. Accept to view the safety alerts and '
            'wellness status the patient chose to share.',
            style: TextStyle(color: AppColors.ink70, fontSize: 13),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!,
                style: TextStyle(color: AppTheme.riskRed, fontSize: 13)),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style:
                  ElevatedButton.styleFrom(backgroundColor: AppTheme.safeGreen),
              onPressed: _busy ? null : _accept,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_circle_outline),
              label: Text(_busy ? 'Accepting…' : 'Accept Caregiver Access'),
            ),
          ),
        ],
      ),
    );
  }
}

=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
class _CaregiverPatientCard extends StatelessWidget {
  final CaregiverLink link;
  const _CaregiverPatientCard({required this.link});

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          margin: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
<<<<<<< HEAD
                    backgroundColor:
                        AppTheme.primaryIndigo.withValues(alpha: 0.25),
                    child: Icon(Icons.favorite_rounded,
                        color: AppTheme.accentCyan),
=======
                    backgroundColor: AppTheme.primaryIndigo.withValues(alpha: 0.25),
                    child: Icon(Icons.favorite_rounded, color: AppTheme.accentCyan),
>>>>>>> c33b9b9 (Add MindTwin prototype)
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(link.patientName,
<<<<<<< HEAD
                            style: TextStyle(
                                color: AppColors.ink,
                                fontWeight: FontWeight.bold,
                                fontSize: 17)),
                        Text('Consent-gated companion view',
                            style: TextStyle(
                                color: AppColors.ink60, fontSize: 12)),
=======
                            style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 17)),
                        Text('Consent-gated companion view',
                            style: TextStyle(color: AppColors.ink60, fontSize: 12)),
>>>>>>> c33b9b9 (Add MindTwin prototype)
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => EmergencyContacts.call('14416'),
                      icon: const Icon(Icons.support_agent, size: 18),
                      label: const Text('Tele-MANAS 14416'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
<<<<<<< HEAD
                      style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.riskRed),
=======
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.riskRed),
>>>>>>> c33b9b9 (Add MindTwin prototype)
                      onPressed: () => EmergencyContacts.call('112'),
                      icon: const Icon(Icons.local_hospital, size: 18),
                      label: const Text('Emergency 112'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (link.consent.shareWellnessStatus)
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: db.collection('users').doc(link.patientId).snapshots(),
            builder: (context, snap) {
              final d = snap.data?.data() ?? const <String, dynamic>{};
              final risk = (d['riskLevel'] ?? 'stable').toString();
<<<<<<< HEAD
              final hr = (d['latestVitals'] as Map?)?['heartRate']?['value'];
=======
              final settings = d['settings'];
              // Same consent flag the therapist views use.
              final hrConsent = !(settings is Map && settings['liveHeartRateConsent'] == false);
              final hr = hrConsent ? (d['latestVitals'] as Map?)?['heartRate']?['value'] : null;
>>>>>>> c33b9b9 (Add MindTwin prototype)
              return AppCard(
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Wellness Summary',
<<<<<<< HEAD
                        style: TextStyle(
                            color: AppColors.ink,
                            fontWeight: FontWeight.bold,
                            fontSize: 15)),
                    const SizedBox(height: 8),
                    Text('Current status: ${risk.toUpperCase()}',
                        style: TextStyle(color: AppColors.ink70)),
                    if (hr != null)
                      Text('Latest heart rate: $hr bpm',
                          style: TextStyle(color: AppColors.ink70)),
=======
                        style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    Text('Current status: ${risk.toUpperCase()}', style: TextStyle(color: AppColors.ink70)),
                    if (hr != null) Text('Latest heart rate: $hr bpm', style: TextStyle(color: AppColors.ink70)),
>>>>>>> c33b9b9 (Add MindTwin prototype)
                  ],
                ),
              );
            },
          ),
        if (link.consent.shareCrisisAlerts)
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db
                .collection('crisis_events')
                .where('patientId', isEqualTo: link.patientId)
                .orderBy('timestamp', descending: true)
                .limit(5)
                .snapshots(),
            builder: (context, snap) {
              final docs = snap.data?.docs ?? const [];
              return AppCard(
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Recent Safety Alerts',
<<<<<<< HEAD
                        style: TextStyle(
                            color: AppColors.ink,
                            fontWeight: FontWeight.bold,
                            fontSize: 15)),
                    const SizedBox(height: 8),
                    if (docs.isEmpty)
                      Text('No safety alerts.',
                          style: TextStyle(color: AppColors.ink70))
=======
                        style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    if (docs.isEmpty)
                      Text('No safety alerts.', style: TextStyle(color: AppColors.ink70))
>>>>>>> c33b9b9 (Add MindTwin prototype)
                    else
                      ...docs.map((doc) {
                        final data = doc.data();
                        final ack = data['acknowledged'] == true;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.warning_amber_rounded,
                            color: ack ? AppTheme.safeGreen : AppTheme.riskRed,
                          ),
<<<<<<< HEAD
                          title: Text(
                              (data['title'] ?? 'Safety Alert').toString(),
                              style: TextStyle(
                                  color: AppColors.ink, fontSize: 14)),
                          subtitle: Text(
                            ack
                                ? 'Acknowledged by clinician'
                                : 'Active — awaiting clinician response',
                            style:
                                TextStyle(color: AppColors.ink60, fontSize: 12),
=======
                          title: Text((data['title'] ?? 'Safety Alert').toString(),
                              style: TextStyle(color: AppColors.ink, fontSize: 14)),
                          subtitle: Text(
                            ack ? 'Acknowledged by clinician' : 'Active — awaiting clinician response',
                            style: TextStyle(color: AppColors.ink60, fontSize: 12),
>>>>>>> c33b9b9 (Add MindTwin prototype)
                          ),
                        );
                      }),
                  ],
                ),
              );
            },
          ),
        if (link.consent.shareMedications)
          StreamBuilder<List<MedicationLogItem>>(
<<<<<<< HEAD
            stream: MedicationService.instance
                .streamRecentLogs(link.patientId, limit: 10),
=======
            stream: MedicationService.instance.streamRecentLogs(link.patientId, limit: 10),
>>>>>>> c33b9b9 (Add MindTwin prototype)
            builder: (context, snap) {
              final today = MedicationService.todayKey();
              final takenToday = (snap.data ?? const [])
                  .where((l) => l.dateKey == today && l.status == 'taken')
                  .toList();
              return AppCard(
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Today's Medications",
<<<<<<< HEAD
                        style: TextStyle(
                            color: AppColors.ink,
                            fontWeight: FontWeight.bold,
                            fontSize: 15)),
=======
                        style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 15)),
>>>>>>> c33b9b9 (Add MindTwin prototype)
                    const SizedBox(height: 6),
                    Text(
                      takenToday.isEmpty
                          ? 'No doses logged yet today.'
                          : 'Taken today: ${takenToday.map((e) => e.medicationName).toSet().join(', ')}',
                      style: TextStyle(color: AppColors.ink70),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
