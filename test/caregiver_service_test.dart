import 'package:flutter_test/flutter_test.dart';
import 'package:mindtwin/services/caregiver_service.dart';

CaregiverLink _link({
  required String id,
  required String patientId,
  required String email,
  required String status,
  String? uid,
}) {
  return CaregiverLink(
    id: id,
    patientId: patientId,
    patientName: 'Patient $patientId',
    caregiverEmail: email,
    caregiverUid: uid,
    status: status,
    consent: const CaregiverConsent(),
  );
}

void main() {
  group('CaregiverService email policy', () {
    test('normalizeEmail trims and lowercases', () {
      expect(CaregiverService.normalizeEmail('  Family@Example.COM '),
          'family@example.com');
    });

    test('accepts real-looking addresses', () {
      for (final email in [
        'family@example.com',
        'a.b+tag@sub.domain.co',
        '  x@y.io  ',
      ]) {
        expect(CaregiverService.isValidEmail(email), isTrue, reason: email);
      }
    });

    test('rejects malformed or oversized addresses', () {
      for (final email in [
        '',
        '   ',
        'no-at-sign',
        'a@b',
        'a b@c.com',
        'a@b c.com',
        '@example.com',
        'person@',
        '${'a' * 250}@example.com',
      ]) {
        expect(CaregiverService.isValidEmail(email), isFalse, reason: email);
      }
    });

    test('caps the care circle', () {
      expect(CaregiverService.maxCaregivers, 5);
    });
  });

  group('CaregiverService.visibleLinks', () {
    final pending = _link(
      id: 'p1_pending_1',
      patientId: 'p1',
      email: 'care@example.com',
      status: 'pending',
    );
    final active = _link(
      id: 'p1_c1',
      patientId: 'p1',
      email: 'care@example.com',
      status: 'active',
      uid: 'c1',
    );
    final otherPatientActive = _link(
      id: 'p2_c1',
      patientId: 'p2',
      email: 'care@example.com',
      status: 'active',
      uid: 'c1',
    );

    test('patient view prefers the accepted link over a stale pending copy',
        () {
      final visible = CaregiverService.visibleLinks([pending, active]);
      expect(visible, hasLength(1));
      expect(visible.single.id, 'p1_c1');
      expect(visible.single.isActive, isTrue);
    });

    test('patient view keeps distinct caregivers', () {
      final another = _link(
        id: 'p1_pending_2',
        patientId: 'p1',
        email: 'mum@example.com',
        status: 'pending',
      );
      final visible = CaregiverService.visibleLinks([pending, another]);
      expect(visible.map((l) => l.caregiverEmail).toSet(),
          {'care@example.com', 'mum@example.com'});
    });

    test('caregiver view does not collapse two patients into one card', () {
      final visible = CaregiverService.visibleLinks(
        [active, otherPatientActive],
        byPatient: true,
      );
      expect(visible, hasLength(2));
      expect(visible.map((l) => l.patientId).toSet(), {'p1', 'p2'});
    });

    test('legacy active copies for the same patient are collapsed', () {
      final legacy = _link(
        id: 'p1_pending_1',
        patientId: 'p1',
        email: 'care@example.com',
        status: 'active',
        uid: 'c1',
      );
      final visible =
          CaregiverService.visibleLinks([active, legacy], byPatient: true);
      expect(visible, hasLength(1));
    });

    test('unknown statuses are never shown', () {
      final revoked = _link(
        id: 'p1_x',
        patientId: 'p1',
        email: 'x@example.com',
        status: 'revoked',
      );
      expect(CaregiverService.visibleLinks([revoked]), isEmpty);
    });
  });

  group('CaregiverConsent', () {
    test('round-trips through the Firestore map shape', () {
      const consent = CaregiverConsent(
        shareCrisisAlerts: false,
        shareWellnessStatus: true,
        shareMedications: true,
      );
      final restored = CaregiverConsent.fromMap(consent.toMap());
      expect(restored.shareCrisisAlerts, isFalse);
      expect(restored.shareWellnessStatus, isTrue);
      expect(restored.shareMedications, isTrue);
    });

    test('defaults to safety-forward sharing', () {
      const consent = CaregiverConsent();
      expect(consent.shareCrisisAlerts, isTrue);
      expect(consent.shareWellnessStatus, isTrue);
      expect(consent.shareMedications, isFalse);
    });
  });
}
