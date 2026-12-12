import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Patient-controlled data-sharing preferences shown on the
/// "Your Data, Your Choice" (Privacy & Ethics) screen.
///
/// The authoritative copy lives in Firestore at
/// `users/{uid}.settings.privacy`, so every signed-in device sees the same
/// values in real time and the server can audit the patient's choice.
@immutable
class PrivacySettings {
  final bool hipaaCompliantSharing;

  /// Help improve the model with federated (never pooled) training.
  final bool federatedResearch;

  /// Share fully anonymised insights for research.
  final bool anonymousDataSharing;

  /// Allow usage analytics that improve the app.
  final bool thirdPartyAnalytics;

  const PrivacySettings({
    this.hipaaCompliantSharing = true,
    this.federatedResearch = false,
    this.anonymousDataSharing = true,
    this.thirdPartyAnalytics = false,
  });

  /// Safety-forward defaults for a new account.
  static const PrivacySettings defaults = PrivacySettings();

  factory PrivacySettings.fromMap(Map<String, dynamic>? map) {
    final m = map ?? const <String, dynamic>{};
    return PrivacySettings(
      hipaaCompliantSharing: _bool(m['hipaaCompliantSharing'], true),
      federatedResearch: _bool(m['federatedResearch'], false),
      anonymousDataSharing: _bool(m['anonymousDataSharing'], true),
      thirdPartyAnalytics: _bool(m['thirdPartyAnalytics'], false),
    );
  }

  static bool _bool(Object? value, bool fallback) =>
      value is bool ? value : fallback;

  Map<String, dynamic> toMap() => {
        'hipaaCompliantSharing': hipaaCompliantSharing,
        'federatedResearch': federatedResearch,
        'anonymousDataSharing': anonymousDataSharing,
        'thirdPartyAnalytics': thirdPartyAnalytics,
      };

  PrivacySettings copyWith({
    bool? hipaaCompliantSharing,
    bool? federatedResearch,
    bool? anonymousDataSharing,
    bool? thirdPartyAnalytics,
  }) {
    return PrivacySettings(
      hipaaCompliantSharing:
          hipaaCompliantSharing ?? this.hipaaCompliantSharing,
      federatedResearch: federatedResearch ?? this.federatedResearch,
      anonymousDataSharing: anonymousDataSharing ?? this.anonymousDataSharing,
      thirdPartyAnalytics: thirdPartyAnalytics ?? this.thirdPartyAnalytics,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PrivacySettings &&
      other.hipaaCompliantSharing == hipaaCompliantSharing &&
      other.federatedResearch == federatedResearch &&
      other.anonymousDataSharing == anonymousDataSharing &&
      other.thirdPartyAnalytics == thirdPartyAnalytics;

  @override
  int get hashCode => Object.hash(hipaaCompliantSharing, federatedResearch,
      anonymousDataSharing, thirdPartyAnalytics);
}

/// Reads and writes [PrivacySettings] for the signed-in patient.
class PrivacySettingsService {
  PrivacySettingsService._();
  static final PrivacySettingsService instance = PrivacySettingsService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Realtime preference stream (Firestore's offline cache is used when the
  /// device has no connection).
  Stream<PrivacySettings> streamFor(String uid) {
    return _db.collection('users').doc(uid).snapshots().map((snap) {
      final settings = snap.data()?['settings'];
      final privacy = settings is Map ? settings['privacy'] : null;
      return PrivacySettings.fromMap(
          privacy is Map ? privacy.cast<String, dynamic>() : null);
    });
  }

  /// Merges only `settings.privacy`; other settings (for example
  /// `aiSummaryConsent`) are preserved by Firestore's recursive merge.
  Future<void> save(String uid, PrivacySettings settings) {
    return _db.collection('users').doc(uid).set({
      'settings': {
        'privacy': {
          ...settings.toMap(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      },
    }, SetOptions(merge: true));
  }
}
