import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../services/auth_service.dart';
import '../services/caregiver_service.dart';

/// Real-time Patient UI for inviting and managing consent-gated caregivers.
class CaregiverConsentSection extends StatelessWidget {
  const CaregiverConsentSection({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = AuthService().currentUserId;
    if (uid == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.ink.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.family_restroom_rounded, color: AppTheme.accentCyan),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Family / Caregiver Access',
<<<<<<< HEAD
                  style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
=======
                  style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.bold),
>>>>>>> c33b9b9 (Add MindTwin prototype)
                ),
              ),
              TextButton.icon(
                onPressed: () => _showInviteDialog(context),
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('Invite'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Choose exactly what a trusted family member can see. Private journals and AI chats are NEVER shared.',
            style: TextStyle(color: AppColors.ink70, fontSize: 12),
          ),
          const SizedBox(height: 12),
          StreamBuilder<List<CaregiverLink>>(
            stream: CaregiverService.instance.streamMyCaregivers(uid),
            builder: (context, snap) {
<<<<<<< HEAD
              if (snap.hasError) {
                return Text(
                  'Could not load caregiver access. Check your connection; this list updates automatically when it returns.',
                  style: TextStyle(color: AppTheme.riskRed, fontSize: 13),
                );
              }
              if (!snap.hasData) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(minHeight: 2),
                );
              }

              final links = CaregiverService.visibleLinks(snap.data!);
=======
              final links = snap.data ?? const <CaregiverLink>[];
>>>>>>> c33b9b9 (Add MindTwin prototype)
              if (links.isEmpty) {
                return Text(
                  'No caregivers linked yet.',
                  style: TextStyle(color: AppColors.ink60, fontSize: 13),
                );
              }
              return Column(
                children: links.map((link) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.backgroundDark.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
<<<<<<< HEAD
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    link.caregiverEmail,
                                    style: TextStyle(
                                        color: AppColors.ink,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  if (link.isPending)
                                    Text(
                                      'Waiting for them to accept in the app.',
                                      style: TextStyle(
                                          color: AppColors.ink60, fontSize: 11),
                                    ),
                                ],
                              ),
                            ),
                            Chip(
                              label: Text(
                                link.status.toUpperCase(),
                                style: const TextStyle(fontSize: 10),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (link.isPending)
                              IconButton(
                                icon: Icon(Icons.email_outlined,
                                    color: AppTheme.accentCyan, size: 20),
                                tooltip: 'Resend invite email',
                                onPressed: () => _resendInvite(context, link),
                              ),
                            IconButton(
                              icon: Icon(Icons.delete_outline,
                                  color: AppTheme.riskRed, size: 20),
                              tooltip: link.isPending
                                  ? 'Cancel invitation'
                                  : 'Revoke access',
                              onPressed: () => _confirmRevoke(context, link),
=======
                              child: Text(
                                link.caregiverEmail,
                                style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Chip(
                              label: Text(link.status.toUpperCase(), style: const TextStyle(fontSize: 10)),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (link.status == 'pending')
                              IconButton(
                                icon: Icon(Icons.email_outlined, color: AppTheme.accentCyan, size: 20),
                                tooltip: 'Send invite email',
                                onPressed: () => _openInviteEmail(
                                  caregiverEmail: link.caregiverEmail,
                                  patientName: link.patientName,
                                ),
                              ),
                            IconButton(
                              icon: Icon(Icons.delete_outline, color: AppTheme.riskRed, size: 20),
                              tooltip: 'Revoke access',
                              onPressed: () => CaregiverService.instance.revokeLink(link.id),
>>>>>>> c33b9b9 (Add MindTwin prototype)
                            ),
                          ],
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
<<<<<<< HEAD
                          title: const Text('Share crisis / SOS alerts',
                              style: TextStyle(fontSize: 13)),
                          value: link.consent.shareCrisisAlerts,
                          onChanged: (v) => _saveConsent(
                            context,
                            link,
                            CaregiverConsent(
                              shareCrisisAlerts: v,
                              shareWellnessStatus:
                                  link.consent.shareWellnessStatus,
=======
                          title: const Text('Share crisis / SOS alerts', style: TextStyle(fontSize: 13)),
                          value: link.consent.shareCrisisAlerts,
                          onChanged: (v) => CaregiverService.instance.updateConsent(
                            link.id,
                            CaregiverConsent(
                              shareCrisisAlerts: v,
                              shareWellnessStatus: link.consent.shareWellnessStatus,
>>>>>>> c33b9b9 (Add MindTwin prototype)
                              shareMedications: link.consent.shareMedications,
                            ),
                          ),
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
<<<<<<< HEAD
                          title: const Text('Share wellness status',
                              style: TextStyle(fontSize: 13)),
                          value: link.consent.shareWellnessStatus,
                          onChanged: (v) => _saveConsent(
                            context,
                            link,
=======
                          title: const Text('Share wellness status', style: TextStyle(fontSize: 13)),
                          value: link.consent.shareWellnessStatus,
                          onChanged: (v) => CaregiverService.instance.updateConsent(
                            link.id,
>>>>>>> c33b9b9 (Add MindTwin prototype)
                            CaregiverConsent(
                              shareCrisisAlerts: link.consent.shareCrisisAlerts,
                              shareWellnessStatus: v,
                              shareMedications: link.consent.shareMedications,
                            ),
                          ),
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
<<<<<<< HEAD
                          title: const Text('Share medication adherence',
                              style: TextStyle(fontSize: 13)),
                          value: link.consent.shareMedications,
                          onChanged: (v) => _saveConsent(
                            context,
                            link,
                            CaregiverConsent(
                              shareCrisisAlerts: link.consent.shareCrisisAlerts,
                              shareWellnessStatus:
                                  link.consent.shareWellnessStatus,
=======
                          title: const Text('Share medication adherence', style: TextStyle(fontSize: 13)),
                          value: link.consent.shareMedications,
                          onChanged: (v) => CaregiverService.instance.updateConsent(
                            link.id,
                            CaregiverConsent(
                              shareCrisisAlerts: link.consent.shareCrisisAlerts,
                              shareWellnessStatus: link.consent.shareWellnessStatus,
>>>>>>> c33b9b9 (Add MindTwin prototype)
                              shareMedications: v,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

<<<<<<< HEAD
  Future<void> _saveConsent(
    BuildContext context,
    CaregiverLink link,
    CaregiverConsent consent,
  ) async {
    await _guard(
      context,
      () => CaregiverService.instance.updateConsent(link.id, consent),
      failure: 'Could not update sharing preferences. Please try again.',
    );
  }

  Future<void> _resendInvite(BuildContext context, CaregiverLink link) async {
    final launched = await _openInviteEmail(
      caregiverEmail: link.caregiverEmail,
      patientName: link.patientName,
    );
    if (!context.mounted) return;
    _snack(
      context,
      launched
          ? 'Email draft opened for ${link.caregiverEmail}.'
          : 'Invite is saved. The caregiver will see it in the app once they sign in with ${link.caregiverEmail}.',
    );
  }

  Future<void> _confirmRevoke(BuildContext context, CaregiverLink link) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text(
            link.isPending ? 'Cancel invitation?' : 'Revoke caregiver access?'),
        content: Text(
          link.isPending
              ? '${link.caregiverEmail} will no longer see or be able to accept this invite.'
              : '${link.caregiverEmail} will immediately lose access to your shared wellness, safety and medication data.',
          style: TextStyle(color: AppColors.ink70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep access'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.riskRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(link.isPending ? 'Cancel invite' : 'Revoke access'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    final removed = await _guard(
      context,
      () => CaregiverService.instance.revokeLink(link.id),
      failure: 'Could not remove caregiver access. Please try again.',
    );
    if (removed && context.mounted) {
      _snack(
          context,
          link.isPending
              ? 'Invitation cancelled.'
              : 'Caregiver access revoked.');
    }
  }

  Future<void> _showInviteDialog(BuildContext context) async {
    final invitedEmail = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _InviteCaregiverDialog(),
    );
    if (invitedEmail == null || !context.mounted) return;

    // The Firestore write already succeeded (the dialog only pops on success),
    // so the pending invite is visible to the caregiver in real time even if
    // this device has no email app configured.
    final launched = await _openInviteEmail(
      caregiverEmail: invitedEmail,
      patientName: _patientName(),
    );
    if (!context.mounted) return;
    _snack(
      context,
      launched
          ? 'Invitation saved. Your email app is ready to send it.'
          : 'Invitation saved. It appears in the caregiver app as soon as they sign in with $invitedEmail.',
    );
  }

  String _patientName() {
    final name = AuthService().getCurrentUser()?['name']?.toString().trim();
    return (name != null && name.isNotEmpty) ? name : 'Your family member';
  }

  Future<bool> _openInviteEmail({
    required String caregiverEmail,
    required String patientName,
  }) async {
    final body =
        'Hi,\n\n$patientName has invited you as a trusted Caregiver on MindTwin.\n\n'
        'To accept:\n'
        '1. Open the MindTwin app and sign in with this email ($caregiverEmail).\n'
        '2. Go to Privacy & Ethics -> Open Caregiver Companion View.\n'
        '3. Tap "Accept Caregiver Access".\n\n'
        'You will only see the categories the patient explicitly shares with you.';
    final uri = Uri(
      scheme: 'mailto',
      path: caregiverEmail,
      queryParameters: {
        'subject': 'MindTwin Caregiver Invitation from $patientName',
        'body': body,
      },
    );
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<bool> _guard(
    BuildContext context,
    Future<void> Function() action, {
    required String failure,
  }) async {
    try {
      await action();
      return true;
    } catch (e) {
      if (context.mounted) {
        _snack(
          context,
          e is CaregiverException ? e.message : failure,
          isError: true,
        );
      }
      return false;
    }
  }

  void _snack(BuildContext context, String message, {bool isError = false}) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppTheme.riskRed : null,
      ),
    );
  }
}

/// Invite form with inline validation, a real saving state and error handling.
/// Pops with the normalized email only after the invite is written.
class _InviteCaregiverDialog extends StatefulWidget {
  const _InviteCaregiverDialog();

  @override
  State<_InviteCaregiverDialog> createState() => _InviteCaregiverDialogState();
}

class _InviteCaregiverDialogState extends State<_InviteCaregiverDialog> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();

  bool _alerts = true;
  bool _wellness = true;
  bool _meds = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    try {
      await CaregiverService.instance.inviteCaregiver(
        caregiverEmail: _emailCtrl.text,
        consent: CaregiverConsent(
          shareCrisisAlerts: _alerts,
          shareWellnessStatus: _wellness,
          shareMedications: _meds,
        ),
      );
      if (!mounted) return;
      Navigator.of(context)
          .pop(CaregiverService.normalizeEmail(_emailCtrl.text));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is CaregiverException
            ? e.message
            : 'Could not save the invitation. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.cardDark,
      title: const Text('Invite Caregiver'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _emailCtrl,
                autofocus: true,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'Caregiver email',
                  hintText: 'family@example.com',
                ),
                validator: (value) => CaregiverService.isValidEmail(value ?? '')
                    ? null
                    : 'Enter a valid email address.',
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Share crisis / SOS alerts'),
                value: _alerts,
                onChanged:
                    _busy ? null : (v) => setState(() => _alerts = v ?? true),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Share wellness status'),
                value: _wellness,
                onChanged:
                    _busy ? null : (v) => setState(() => _wellness = v ?? true),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Share medication adherence'),
                value: _meds,
                onChanged:
                    _busy ? null : (v) => setState(() => _meds = v ?? false),
              ),
              const SizedBox(height: 4),
              Text(
                'They must sign in to MindTwin with this exact email to accept.',
                style: TextStyle(color: AppColors.ink60, fontSize: 12),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: AppTheme.riskRed, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Send Invite'),
        ),
      ],
    );
=======
  Future<void> _showInviteDialog(BuildContext context) async {
    final emailCtrl = TextEditingController();
    bool alerts = true;
    bool wellness = true;
    bool meds = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: const Text('Invite Caregiver'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Caregiver email',
                    hintText: 'family@example.com',
                  ),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Share crisis / SOS alerts'),
                  value: alerts,
                  onChanged: (v) => setState(() => alerts = v ?? true),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Share wellness status'),
                  value: wellness,
                  onChanged: (v) => setState(() => wellness = v ?? true),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Share medication adherence'),
                  value: meds,
                  onChanged: (v) => setState(() => meds = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final email = emailCtrl.text.trim();
                if (email.isEmpty || !email.contains('@')) return;
                await CaregiverService.instance.inviteCaregiver(
                  caregiverEmail: email,
                  consent: CaregiverConsent(
                    shareCrisisAlerts: alerts,
                    shareWellnessStatus: wellness,
                    shareMedications: meds,
                  ),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _openInviteEmail(
                  caregiverEmail: email,
                  patientName: AuthService().getCurrentUser()?['name']?.toString() ?? 'Your family member',
                );
              },
              child: const Text('Send Invite'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openInviteEmail({
    required String caregiverEmail,
    required String patientName,
  }) async {
    final subject = Uri.encodeComponent('MindTwin Caregiver Invitation from $patientName');
    final body = Uri.encodeComponent(
      'Hi,\n\n$patientName has invited you as a trusted Caregiver on MindTwin.\n\n'
      'To accept:\n'
      '1. Open the MindTwin app and sign in with this email ($caregiverEmail).\n'
      '2. Go to Privacy -> Open Caregiver Companion View.\n'
      '3. Tap "Accept Caregiver Access".\n',
    );
    final uri = Uri.parse('mailto:$caregiverEmail?subject=$subject&body=$body');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
>>>>>>> c33b9b9 (Add MindTwin prototype)
  }
}
