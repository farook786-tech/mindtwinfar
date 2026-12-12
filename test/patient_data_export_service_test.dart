import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindtwin/services/patient_data_export_service.dart';

void main() {
  group('PatientDataExportService helpers', () {
    test('normalises Firestore timestamps, DateTimes, epochs and ISO strings',
        () {
      final date = DateTime(2026, 12, 11, 9, 30);
      expect(
        PatientDataExportService.timestampOf(Timestamp.fromDate(date)),
        date,
      );
      expect(PatientDataExportService.timestampOf(date), date);
      expect(
        PatientDataExportService.timestampOf(date.millisecondsSinceEpoch),
        date,
      );
      expect(
        PatientDataExportService.timestampOf('2026-12-11T09:30:00'),
        date,
      );
      expect(PatientDataExportService.timestampOf(null), isNull);
      expect(PatientDataExportService.timestampOf('not-a-date'), isNull);
    });

    test('dateLabel formats a stable, readable value', () {
      expect(
        PatientDataExportService.dateLabel(DateTime(2026, 1, 2, 3, 4)),
        '2026-01-02 03:04',
      );
      expect(PatientDataExportService.dateLabel(null), '—');
    });

    test('recordCount sums every exported section', () {
      final data = PatientExportData(
        dailyLogs: const [{}, {}],
        assessments: const [{}],
        crisisEvents: const [{}],
        journalEntries: const [{}],
        vitals: const [{}],
        medications: const [{}],
        medicationLogs: const [{}],
        appointments: const [{}],
        caregiverLinks: const [{}],
      );
      expect(data.recordCount, 10);
      expect(const PatientExportData().recordCount, 0);
    });
  });
}
