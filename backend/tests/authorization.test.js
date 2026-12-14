/**
 * Regression tests for the P0 authorization fixes:
 *  - therapist role is derived only from the verified Firebase custom claim;
 *  - authMiddleware verifies revoked tokens and never defaults a missing role;
 *  - canAccessPatient only grants therapists their assigned patients;
 *  - legacy REST routes reject cross-patient / cross-therapist access (403).
 *
 * An in-memory SQLite database is used so the tests exercise the real SQL in
 * the route handlers without touching backend/mindtwin.db.
 */
const Database = require('better-sqlite3');
const jwt = require('jsonwebtoken');

let mockDb = null;

jest.mock('../src/database/Database', () => ({
  getInstance: () => ({ getDB: () => mockDb }),
}));

jest.mock('../src/services/FirebaseAdmin', () => ({
  getFirebaseAdmin: jest.fn(),
}));

jest.mock('../src/services/NotificationService', () => {
  return jest.fn().mockImplementation(() => ({ sendClinicalAlertNotification: jest.fn() }));
});

const { getFirebaseAdmin } = require('../src/services/FirebaseAdmin');
const {
  authMiddleware,
  canAccessPatient,
  requirePatientAccess,
} = require('../src/middleware/auth');
const authRouter = require('../src/routes/auth');
const patientsRouter = require('../src/routes/patients');
const alertsRouter = require('../src/routes/alerts');
const messagesRouter = require('../src/routes/messages');
const chatRouter = require('../src/routes/chat');

process.env.JWT_SECRET = 'test-secret';

const PATIENT_A = { uid: 'pa-user', recordId: 'pa-record', therapist: 'ta-user' };
const PATIENT_B = { uid: 'pb-user', recordId: 'pb-record', therapist: 'tb-user' };

function createDb() {
  const db = new Database(':memory:');
  db.exec(`
    CREATE TABLE users (
      id TEXT PRIMARY KEY, email TEXT, password_hash TEXT, name TEXT, role TEXT,
      auth_provider TEXT, created_at TEXT, updated_at TEXT
    );
    CREATE TABLE patients (
      id TEXT PRIMARY KEY, user_id TEXT, therapist_id TEXT, risk_score REAL,
      wellbeing_score REAL, current_risk_score REAL, updated_at TEXT
    );
    CREATE TABLE privacy_settings (id TEXT PRIMARY KEY, user_id TEXT);
    CREATE TABLE crisis_alerts (
      id TEXT PRIMARY KEY, patient_id TEXT, alert_type TEXT, severity REAL,
      description TEXT, resolved INTEGER DEFAULT 0, resolved_at TEXT,
      timestamp TEXT, created_at TEXT
    );
    CREATE TABLE conversations (
      id TEXT PRIMARY KEY, patient_id TEXT, therapist_id TEXT, title TEXT,
      last_message_at TEXT, created_at TEXT, updated_at TEXT
    );
    CREATE TABLE messages (
      id TEXT PRIMARY KEY, conversation_id TEXT, sender_id TEXT, content TEXT,
      message_type TEXT, timestamp TEXT, created_at TEXT
    );
    CREATE TABLE chat_messages (
      id TEXT PRIMARY KEY, user_id TEXT, user_role TEXT, conversation_id TEXT,
      role TEXT, message TEXT, tokens_used INTEGER, created_at TEXT
    );
  `);

  const insertUser = db.prepare(
    'INSERT INTO users (id, email, password_hash, name, role, auth_provider) VALUES (?, ?, ?, ?, ?, ?)',
  );
  insertUser.run(PATIENT_A.uid, 'a@example.com', 'x', 'Patient A', 'patient', 'firebase');
  insertUser.run(PATIENT_B.uid, 'b@example.com', 'x', 'Patient B', 'patient', 'firebase');
  insertUser.run(PATIENT_A.therapist, 'ta@example.com', 'x', 'Therapist A', 'therapist', 'firebase');
  insertUser.run(PATIENT_B.therapist, 'tb@example.com', 'x', 'Therapist B', 'therapist', 'firebase');

  const insertPatient = db.prepare(
    'INSERT INTO patients (id, user_id, therapist_id, risk_score, wellbeing_score, current_risk_score) VALUES (?, ?, ?, 0.1, 80, 0.1)',
  );
  insertPatient.run(PATIENT_A.recordId, PATIENT_A.uid, PATIENT_A.therapist);
  insertPatient.run(PATIENT_B.recordId, PATIENT_B.uid, PATIENT_B.therapist);

  db.prepare(
    "INSERT INTO crisis_alerts (id, patient_id, alert_type, severity, description) VALUES ('alert-a', ?, 'sos', 1.0, 'help')",
  ).run(PATIENT_A.recordId);

  db.prepare(
    "INSERT INTO conversations (id, patient_id, therapist_id, title) VALUES ('conv-a', ?, ?, 'Chat')",
  ).run(PATIENT_A.recordId, PATIENT_A.therapist);
  db.prepare(
    "INSERT INTO messages (id, conversation_id, sender_id, content) VALUES ('msg-a', 'conv-a', ?, 'hi')",
  ).run(PATIENT_A.uid);

  db.prepare(
    "INSERT INTO chat_messages (id, user_id, user_role, conversation_id, role, message) VALUES ('cm-a', ?, 'patient', 'ai-conv-a', 'user', 'hello')",
  ).run(PATIENT_A.uid);

  return db;
}

function res() {
  return {
    statusCode: 200,
    body: null,
    status(c) {
      this.statusCode = c;
      return this;
    },
    json(b) {
      this.body = b;
      return this;
    },
  };
}

function routeHandler(router, method, path) {
  const layer = router.stack.find(
    (l) => l.route && l.route.path === path && l.route.methods[method],
  );
  if (!layer) throw new Error(`route not found: ${method} ${path}`);
  return layer.route.stack[layer.route.stack.length - 1].handle;
}

function reqFor(role, userId, params = {}, body = {}) {
  return { userRole: role, userId, params, body, headers: {} };
}

beforeEach(() => {
  mockDb = createDb();
});

afterEach(() => {
  jest.clearAllMocks();
  jest.restoreAllMocks();
  if (mockDb) {
    mockDb.close();
    mockDb = null;
  }
});

describe('canAccessPatient', () => {
  test('patient may access own uid and own patient record id', () => {
    expect(canAccessPatient(reqFor('patient', PATIENT_A.uid), PATIENT_A.uid)).toBe(true);
    expect(canAccessPatient(reqFor('patient', PATIENT_A.uid), PATIENT_A.recordId)).toBe(true);
  });

  test('patient may not access another patient record', () => {
    expect(canAccessPatient(reqFor('patient', PATIENT_A.uid), PATIENT_B.recordId)).toBe(false);
  });

  test('therapist may only access an assigned patient', () => {
    expect(canAccessPatient(reqFor('therapist', PATIENT_A.therapist), PATIENT_A.recordId)).toBe(true);
    expect(canAccessPatient(reqFor('therapist', PATIENT_B.therapist), PATIENT_A.recordId)).toBe(false);
    expect(canAccessPatient(reqFor('therapist', PATIENT_A.therapist), PATIENT_B.recordId)).toBe(false);
  });

  test('admin may access any patient', () => {
    expect(canAccessPatient(reqFor('admin', 'admin-user'), PATIENT_B.recordId)).toBe(true);
  });
});

describe('requirePatientAccess middleware', () => {
  test('denies cross-patient access with 403', () => {
    const resObj = res();
    let nextCalled = false;
    requirePatientAccess(
      { params: { patientId: PATIENT_B.recordId }, body: {}, userRole: 'patient', userId: PATIENT_A.uid },
      resObj,
      () => { nextCalled = true; },
    );
    expect(resObj.statusCode).toBe(403);
    expect(nextCalled).toBe(false);
  });

  test('allows the assigned therapist', () => {
    const resObj = res();
    let nextCalled = false;
    requirePatientAccess(
      { params: { patientId: PATIENT_A.recordId }, body: {}, userRole: 'therapist', userId: PATIENT_A.therapist },
      resObj,
      () => { nextCalled = true; },
    );
    expect(nextCalled).toBe(true);
  });
});

describe('authMiddleware Firebase fallback', () => {
  test('uses checkRevoked=true and does not default a missing role to patient', async () => {
    const verifyIdToken = jest.fn().mockResolvedValue({ uid: 'firebase-user' });
    getFirebaseAdmin.mockReturnValue({ auth: () => ({ verifyIdToken }) });
    jest.spyOn(jwt, 'verify').mockImplementation(() => {
      throw new Error('not a backend jwt');
    });

    const req = { headers: { authorization: 'Bearer fb-token' } };
    const resObj = res();
    let called = false;
    await authMiddleware(req, resObj, () => { called = true; });

    expect(called).toBe(true);
    expect(verifyIdToken).toHaveBeenCalledWith('fb-token', true);
    expect(req.userRole).toBe('');
    expect(req.userRole).not.toBe('patient');
  });

  test('keeps a verified role claim', async () => {
    const verifyIdToken = jest.fn().mockResolvedValue({ uid: 'therapist-user', role: 'therapist' });
    getFirebaseAdmin.mockReturnValue({ auth: () => ({ verifyIdToken }) });
    jest.spyOn(jwt, 'verify').mockImplementation(() => {
      throw new Error('not a backend jwt');
    });

    const req = { headers: { authorization: 'Bearer fb-token' } };
    await authMiddleware(req, res(), () => {});
    expect(req.userRole).toBe('therapist');
  });
});

describe('POST /api/auth/firebase-sync role derivation', () => {
  const handler = routeHandler(authRouter, 'post', '/firebase-sync');

  function adminReturning(decoded) {
    getFirebaseAdmin.mockReturnValue({
      auth: () => ({ verifyIdToken: jest.fn().mockResolvedValue(decoded) }),
    });
  }

  test('ignores req.body.role and provisions a missing claim as patient', async () => {
    adminReturning({ uid: 'new-user', email: 'new@example.com' });
    const req = {
      body: { role: 'therapist', name: 'New User' },
      headers: { authorization: 'Bearer firebase-id-token' },
    };
    const resObj = res();
    await handler(req, resObj);

    expect(resObj.statusCode).toBe(200);
    expect(resObj.body.role).toBe('patient');
    const row = mockDb.prepare('SELECT role FROM users WHERE id = ?').get('new-user');
    expect(row.role).toBe('patient');
  });

  test('a therapist claim provisions a therapist account', async () => {
    adminReturning({ uid: 'new-therapist', email: 'therapist@example.com', role: 'therapist' });
    const req = {
      body: { name: 'New Therapist' },
      headers: { authorization: 'Bearer firebase-id-token' },
    };
    const resObj = res();
    await handler(req, resObj);

    expect(resObj.statusCode).toBe(200);
    expect(resObj.body.role).toBe('therapist');
  });

  test('does not issue backend tokens for an admin account through sync', async () => {
    mockDb.prepare(
      "INSERT INTO users (id, email, password_hash, name, role, auth_provider) VALUES ('admin-exists', 'admin@example.com', 'x', 'Admin', 'admin', 'firebase')",
    ).run();
    adminReturning({ uid: 'admin-exists', email: 'admin@example.com' });
    const req = {
      body: { role: 'patient' },
      headers: { authorization: 'Bearer firebase-id-token' },
    };
    const resObj = res();
    await handler(req, resObj);

    expect(resObj.statusCode).toBe(403);
    expect(mockDb.prepare('SELECT role FROM users WHERE id = ?').get('admin-exists').role).toBe('admin');
  });

  test('never escalates an existing patient via body.role', async () => {
    mockDb.prepare(
      "INSERT INTO users (id, email, password_hash, name, role, auth_provider) VALUES ('existing', 'existing@example.com', 'x', 'Existing', 'patient', 'firebase')",
    ).run();
    adminReturning({ uid: 'existing', email: 'existing@example.com' });
    const req = {
      body: { role: 'therapist' },
      headers: { authorization: 'Bearer firebase-id-token' },
    };
    const resObj = res();
    await handler(req, resObj);

    expect(resObj.body.role).toBe('patient');
    const row = mockDb.prepare('SELECT role FROM users WHERE id = ?').get('existing');
    expect(row.role).toBe('patient');
  });
});

describe('patients route authorization', () => {
  const putHandler = routeHandler(patientsRouter, 'put', '/:patientId');

  test('patients cannot edit protected clinical/assignment fields', async () => {
    const resObj = res();
    await putHandler(
      reqFor('patient', PATIENT_A.uid, { patientId: PATIENT_A.recordId }, { risk_score: 0 }),
      resObj,
    );
    expect(resObj.statusCode).toBe(403);
  });

  test('unassigned therapist is denied (403)', async () => {
    const resObj = res();
    await putHandler(
      reqFor('therapist', PATIENT_B.therapist, { patientId: PATIENT_A.recordId }, { risk_score: 0.9 }),
      resObj,
    );
    expect(resObj.statusCode).toBe(403);
  });

  test('assigned therapist may update the score', async () => {
    const resObj = res();
    await putHandler(
      reqFor('therapist', PATIENT_A.therapist, { patientId: PATIENT_A.recordId }, { risk_score: 0.9 }),
      resObj,
    );
    expect(resObj.statusCode).toBe(200);
    expect(resObj.body.patient.risk_score).toBe(0.9);
  });
});

describe('alerts route authorization', () => {
  const getHandler = routeHandler(alertsRouter, 'get', '/:alertId');
  const patchHandler = routeHandler(alertsRouter, 'patch', '/:alertId');

  test('another patient cannot read the alert', async () => {
    const resObj = res();
    await getHandler(reqFor('patient', PATIENT_B.uid, { alertId: 'alert-a' }), resObj);
    expect(resObj.statusCode).toBe(403);
  });

  test('an unassigned therapist cannot read or update the alert', async () => {
    const readRes = res();
    await getHandler(reqFor('therapist', PATIENT_B.therapist, { alertId: 'alert-a' }), readRes);
    expect(readRes.statusCode).toBe(403);

    const patchRes = res();
    await patchHandler(
      reqFor('therapist', PATIENT_B.therapist, { alertId: 'alert-a' }, { resolved: 1 }),
      patchRes,
    );
    expect(patchRes.statusCode).toBe(403);
  });

  test('the assigned therapist may read and resolve the alert', async () => {
    const readRes = res();
    await getHandler(reqFor('therapist', PATIENT_A.therapist, { alertId: 'alert-a' }), readRes);
    expect(readRes.statusCode).toBe(200);

    const patchRes = res();
    await patchHandler(
      reqFor('therapist', PATIENT_A.therapist, { alertId: 'alert-a' }, { resolved: 1 }),
      patchRes,
    );
    expect(patchRes.statusCode).toBe(200);
    expect(patchRes.body.alert.resolved).toBe(1);
  });
});

describe('messages route conversation authorization', () => {
  const getHandler = routeHandler(messagesRouter, 'get', '/conversations/:conversationId');
  const postHandler = routeHandler(messagesRouter, 'post', '/conversations/:conversationId/messages');

  test('another patient cannot read or post to the conversation', async () => {
    const readRes = res();
    await getHandler(reqFor('patient', PATIENT_B.uid, { conversationId: 'conv-a' }), readRes);
    expect(readRes.statusCode).toBe(403);

    const postRes = res();
    await postHandler(
      reqFor('patient', PATIENT_B.uid, { conversationId: 'conv-a' }, { content: 'sneaky' }),
      postRes,
    );
    expect(postRes.statusCode).toBe(403);
  });

  test('an unassigned therapist cannot read or post to the conversation', async () => {
    const readRes = res();
    await getHandler(reqFor('therapist', PATIENT_B.therapist, { conversationId: 'conv-a' }), readRes);
    expect(readRes.statusCode).toBe(403);

    const postRes = res();
    await postHandler(
      reqFor('therapist', PATIENT_B.therapist, { conversationId: 'conv-a' }, { content: 'sneaky' }),
      postRes,
    );
    expect(postRes.statusCode).toBe(403);
  });

  test('participants may read and post', async () => {
    const readRes = res();
    await getHandler(reqFor('patient', PATIENT_A.uid, { conversationId: 'conv-a' }), readRes);
    expect(readRes.statusCode).toBe(200);

    const therapistRes = res();
    await getHandler(reqFor('therapist', PATIENT_A.therapist, { conversationId: 'conv-a' }), therapistRes);
    expect(therapistRes.statusCode).toBe(200);

    const postRes = res();
    await postHandler(
      reqFor('patient', PATIENT_A.uid, { conversationId: 'conv-a' }, { content: 'hello again' }),
      postRes,
    );
    expect(postRes.statusCode).toBe(201);
  });
});

describe('chat route conversation authorization', () => {
  const getHandler = routeHandler(chatRouter, 'get', '/conversation/:conversationId');

  test('another user cannot read the AI conversation', async () => {
    const resObj = res();
    await getHandler(reqFor('patient', PATIENT_B.uid, { conversationId: 'ai-conv-a' }), resObj);
    expect(resObj.statusCode).toBe(403);
  });

  test('the owner may read the AI conversation', async () => {
    const resObj = res();
    await getHandler(reqFor('patient', PATIENT_A.uid, { conversationId: 'ai-conv-a' }), resObj);
    expect(resObj.statusCode).toBe(200);
  });
});
