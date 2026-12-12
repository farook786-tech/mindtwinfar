import 'package:cloud_firestore/cloud_firestore.dart';

/// Everything the patient is entitled to download from their account.
///
/// Queries hit Firestore (not the on-device SQLite cache), so the export works
/// on web, Android and iOS, and always reflects the server copy.
class PatientExportData {
  final Map<String, dynamic>? profile;
  final List<Map<String, dynamic>> dailyLogs;
  final List<Map<String, dynamic>> assessments;
  final List<Map<String, dynamic>> crisisEvents;
  final List<Map<String, dynamic>> journalEntries;
  final List<Map<String, dynamic>> vitals;
  final List<Map<String, dynamic>> medications;
  final List<Map<String, dynamic>> medicationLogs;
  final List<Map<String, dynamic>> appointments;
  final List<Map<String, dynamic>> caregiverLinks;

  /// Non-fatal query failures. The PDF is still produced for the sections
  /// that loaded, and the warning list is printed in the export.
  final List<String> warnings;

  const PatientExportData({
    this.profile,
    this.dailyLogs = const [],
    this.assessments = const [],
    this.crisisEvents = const [],
    this.journalEntries = const [],
    this.vitals = const [],
    this.medications = const [],
    this.medicationLogs = const [],
    this.appointments = const [],
    this.caregiverLinks = const [],
    this.warnings = const [],
  });

  int get recordCount =>
      dailyLogs.length +
      assessments.length +
      crisisEvents.length +
      journalEntries.length +
      vitals.length +
      medications.length +
      medicationLogs.length +
      appointments.length +
      caregiverLinks.length;
}

class PatientDataExportService {
  PatientDataExportService._();
  static final PatientDataExportService instance = PatientDataExportService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const Duration _queryTimeout = Duration(seconds: 20);

  Future<PatientExportData> collect(String uid) async {
    final warnings = <String>[];

    Future<Map<String, dynamic>?> loadProfile() async {
      try {
        final snap =
            await _db.collection('users').doc(uid).get().timeout(_queryTimeout);
        return snap.data();
      } catch (e) {
        warnings.add('Profile: ${_describe(e)}');
        return null;
      }
    }

    Future<List<Map<String, dynamic>>> load(
      String collection, {
      String field = 'patientId',
      String? orderBy,
      bool descending = true,
      int limit = 500,
    }) async {
      try {
        Query<Map<String, dynamic>> query =
            _db.collection(collection).where(field, isEqualTo: uid);
        if (orderBy != null) {
          query = query.orderBy(orderBy, descending: descending);
        }
        final snap = await query.limit(limit).get().timeout(_queryTimeout);
        return snap.docs.map(_withId).toList(growable: false);
      } catch (e) {
        warnings.add('$collection: ${_describe(e)}');
        return const <Map<String, dynamic>>[];
      }
    }

    final results = await Future.wait<Object?>([
      loadProfile(),
      load('daily_logs', orderBy: 'timestamp'),
      load('clinical_assessments', orderBy: 'timestamp'),
      load('crisis_events', orderBy: 'timestamp'),
      load('journal_entries', orderBy: 'createdAt'),
      load('vitals', orderBy: 'measuredAt'),
      // medications has no (patientId, createdAt) composite index; the list is
      // sorted client-side below.
      load('medications', limit: 200),
      load('medication_logs', orderBy: 'loggedAt'),
      load('appointments', orderBy: 'scheduledAt', descending: false),
      load('caregiver_links', limit: 50),
    ]);

    final medications = (results[6] as List<Map<String, dynamic>>).toList()
      ..sort(
          (a, b) => _millis(b['createdAt']).compareTo(_millis(a['createdAt'])));

    return PatientExportData(
      profile: results[0] as Map<String, dynamic>?,
      dailyLogs: results[1] as List<Map<String, dynamic>>,
      assessments: results[2] as List<Map<String, dynamic>>,
      crisisEvents: results[3] as List<Map<String, dynamic>>,
      journalEntries: results[4] as List<Map<String, dynamic>>,
      vitals: results[5] as List<Map<String, dynamic>>,
      medications: medications,
      medicationLogs: results[7] as List<Map<String, dynamic>>,
      appointments: results[8] as List<Map<String, dynamic>>,
      caregiverLinks: results[9] as List<Map<String, dynamic>>,
      warnings: warnings,
    );
  }

  static Map<String, dynamic> _withId(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    return <String, dynamic>{'id': doc.id, ...doc.data()};
  }

  static String _describe(Object error) {
    final text = error.toString().replaceFirst('Exception: ', '');
    return text.length <= 140 ? text : '${text.substring(0, 140)}...';
  }

  static int _millis(Object? value) =>
      timestampOf(value)?.millisecondsSinceEpoch ?? 0;

  /// Normalises Firestore Timestamp / DateTime / epoch / ISO string values.
  static DateTime? timestampOf(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  /// Short, locale-independent date for the PDF.
  static String dateLabel(Object? value) {
    final date = timestampOf(value)?.toLocal();
    if (date == null) return '—';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}';
  }
}
