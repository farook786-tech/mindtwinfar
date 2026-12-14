import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../services/auth_service.dart';
import '../../services/backend_api_service.dart';
import '../../services/database_service.dart';
import '../../services/patient_data_export_service.dart';
import '../../services/privacy_settings_service.dart';
import '../../utils/export_storage.dart';
import '../../widgets/caregiver_consent_section.dart';
import '../caregiver/caregiver_home_screen.dart';

class EthicsControlScreen extends StatefulWidget {
  const EthicsControlScreen({super.key});

  @override
  State<EthicsControlScreen> createState() => _EthicsControlScreenState();
}

class _EthicsControlScreenState extends State<EthicsControlScreen> {
  late final DatabaseService _dbService;
  late final AuthService _authService;
  late final BackendApiService _backendApiService;
  final TextEditingController _backendUrlController = TextEditingController();

  bool _privacyLoaded = false;
  bool _privacySaving = false;
  PrivacySettings _privacySettings = PrivacySettings.defaults;
  StreamSubscription<PrivacySettings>? _privacySubscription;

  bool _shareLiveHeartRate = true;
  bool _liveHeartRateLoaded = false;
  bool _liveHeartRateSaving = false;

  bool _isLoading = false;
  bool _isDeleting = false;
  bool _isTestingBackend = false;
  bool _isAutoDetectingBackend = false;
  bool _statusIsError = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _dbService = DatabaseService();
    _authService = AuthService();
    _backendApiService = BackendApiService();
    _loadCachedPrivacySettings();
    _subscribePrivacySettings();
    _loadLiveHeartRateConsent();
    _loadBackendUrl();
  }

  @override
  void dispose() {
    _privacySubscription?.cancel();
    _backendUrlController.dispose();
    super.dispose();
  }

  Future<void> _loadBackendUrl() async {
    final manual = await _backendApiService.getManualBaseUrl();
    if (!mounted) return;
    _backendUrlController.text = manual ?? '';
  }

  Future<void> _saveAndTestBackendUrl() async {
    final raw = _backendUrlController.text.trim();
    if (raw.isEmpty) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Enter backend URL like http://192.168.1.10:5000';
      });
      return;
    }

    setState(() {
      _isTestingBackend = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    await _backendApiService.setManualBaseUrl(raw);
    final ok = await _backendApiService.testConnection(baseUrl: raw);

    if (!mounted) return;
    setState(() {
      _isTestingBackend = false;
      _statusIsError = !ok;
      _statusMessage = ok
          ? 'Cloud backend connected successfully.'
          : 'Could not reach backend. Ensure phone and server are on same Wi-Fi and URL is correct.';
    });
  }

  Future<void> _autoDetectBackendUrl() async {
    setState(() {
      _isAutoDetectingBackend = true;
      _statusIsError = false;
      _statusMessage = 'Scanning local network for MindTwin backend...';
    });

    final detected = await _backendApiService.autoDetectAndSaveBackendUrl();

    if (!mounted) return;
    setState(() {
      _isAutoDetectingBackend = false;
      _statusIsError = detected == null;
      if (detected != null) {
        _backendUrlController.text = detected;
        _statusMessage = 'Backend auto-detected and saved: $detected';
      } else {
        _statusMessage =
            'Auto-detect failed. Enter URL manually (example: http://192.168.1.10:5000).';
      }
    });
  }

  Future<void> _loadLiveHeartRateConsent() async {
    final userId = _authService.currentUserId;
    if (userId == null) {
      if (mounted) setState(() => _liveHeartRateLoaded = true);
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(userId).get();
      final data = doc.data() ?? const <String, dynamic>{};
      final settings = data['settings'];
      final consent = settings is Map ? settings['liveHeartRateConsent'] : null;
      if (!mounted) return;
      setState(() {
        _shareLiveHeartRate = consent is bool ? consent : true;
        _liveHeartRateLoaded = true;
      });
    } catch (e) {
      debugPrint('[Ethics] load liveHeartRateConsent failed: $e');
      if (mounted) setState(() => _liveHeartRateLoaded = true);
    }
  }

  Future<void> _setLiveHeartRateConsent(bool value) async {
    final userId = _authService.currentUserId;
    if (userId == null || _liveHeartRateSaving) return;
    final previous = _shareLiveHeartRate;
    setState(() {
      _shareLiveHeartRate = value;
      _liveHeartRateSaving = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      await FirebaseFirestore.instance.collection('users').doc(userId).set({
        'settings': {'liveHeartRateConsent': value},
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() {
        _liveHeartRateSaving = false;
        _statusMessage = value
            ? 'Live heart-rate sharing is on.'
            : 'Live heart-rate sharing is off. Your therapist will no longer see heart-rate values.';
        _statusIsError = false;
      });
    } catch (e) {
      debugPrint('[Ethics] save liveHeartRateConsent failed: $e');
      if (!mounted) return;
      setState(() {
        _shareLiveHeartRate = previous;
        _liveHeartRateSaving = false;
        _statusIsError = true;
      });
      _showSnack('Could not save heart-rate sharing preference. Check your connection.', isError: true);
    }
  }

  Future<void> _loadCachedPrivacySettings() async {
    final userId = _authService.currentUserId;
    if (userId == null) {
      if (mounted) setState(() => _privacyLoaded = true);
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    setState(() {
      _privacySettings = PrivacySettings(
        hipaaCompliantSharing: prefs.getBool('privacy_${userId}_hipaa') ?? true,
        federatedResearch:
            prefs.getBool('privacy_${userId}_federated') ?? false,
        anonymousDataSharing:
            prefs.getBool('privacy_${userId}_anonymous') ?? true,
        thirdPartyAnalytics:
            prefs.getBool('privacy_${userId}_analytics') ?? false,
      );
      _privacyLoaded = true;
    });
  }

  /// Preferences are stored on the account (users/{uid}.settings.privacy), so
  /// a change on one device appears on every signed-in device in real time.
  void _subscribePrivacySettings() {
    final userId = _authService.currentUserId;
    if (userId == null) return;

    _privacySubscription?.cancel();
    _privacySubscription =
        PrivacySettingsService.instance.streamFor(userId).listen(
      (settings) {
        if (!mounted) return;
        setState(() {
          _privacySettings = settings;
          _privacyLoaded = true;
        });
        unawaited(_cachePrivacySettings(userId, settings));
      },
      onError: (Object error) {
        // Keep the cached values; the switch still reflects the last choice
        // this account made on this device.
        debugPrint('[Ethics] privacy stream error: $error');
      },
    );
  }

  Future<void> _cachePrivacySettings(
      String userId, PrivacySettings settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(
          'privacy_${userId}_hipaa', settings.hipaaCompliantSharing);
      await prefs.setBool(
          'privacy_${userId}_federated', settings.federatedResearch);
      await prefs.setBool(
          'privacy_${userId}_anonymous', settings.anonymousDataSharing);
      await prefs.setBool(
          'privacy_${userId}_analytics', settings.thirdPartyAnalytics);
    } catch (error) {
      debugPrint('[Ethics] privacy cache failed: $error');
    }
  }

  Future<void> _updatePrivacy(
    PrivacySettings next, {
    required String successMessage,
  }) async {
    final userId = _authService.currentUserId;
    if (userId == null) return;
    if (_privacySaving) return;

    final previous = _privacySettings;
    setState(() {
      _privacySettings = next;
      _privacySaving = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    unawaited(_cachePrivacySettings(userId, next));

    final write = PrivacySettingsService.instance.save(userId, next);
    try {
      await write.timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() {
        _privacySaving = false;
        _statusMessage = successMessage;
        _statusIsError = false;
      });
    } on TimeoutException {
      // Firestore keeps the write queued and syncs when connectivity returns.
      unawaited(write.catchError((Object error) =>
          debugPrint('[Ethics] queued privacy write: $error')));
      if (!mounted) return;
      setState(() {
        _privacySaving = false;
        _statusMessage =
            'Saved on this device. It will sync to your account when you are back online.';
        _statusIsError = false;
      });
    } catch (error) {
      debugPrint('[Ethics] privacy write failed: $error');
      if (!mounted) return;
      setState(() {
        _privacySettings = previous;
        _privacySaving = false;
        _statusMessage = null;
        _statusIsError = true;
      });
      _showSnack(
        'Could not save this preference. Check your connection and try again.',
        isError: true,
      );
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppTheme.riskRed : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy & Ethics'),
        backgroundColor: AppTheme.backgroundDark,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Center(
              child: Column(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryIndigo.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(
                      Icons.security,
                      size: 40,
                      color: Color(0xFF6366f1),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Your Data, Your Choice',
                    style: Theme.of(context).textTheme.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Control how your data is used and shared',
                    style: TextStyle(
                      color: AppColors.ink.withValues(alpha: 0.6),
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Data Controls Section
            Text(
              'Data Sharing Preferences',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Saved to your account and applied on every device in real time.',
              style: TextStyle(color: AppColors.ink60, fontSize: 12),
            ),
            if (!_privacyLoaded || _privacySaving) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(minHeight: 2),
            ],
            const SizedBox(height: 16),

            const CaregiverConsentSection(),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const CaregiverHomeScreen()),
                ),
                icon: const Icon(Icons.family_restroom_rounded),
                label: const Text('Open Caregiver Companion View'),
              ),
            ),
            const SizedBox(height: 16),

            // Live heart-rate sharing consent (separate from general privacy settings).
            _buildControlCard(
              title: 'Share Live Heart Rate',
              description:
                  'Allow your linked therapist to see live heart-rate readings from your watch. You can turn this off at any time.',
              value: _shareLiveHeartRate,
              onChanged: (!_liveHeartRateLoaded || _liveHeartRateSaving)
                  ? null
                  : (value) => _setLiveHeartRateConsent(value),
              icon: Icons.monitor_heart_outlined,
              recommended: true,
            ),
            const SizedBox(height: 12),

            // General care-team sharing preference (not a HIPAA certification claim).
            _buildControlCard(
              title: 'Share Data with Your Care Team',
              description: 'Allow your care team to view the data you choose to share in this app.',
              value: _privacySettings.hipaaCompliantSharing,
              onChanged: (value) => _updatePrivacy(
                _privacySettings.copyWith(hipaaCompliantSharing: value),
                successMessage: 'Care-team sharing preference saved.',
              ),
              icon: Icons.health_and_safety,
              recommended: true,
            ),
            const SizedBox(height: 12),

            // Federated Research
            _buildControlCard(
              title: 'Federated Research',
              description: 'Help improve AI while keeping data private',
              value: _privacySettings.federatedResearch,
              onChanged: (value) => _updatePrivacy(
                _privacySettings.copyWith(federatedResearch: value),
                successMessage: 'Federated research preference saved.',
              ),
              icon: Icons.science,
              recommended: false,
            ),
            const SizedBox(height: 12),

            // Anonymous Data Sharing
            _buildControlCard(
              title: 'Anonymous Sharing',
              description: 'Share fully anonymized insights for research',
              value: _privacySettings.anonymousDataSharing,
              onChanged: (value) => _updatePrivacy(
                _privacySettings.copyWith(anonymousDataSharing: value),
                successMessage: 'Anonymous sharing preference saved.',
              ),
              icon: Icons.cloud_upload,
              recommended: false,
            ),
            const SizedBox(height: 12),

            // Third Party Analytics
            _buildControlCard(
              title: 'Third-Party Analytics',
              description: 'Allow usage data collection for app improvement',
              value: _privacySettings.thirdPartyAnalytics,
              onChanged: (value) => _updatePrivacy(
                _privacySettings.copyWith(thirdPartyAnalytics: value),
                successMessage: 'Analytics preference saved.',
              ),
              icon: Icons.analytics,
              recommended: false,
            ),
            const SizedBox(height: 32),

            if (_statusMessage != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      (_statusIsError ? AppTheme.riskRed : AppTheme.safeGreen)
                          .withValues(alpha: 0.12),
                  border: Border.all(
                    color:
                        (_statusIsError ? AppTheme.riskRed : AppTheme.safeGreen)
                            .withValues(alpha: 0.35),
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    color: _statusIsError ? AppTheme.riskRed : AppColors.ink,
                    fontSize: 12,
                  ),
                ),
              ),

            AppCard(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              radius: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Cloud Sync Server URL',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _backendUrlController,
                    decoration: const InputDecoration(
                      hintText: 'http://192.168.1.10:5000',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed:
                          _isTestingBackend ? null : _saveAndTestBackendUrl,
                      icon: _isTestingBackend
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_done),
                      label: Text(_isTestingBackend
                          ? 'Testing...'
                          : 'Save & Test Connection'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isAutoDetectingBackend
                          ? null
                          : _autoDetectBackendUrl,
                      icon: _isAutoDetectingBackend
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.network_check),
                      label: Text(
                        _isAutoDetectingBackend
                            ? 'Detecting...'
                            : 'Auto Detect Server',
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Data Rights Section
            Text(
              'Your Rights',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),

            // Export Data
            _buildActionButton(
              icon: Icons.download,
              title: 'Download Total Data (PDF)',
              description: 'Generate a complete PDF summary of your records',
              onPressed: _downloadTotalDataPdf,
              color: AppTheme.safeGreen,
              isLoading: _isLoading,
            ),
            const SizedBox(height: 12),

            // View Privacy Policy
            _buildActionButton(
              icon: Icons.description,
              title: 'Privacy Policy',
              description: 'Read our full privacy policy and terms',
              onPressed: _showPrivacyPolicy,
              color: AppTheme.primaryIndigo,
              isLoading: false,
            ),
            const SizedBox(height: 12),

            // Delete Data
            _buildActionButton(
              icon: Icons.delete_forever,
              title: 'Delete All Data',
              description: 'Permanently remove all your data',
              onPressed: _deleteData,
              color: AppTheme.riskRed,
              isLoading: _isDeleting,
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildControlCard({
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool>? onChanged,
    required IconData icon,
    required bool recommended,
  }) {
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppTheme.primaryIndigo.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppTheme.primaryIndigo),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    if (recommended)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.safeGreen.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'RECOMMENDED',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF22c55e),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.ink.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Switch(
            value: value,
            onChanged: (!_privacyLoaded || _privacySaving) ? null : onChanged,
            activeThumbColor: AppTheme.primaryIndigo,
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String title,
    required String description,
    required VoidCallback onPressed,
    required Color color,
    required bool isLoading,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isLoading ? null : onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.ink.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  color: AppColors.ink.withValues(alpha: 0.3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _downloadTotalDataPdf() async {
    if (_isLoading || _isDeleting) return;
    setState(() {
      _isLoading = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final userId = _authService.currentUserId;
      if (userId == null) throw StateError('Please sign in again.');

      // Firestore is the authoritative copy, so this works on web as well as
      // on mobile (the local SQLite database is not available on web).
      final data = await PatientDataExportService.instance.collect(userId);
      final profile = data.profile ?? const <String, dynamic>{};
      final pdf = pw.Document();
      final generatedAt = DateTime.now();

      pw.Widget heading(String text) => pw.Text(
            text,
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          );
      pw.Widget item(String text) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Text(text, style: const pw.TextStyle(fontSize: 10)),
          );

      String valueOf(Object? raw) {
        final text = raw?.toString().trim() ?? '';
        return text.isEmpty || text == 'null' ? '-' : text;
      }

      String shorten(Object? raw, [int max = 220]) {
        final text = valueOf(raw).replaceAll('\n', ' ');
        return text.length <= max ? text : '${text.substring(0, max)}...';
      }

      String onOff(bool enabled) => enabled ? 'On' : 'Off';

      String number(Object? raw) {
        if (raw is num) {
          return raw == raw.roundToDouble()
              ? raw.toInt().toString()
              : raw.toStringAsFixed(1);
        }
        return valueOf(raw);
      }

      pdf.addPage(
        pw.MultiPage(
          build: (context) => [
            pw.Header(
              level: 0,
              child: pw.Text('MindTwin Patient Data Export',
                  style: const pw.TextStyle(fontSize: 22)),
            ),
            pw.Text('Generated: ${generatedAt.toIso8601String()}'),
            pw.Text('User ID: $userId'),
            pw.Text('Name: ${valueOf(profile['name'])}'),
            pw.Text('Email: ${valueOf(profile['email'])}'),
            pw.SizedBox(height: 12),
            heading('Your privacy choices'),
            item('HIPAA-compliant sharing: '
                '${onOff(_privacySettings.hipaaCompliantSharing)}'),
            item('Federated research: '
                '${onOff(_privacySettings.federatedResearch)}'),
            item('Anonymous sharing: '
                '${onOff(_privacySettings.anonymousDataSharing)}'),
            item('Third-party analytics: '
                '${onOff(_privacySettings.thirdPartyAnalytics)}'),
            pw.SizedBox(height: 16),
            heading('Summary'),
            pw.Bullet(text: 'Daily check-ins: ${data.dailyLogs.length}'),
            pw.Bullet(text: 'Assessments: ${data.assessments.length}'),
            pw.Bullet(text: 'Crisis alerts: ${data.crisisEvents.length}'),
            pw.Bullet(text: 'Journal entries: ${data.journalEntries.length}'),
            pw.Bullet(text: 'Vitals readings: ${data.vitals.length}'),
            pw.Bullet(text: 'Medications: ${data.medications.length}'),
            pw.Bullet(text: 'Medication logs: ${data.medicationLogs.length}'),
            pw.Bullet(text: 'Appointments: ${data.appointments.length}'),
            pw.Bullet(text: 'Caregiver links: ${data.caregiverLinks.length}'),
            if (data.warnings.isNotEmpty) ...[
              pw.SizedBox(height: 12),
              heading('Sections that could not be loaded'),
              ...data.warnings.map(item),
            ],
            pw.SizedBox(height: 16),
            heading('Daily check-ins'),
            if (data.dailyLogs.isEmpty)
              pw.Text('No daily check-ins found.')
            else
              ...data.dailyLogs.take(200).map(
                    (log) => item(
                      '${PatientDataExportService.dateLabel(log['timestamp'] ?? log['clientCreatedAt'])} | '
                      'Mood: ${valueOf(log['mood'] ?? log['moodScore'])} | '
                      'Sleep: ${valueOf(log['sleep'] ?? log['sleepHours'])} | '
                      'Energy: ${valueOf(log['energy'] ?? log['energyScore'])} | '
                      'Wellbeing: ${valueOf(log['wellbeingScore'])} | '
                      'Risk: ${valueOf(log['riskScore'])} | '
                      'Note: ${shorten(log['optionalNote'], 160)}',
                    ),
                  ),
            pw.SizedBox(height: 16),
            heading('Assessments'),
            if (data.assessments.isEmpty)
              pw.Text('No assessments found.')
            else
              ...data.assessments.take(200).map(
                    (entry) => item(
                      '${PatientDataExportService.dateLabel(entry['timestamp'] ?? entry['createdAt'])} | '
                      'Type: ${valueOf(entry['type'])} | '
                      'PHQ-9: ${valueOf(entry['phq9Score'] ?? entry['totalScore'])} | '
                      'GAD-7: ${valueOf(entry['gad7Score'])} | '
                      'Severity: ${valueOf(entry['severity'])}',
                    ),
                  ),
            pw.SizedBox(height: 16),
            heading('Crisis alerts and safety events'),
            if (data.crisisEvents.isEmpty)
              pw.Text('No crisis events found.')
            else
              ...data.crisisEvents.take(200).map(
                    (event) => item(
                      '${PatientDataExportService.dateLabel(event['timestamp'] ?? event['createdAt'])} | '
                      '${valueOf(event['severity']).toUpperCase()} | '
                      '${valueOf(event['eventType'])} | '
                      '${shorten(event['title'], 120)} | '
                      'Acknowledged: ${event['acknowledged'] == true ? 'Yes' : 'No'}',
                    ),
                  ),
            pw.SizedBox(height: 16),
            heading('Journal entries'),
            if (data.journalEntries.isEmpty)
              pw.Text('No journal entries found.')
            else
              ...data.journalEntries.take(200).map(
                    (entry) => item(
                      '${PatientDataExportService.dateLabel(entry['createdAt'] ?? entry['timestamp'])} | '
                      '${valueOf(entry['source'])} | '
                      '${shorten(entry['text'], 300)}',
                    ),
                  ),
            pw.SizedBox(height: 16),
            heading('Vitals'),
            if (data.vitals.isEmpty)
              pw.Text('No vitals recorded.')
            else
              ...data.vitals.take(400).map(
                    (vital) => item(
                      '${PatientDataExportService.dateLabel(vital['measuredAt'])} | '
                      '${valueOf(vital['type'])}: ${number(vital['value'])} '
                      '${valueOf(vital['unit']) == '-' ? '' : valueOf(vital['unit'])} '
                      '(${valueOf(vital['source'])})',
                    ),
                  ),
            pw.SizedBox(height: 16),
            heading('Medications'),
            if (data.medications.isEmpty)
              pw.Text('No medications found.')
            else
              ...data.medications.take(200).map(
                    (med) => item(
                      '${valueOf(med['name'])} ${valueOf(med['dosage'])} | '
                      'Schedule: ${valueOf(med['schedule'])} | '
                      'Active: ${med['active'] == true ? 'Yes' : 'No'}',
                    ),
                  ),
            pw.SizedBox(height: 16),
            heading('Medication adherence'),
            if (data.medicationLogs.isEmpty)
              pw.Text('No medication logs found.')
            else
              ...data.medicationLogs.take(400).map(
                    (log) => item(
                      '${PatientDataExportService.dateLabel(log['loggedAt'])} | '
                      '${valueOf(log['medicationName'])} | '
                      '${valueOf(log['status'])}',
                    ),
                  ),
            pw.SizedBox(height: 16),
            heading('Appointments'),
            if (data.appointments.isEmpty)
              pw.Text('No appointments found.')
            else
              ...data.appointments.take(200).map(
                    (appointment) => item(
                      '${PatientDataExportService.dateLabel(appointment['scheduledAt'])} | '
                      '${valueOf(appointment['type'])} | '
                      'Status: ${valueOf(appointment['status'])} | '
                      'Clinician: ${valueOf(appointment['therapistName'])}',
                    ),
                  ),
            pw.SizedBox(height: 16),
            heading('Caregiver access'),
            if (data.caregiverLinks.isEmpty)
              pw.Text('No caregiver links found.')
            else
              ...data.caregiverLinks.take(50).map(
                    (link) => item(
                      '${valueOf(link['caregiverEmail'])} | '
                      'Status: ${valueOf(link['status'])} | '
                      'Crisis alerts: ${_consentLabel(link, 'shareCrisisAlerts')} | '
                      'Wellness: ${_consentLabel(link, 'shareWellnessStatus')} | '
                      'Medications: ${_consentLabel(link, 'shareMedications')}',
                    ),
                  ),
          ],
        ),
      );

      // Native: documents directory. Web: browser download.
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'mindtwin_total_data_$timestamp.pdf';
      final savedPath = await saveExportFile(fileName, await pdf.save());

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _statusIsError = false;
        _statusMessage = 'Export ready: $savedPath';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Data exported (${data.recordCount} records). Saved as $savedPath'),
          backgroundColor: AppTheme.safeGreen,
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _statusIsError = true;
        _statusMessage = 'Export failed. Please try again.';
      });
      _showSnack('Could not create the PDF: $e', isError: true);
    }
  }

  static String _consentLabel(Map<String, dynamic> link, String permissionKey) {
    final consent = link['consent'];
    if (consent is! Map) return 'Off';
    return consent[permissionKey] == true ? 'On' : 'Off';
  }

  Future<void> _deleteData() async {
    if (_isDeleting || _isLoading) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAllDataDialog(),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isDeleting = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final userId = _authService.currentUserId;
      if (userId == null) throw StateError('Please sign in again.');

      // The backend deletes the Firestore records, the clinic SQLite rows and
      // the Firebase Auth account. It intentionally fails closed: if the
      // server cannot complete the deletion we do not pretend it succeeded.
      final error = await _backendApiService.deleteMyAccount();
      if (error != null) {
        if (!mounted) return;
        setState(() {
          _isDeleting = false;
          _statusIsError = true;
          _statusMessage = error;
        });
        _showSnack(error, isError: true);
        return;
      }

      // Remove the on-device SQLite copy as well (mobile only).
      try {
        if (!kIsWeb) await _dbService.deleteUserData(userId);
      } catch (e) {
        debugPrint('[Ethics] local data cleanup failed: $e');
      }
      try {
        final prefs = await SharedPreferences.getInstance();
        final privacyKeys = prefs
            .getKeys()
            .where((key) => key.startsWith('privacy_'))
            .toList(growable: false);
        for (final key in privacyKeys) {
          await prefs.remove(key);
        }
      } catch (e) {
        debugPrint('[Ethics] privacy cache cleanup failed: $e');
      }

      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('All data deleted. Signing you out...'),
            backgroundColor: Color(0xFFef4444),
          ),
        );
      }
      await _authService.logout();

      if (mounted) {
        Navigator.of(context)
            .pushNamedAndRemoveUntil('/auth', (route) => false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _statusIsError = true;
        _statusMessage = 'Deletion failed. Please try again.';
      });
      _showSnack('Could not delete your data: $e', isError: true);
    }
  }

  void _showPrivacyPolicy() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text(
          'Privacy Policy',
          style: TextStyle(color: AppColors.ink),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '🔒 Your Privacy Matters',
                style: TextStyle(
                  color: AppColors.ink,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              SizedBox(height: 12),
              Text(
                '''MindTwin is a prototype designed to handle your data carefully:

- Your health data belongs to you.
- We do not sell your data.
- Data is sent over encrypted connections (HTTPS/TLS) and stored in Firebase.
- Only you and your linked care team can access shared data, based on your settings.
- You can turn live heart-rate sharing off at any time.
- You can export or delete your data from this screen.

This app is a support tool, not an emergency service or a medical diagnosis system.
If you are in danger or need urgent help, contact local emergency services.''',
                style: TextStyle(
                  color: AppColors.ink70,
                  fontSize: 12,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

/// Requires the patient to type DELETE, so a stray tap cannot erase a record.
class _DeleteAllDataDialog extends StatefulWidget {
  const _DeleteAllDataDialog();

  @override
  State<_DeleteAllDataDialog> createState() => _DeleteAllDataDialogState();
}

class _DeleteAllDataDialogState extends State<_DeleteAllDataDialog> {
  final TextEditingController _controller = TextEditingController();

  bool get _canDelete => _controller.text.trim().toUpperCase() == 'DELETE';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.cardDark,
      title: const Text('Permanently delete all data?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This removes your profile, check-ins, assessments, journals, '
            'medications, appointments, caregiver links, push tokens and '
            'sign-in account from MindTwin. This cannot be undone.',
            style: TextStyle(color: AppColors.ink70, fontSize: 13),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Type DELETE to confirm',
              hintText: 'DELETE',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep my data'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.riskRed),
          onPressed: _canDelete ? () => Navigator.pop(context, true) : null,
          child: const Text('Delete everything'),
        ),
      ],
    );
  }
}
