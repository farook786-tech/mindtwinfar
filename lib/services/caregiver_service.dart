import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'auth_service.dart';

<<<<<<< HEAD
/// A user-correctable caregiver invite/accept failure.
///
/// The message is safe to show directly in the UI.
class CaregiverException implements Exception {
  final String message;
  const CaregiverException(this.message);

  @override
  String toString() => message;
}

=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
@immutable
class CaregiverConsent {
  final bool shareCrisisAlerts;
  final bool shareWellnessStatus;
  final bool shareMedications;

  const CaregiverConsent({
    this.shareCrisisAlerts = true,
    this.shareWellnessStatus = true,
    this.shareMedications = false,
  });

  factory CaregiverConsent.fromMap(Map<String, dynamic>? m) {
    final map = m ?? const <String, dynamic>{};
    return CaregiverConsent(
      shareCrisisAlerts: map['shareCrisisAlerts'] == true,
      shareWellnessStatus: map['shareWellnessStatus'] == true,
      shareMedications: map['shareMedications'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
        'shareCrisisAlerts': shareCrisisAlerts,
        'shareWellnessStatus': shareWellnessStatus,
        'shareMedications': shareMedications,
      };
}

@immutable
class CaregiverLink {
  final String id;
  final String patientId;
  final String patientName;
  final String caregiverEmail;
  final String? caregiverUid;
  final String? caregiverName;
<<<<<<< HEAD
  final String status; // 'pending' | 'active'
=======
  final String status; // 'pending' | 'active' | 'revoked'
>>>>>>> c33b9b9 (Add MindTwin prototype)
  final CaregiverConsent consent;

  const CaregiverLink({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.caregiverEmail,
    this.caregiverUid,
    this.caregiverName,
    required this.status,
    required this.consent,
  });

  factory CaregiverLink.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return CaregiverLink(
      id: doc.id,
      patientId: (d['patientId'] ?? '').toString(),
      patientName: (d['patientName'] ?? 'Patient').toString(),
      caregiverEmail: (d['caregiverEmail'] ?? '').toString(),
      caregiverUid: d['caregiverUid']?.toString(),
      caregiverName: d['caregiverName']?.toString(),
      status: (d['status'] ?? 'pending').toString(),
<<<<<<< HEAD
      consent: CaregiverConsent.fromMap(
          (d['consent'] as Map?)?.cast<String, dynamic>()),
    );
  }

  bool get isPending => status == 'pending';
  bool get isActive => status == 'active';
}

/// Manages consent-gated Caregiver / Family Companion links in real time.
///
/// Invite lifecycle:
///   1. Patient creates `caregiver_links/<patientId>_pending_<ms>` (pending).
///   2. The caregiver's app streams `caregiver_links` by their verified email.
///   3. On accept, a batch creates the deterministic
///      `caregiver_links/<patientId>_<caregiverUid>` (active) doc and deletes
///      the pending invite. The deterministic id is what Firestore rules use
///      to authorize consented reads (`isConsentedCaregiver`).
///   4. Revoking deletes both docs, which removes access in real time.
=======
      consent: CaregiverConsent.fromMap((d['consent'] as Map?)?.cast<String, dynamic>()),
    );
  }
}

/// Manages consent-gated Caregiver / Family Companion links in real time.
>>>>>>> c33b9b9 (Add MindTwin prototype)
class CaregiverService {
  CaregiverService._();
  static final CaregiverService instance = CaregiverService._();

<<<<<<< HEAD
  /// Business guard: a patient may link a small, reviewable care circle.
  static const int maxCaregivers = 5;

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static String normalizeEmail(String raw) => raw.trim().toLowerCase();

  static bool isValidEmail(String raw) {
    final email = normalizeEmail(raw);
    return email.length <= 254 && _emailPattern.hasMatch(email);
  }

  /// Collapses duplicate/legacy link docs so each caregiver (patient view) or
  /// each patient (caregiver view) is shown exactly once, preferring the
  /// accepted (active) link over a stale pending invite.
  static List<CaregiverLink> visibleLinks(
    List<CaregiverLink> links, {
    bool byPatient = false,
  }) {
    final byKey = <String, CaregiverLink>{};
    for (final link in links) {
      if (!link.isPending && !link.isActive) continue;
      final email = normalizeEmail(link.caregiverEmail);
      final key = byPatient ? '${link.patientId}|$email' : email;
      final existing = byKey[key];
      if (existing == null || (link.isActive && !existing.isActive)) {
        byKey[key] = link;
      }
    }
    return byKey.values.toList();
  }

=======
  final FirebaseFirestore _db = FirebaseFirestore.instance;

>>>>>>> c33b9b9 (Add MindTwin prototype)
  Stream<List<CaregiverLink>> streamMyCaregivers(String patientId) {
    return _db
        .collection('caregiver_links')
        .where('patientId', isEqualTo: patientId)
        .snapshots()
<<<<<<< HEAD
        .map((s) => visibleLinks(s.docs.map(CaregiverLink.fromDoc).toList()));
=======
        .map((s) => s.docs.map(CaregiverLink.fromDoc).toList());
>>>>>>> c33b9b9 (Add MindTwin prototype)
  }

  Stream<List<CaregiverLink>> streamLinksForCaregiverEmail(String email) {
    return _db
        .collection('caregiver_links')
<<<<<<< HEAD
        .where('caregiverEmail', isEqualTo: normalizeEmail(email))
        .snapshots()
        .map((s) => visibleLinks(
              s.docs.map(CaregiverLink.fromDoc).toList(),
              byPatient: true,
            ));
=======
        .where('caregiverEmail', isEqualTo: email.trim().toLowerCase())
        .snapshots()
        .map((s) => s.docs.map(CaregiverLink.fromDoc).toList());
>>>>>>> c33b9b9 (Add MindTwin prototype)
  }

  Future<void> inviteCaregiver({
    required String caregiverEmail,
    required CaregiverConsent consent,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
<<<<<<< HEAD
    if (user == null) throw const CaregiverException('Sign in required.');

    final email = normalizeEmail(caregiverEmail);
    if (!isValidEmail(email)) {
      throw const CaregiverException(
          'Enter a valid email address, for example family@example.com.');
    }
    if (normalizeEmail(user.email ?? '') == email) {
      throw const CaregiverException(
          'You cannot invite your own email address.');
    }

    final existing = await _db
        .collection('caregiver_links')
        .where('patientId', isEqualTo: user.uid)
        .get();
    var activeOrPending = 0;
    for (final doc in existing.docs) {
      final data = doc.data();
      final status = (data['status'] ?? '').toString();
      if (status != 'pending' && status != 'active') continue;
      if (normalizeEmail((data['caregiverEmail'] ?? '').toString()) == email) {
        throw CaregiverException(
          status == 'active'
              ? 'This caregiver already has access to your shared data.'
              : 'An invitation is already pending for this email. Resend the email instead.',
        );
      }
      activeOrPending += 1;
    }
    if (activeOrPending >= maxCaregivers) {
      throw const CaregiverException(
        'You can link up to $maxCaregivers caregivers. Revoke one before adding another.',
      );
    }

    final name = AuthService().getCurrentUser()?['name']?.toString().trim();
    final patientName = (name != null && name.isNotEmpty)
        ? name
        : (user.displayName?.trim().isNotEmpty == true
            ? user.displayName!.trim()
            : 'Patient');

=======
    if (user == null) throw Exception('Sign in required.');
    final name = AuthService().getCurrentUser()?['name']?.toString().trim();
    final patientName = (name != null && name.isNotEmpty)
        ? name
        : (user.displayName?.trim().isNotEmpty == true ? user.displayName!.trim() : 'Patient');

    final normalizedEmail = caregiverEmail.trim().toLowerCase();
>>>>>>> c33b9b9 (Add MindTwin prototype)
    final id = '${user.uid}_pending_${DateTime.now().millisecondsSinceEpoch}';
    await _db.collection('caregiver_links').doc(id).set({
      'patientId': user.uid,
      'patientName': patientName,
<<<<<<< HEAD
      'caregiverEmail': email,
=======
      'caregiverEmail': normalizedEmail,
>>>>>>> c33b9b9 (Add MindTwin prototype)
      'status': 'pending',
      'consent': consent.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateConsent(String linkId, CaregiverConsent consent) async {
    await _db.collection('caregiver_links').doc(linkId).update({
      'consent': consent.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

<<<<<<< HEAD
  /// Removes a pending invite or an active link. For an active link the paired
  /// pending invite (if a legacy doc still has one) is removed too.
  Future<void> revokeLink(String linkId) async {
    final ref = _db.collection('caregiver_links').doc(linkId);
    DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      snap = await ref.get();
    } catch (_) {
      snap = await ref.get(const GetOptions(source: Source.cache));
    }

    final pendingId = snap.data()?['pendingLinkId'];
    final batch = _db.batch();
    batch.delete(ref);
    if (pendingId is String && pendingId.isNotEmpty && pendingId != linkId) {
      batch.delete(_db.collection('caregiver_links').doc(pendingId));
    }
    await batch.commit();
=======
  Future<void> revokeLink(String linkId) async {
    await _db.collection('caregiver_links').doc(linkId).delete();
>>>>>>> c33b9b9 (Add MindTwin prototype)
  }

  Future<void> acceptPendingInvite(CaregiverLink pending) async {
    final user = FirebaseAuth.instance.currentUser;
<<<<<<< HEAD
    if (user == null) throw const CaregiverException('Sign in required.');
    if (!pending.isPending) {
      throw const CaregiverException(
          'This invitation has already been answered.');
    }

    final signedInEmail = normalizeEmail(user.email ?? '');
    if (signedInEmail.isEmpty) {
      throw const CaregiverException(
          'Your account needs an email address to accept an invite.');
    }
    if (normalizeEmail(pending.caregiverEmail) != signedInEmail) {
      throw CaregiverException(
        'This invitation was sent to ${pending.caregiverEmail}. Sign in with that email to accept it.',
      );
    }
    if (pending.patientId.isEmpty) {
      throw const CaregiverException(
          'This invitation is invalid. Ask the patient to send a new one.');
    }

    // Email/password accounts can be created with any address. Require the
    // caregiver to prove ownership of the invited email before granting access.
    var verifiedUser = user;
    try {
      await user.reload();
      verifiedUser = FirebaseAuth.instance.currentUser ?? user;
    } catch (_) {
      // Offline: fall back to the cached claim; the write will surface any
      // real connectivity problem.
    }
    if (!verifiedUser.emailVerified) {
      try {
        await verifiedUser.sendEmailVerification();
      } catch (_) {
        // Best effort; the message below still explains the next step.
      }
      throw CaregiverException(
        'Verify your email address first. We sent a verification link to '
        '${verifiedUser.email ?? signedInEmail}. After verifying, tap '
        '"I\'ve verified" and accept again.',
      );
    }

    final activeRef = _db
        .collection('caregiver_links')
        .doc('${pending.patientId}_${user.uid}');
    final pendingRef = _db.collection('caregiver_links').doc(pending.id);

    // Re-accepting an already accepted invite: just clean up the stale copy.
    final activeSnap = await activeRef.get();
    if (activeSnap.exists && activeSnap.data()?['status'] == 'active') {
      await pendingRef.delete();
      return;
    }

    final caregiverName = (user.displayName?.trim().isNotEmpty == true)
        ? user.displayName!.trim()
        : (user.email ?? 'Caregiver');

    // Batched so access is granted (active doc) and the pending invite is
    // consumed at the same instant — no duplicate cards on either side.
    final batch = _db.batch();
    batch.set(activeRef, {
      'patientId': pending.patientId,
      'patientName': pending.patientName,
      'caregiverEmail': normalizeEmail(pending.caregiverEmail),
      'caregiverUid': user.uid,
      'caregiverName': caregiverName,
=======
    if (user == null) throw Exception('Sign in required.');
    final activeId = '${pending.patientId}_${user.uid}';
    final batch = _db.batch();
    batch.set(_db.collection('caregiver_links').doc(activeId), {
      'patientId': pending.patientId,
      'patientName': pending.patientName,
      'caregiverEmail': pending.caregiverEmail,
      'caregiverUid': user.uid,
      'caregiverName': user.displayName ?? user.email ?? 'Caregiver',
>>>>>>> c33b9b9 (Add MindTwin prototype)
      'status': 'active',
      'consent': pending.consent.toMap(),
      'pendingLinkId': pending.id,
      'acceptedAt': FieldValue.serverTimestamp(),
    });
<<<<<<< HEAD
    batch.delete(pendingRef);
=======
    batch.update(_db.collection('caregiver_links').doc(pending.id), {
      'status': 'active',
      'caregiverUid': user.uid,
      'caregiverName': user.displayName ?? user.email ?? 'Caregiver',
      'acceptedAt': FieldValue.serverTimestamp(),
    });
>>>>>>> c33b9b9 (Add MindTwin prototype)
    await batch.commit();
  }
}
