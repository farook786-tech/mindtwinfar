'use strict';

/**
 * Deletes every server-side record that belongs to one account.
 *
 * Used only by `DELETE /api/users/me` (the patient/therapist themself). The
 * operation is idempotent: if a retry is needed, already-deleted documents and
 * rows are simply skipped. The Firebase Auth account is deleted last so that
 * a failure leaves the user able to sign in and retry.
 */

const BATCH_SIZE = 400;

// Documents keyed by patientId (the patient's Firebase uid).
const PATIENT_COLLECTIONS = [
  'daily_logs',
  'clinical_assessments',
  'crisis_events',
  'journal_entries',
  'medications',
  'medication_logs',
  'vitals',
  'vitals_daily',
  'reminders',
  'appointments',
  'caregiver_links',
];

function lower(value) {
  return typeof value === 'string' ? value.trim().toLowerCase() : '';
}

async function deleteQuery(db, query, { recursive = false } = {}) {
  let deleted = 0;
  for (;;) {
    const snap = await query.limit(BATCH_SIZE).get();
    if (snap.empty) break;

    if (recursive) {
      for (const doc of snap.docs) {
        await db.recursiveDelete(doc.ref);
      }
    } else {
      const batch = db.batch();
      for (const doc of snap.docs) batch.delete(doc.ref);
      await batch.commit();
    }

    deleted += snap.size;
    if (snap.size < BATCH_SIZE) break;
  }
  return deleted;
}

async function deleteFirestoreData(db, { uid, email, role }) {
  const deleted = {};

  const byField = async (collection, field, value, opts) => {
    if (!value) return;
    const count = await deleteQuery(
      db,
      db.collection(collection).where(field, '==', value),
      opts,
    );
    if (count) deleted[`${collection}.${field}`] = count;
  };

  for (const collection of PATIENT_COLLECTIONS) {
    await byField(collection, 'patientId', uid, { recursive: collection === 'appointments' });
  }

  // A therapist owns appointments scheduled under their account and may be
  // the caregiver on a family link.
  if (role === 'therapist') {
    await byField('appointments', 'therapistId', uid, { recursive: true });
    await byField('invite_codes', 'therapistId', uid);

    // Do not leave patients pointing at a deleted therapist.
    const patients = await db.collection('users').where('therapistId', '==', uid).get();
    if (!patients.empty) {
      const batch = db.batch();
      for (const doc of patients.docs) {
        batch.update(doc.ref, { therapistId: null });
      }
      await batch.commit();
      deleted['users.therapistId.unassigned'] = patients.size;
    }
  }

  await byField('caregiver_links', 'caregiverUid', uid);
  if (email) await byField('caregiver_links', 'caregiverEmail', lower(email));

  await byField('fcm_tokens', 'uid', uid);

  // Chat documents are matched with array-contains rather than equality.
  // recursiveDelete also removes each chat's `messages` subcollection.
  const chatCount = await deleteQuery(
    db,
    db.collection('chats').where('participants', 'array-contains', uid),
    { recursive: true },
  );
  if (chatCount) deleted['chats.participants'] = chatCount;

  // users/{uid} and any subcollections.
  const userRef = db.collection('users').doc(uid);
  await db.recursiveDelete(userRef);
  deleted['users'] = 1;

  const cooldownRef = db.collection('alert_cooldowns').doc(uid);
  await cooldownRef.delete();

  return deleted;
}

function countChanges(database, table, column, value) {
  if (!value) return 0;
  try {
    return database
      .prepare(`DELETE FROM ${table} WHERE ${column} = ?`)
      .run(value).changes;
  } catch (error) {
    if (/no such table/i.test(error.message)) return 0;
    throw error;
  }
}

function deleteSqliteData(database, { uid, email, role }) {
  const patient = database
    .prepare('SELECT id FROM patients WHERE user_id = ?')
    .get(uid);
  const patientId = patient ? patient.id : null;

  const deleted = {};
  const add = (table, column, value) => {
    const changes = countChanges(database, table, column, value);
    if (changes) deleted[`${table}.${column}`] = changes;
  };

  const patientTables = [
    'daily_logs',
    'voice_journals',
    'crisis_alerts',
    'interventions',
    'phq9_assessments',
    'treatment_responses',
    'engagement_metrics',
    'clinical_risk_factors',
    'clinical_alerts',
    'intervention_recommendations',
  ];
  for (const table of patientTables) add(table, 'patient_id', patientId);

  // Messages belonging to the user's conversations (as patient or therapist).
  const conversationIds = database
    .prepare(
      'SELECT id FROM conversations WHERE patient_id = ? OR therapist_id = ?',
    )
    .all(patientId || '', uid)
    .map((row) => row.id);
  for (const conversationId of conversationIds) {
    add('messages', 'conversation_id', conversationId);
  }

  add('conversations', 'patient_id', patientId);
  add('conversations', 'therapist_id', uid);
  add('messages', 'sender_id', uid);
  add('chat_messages', 'user_id', uid);
  add('device_tokens', 'user_id', uid);
  add('privacy_settings', 'user_id', uid);

  add('shared_checkins', 'patient_external_id', uid);
  add('shared_appointments', 'patient_external_id', uid);
  add('shared_treatment_plans', 'patient_external_id', uid);
  add('shared_messages', 'sender_external_id', uid);
  add('shared_messages', 'receiver_external_id', uid);

  if (role === 'therapist') {
    add('shared_appointments', 'therapist_external_id', uid);
    add('shared_treatment_plans', 'therapist_external_id', uid);
    database
      .prepare('UPDATE patients SET therapist_id = NULL WHERE therapist_id = ?')
      .run(uid);
  }

  add('patients', 'user_id', uid);
  add('users', 'id', uid);

  return deleted;
}

async function deleteAccount({ admin, database, uid, logger = console }) {
  if (!uid || typeof uid !== 'string') {
    throw new Error('A signed-in account is required.');
  }
  if (!admin || typeof admin.firestore !== 'function' || typeof admin.auth !== 'function') {
    throw new Error('Firebase Admin is not configured.');
  }

  const db = admin.firestore();
  const row = database
    .prepare('SELECT id, email, role FROM users WHERE id = ?')
    .get(uid);
  const email = row && row.email ? lower(row.email) : '';
  const role = row && row.role ? row.role : 'patient';

  const firestore = await deleteFirestoreData(db, { uid, email, role });

  // Run the SQLite deletes in one transaction so a mid-way failure cannot leave
  // half of the clinic copy behind.
  const runSqlite = database.transaction
    ? database.transaction(() => deleteSqliteData(database, { uid, email, role }))
    : () => deleteSqliteData(database, { uid, email, role });
  const sqlite = runSqlite();

  let authDeleted = false;
  try {
    await admin.auth().deleteUser(uid);
    authDeleted = true;
  } catch (error) {
    // Already gone is success for an idempotent retry.
    if (error.code !== 'auth/user-not-found') throw error;
    authDeleted = true;
  }

  logger.info('Account deletion complete', {
    uid,
    role,
    firestoreDeleted: Object.values(firestore).reduce((sum, n) => sum + n, 0),
    sqliteDeleted: Object.values(sqlite).reduce((sum, n) => sum + n, 0),
    authDeleted,
  });

  return { firestore, sqlite, authDeleted };
}

module.exports = {
  deleteAccount,
  deleteFirestoreData,
  deleteSqliteData,
  deleteQuery,
  PATIENT_COLLECTIONS,
};
