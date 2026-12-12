'use strict';

const {
  deleteAccount,
  deleteFirestoreData,
  deleteSqliteData,
} = require('../src/services/AccountDeletionService');

function makeFirestore(seed = {}) {
  const store = new Map();
  for (const [name, docs] of Object.entries(seed)) {
    store.set(name, new Map(Object.entries(docs)));
  }
  const touched = { deleted: [], updated: [] };

  const colStore = (name) => {
    if (!store.has(name)) store.set(name, new Map());
    return store.get(name);
  };

  const matches = (data, filter) => {
    const value = data[filter.field];
    if (filter.op === 'array-contains') {
      return Array.isArray(value) && value.includes(filter.value);
    }
    return value === filter.value;
  };

  const docRef = (name, id) => ({
    id,
    path: `${name}/${id}`,
    delete: async () => {
      const removed = colStore(name).delete(id);
      if (removed) touched.deleted.push(`${name}/${id}`);
    },
  });

  const makeQuery = (name, filters) => {
    let max = Infinity;
    const q = {
      limit(n) {
        max = n;
        return q;
      },
      async get() {
        const entries = [...colStore(name).entries()]
          .filter(([, data]) => filters.every((f) => matches(data, f)))
          .slice(0, max);
        const docs = entries.map(([id, data]) => ({
          id,
          ref: docRef(name, id),
          data: () => data,
        }));
        return { empty: docs.length === 0, size: docs.length, docs };
      },
    };
    return q;
  };

  const db = {
    collection(name) {
      return {
        name,
        doc: (id) => docRef(name, id),
        where: (field, op, value) => makeQuery(name, [{ field, op, value }]),
      };
    },
    batch() {
      const ops = [];
      return {
        delete: (ref) => ops.push({ type: 'delete', ref }),
        update: (ref, data) => ops.push({ type: 'update', ref, data }),
        commit: async () => {
          for (const op of ops) {
            if (op.type === 'delete') {
              await op.ref.delete();
            } else {
              const [collectionName, id] = op.ref.path.split('/');
              const existing = colStore(collectionName).get(id) || {};
              Object.assign(existing, op.data);
              colStore(collectionName).set(id, existing);
              touched.updated.push(`${collectionName}/${id}`);
            }
          }
        },
      };
    },
    async recursiveDelete(ref) {
      const [collectionName, id] = ref.path.split('/');
      const removed = colStore(collectionName).delete(id);
      if (removed) touched.deleted.push(ref.path);
    },
    snapshot: () =>
      Object.fromEntries(
        [...store.entries()].map(([name, docs]) => [
          name,
          [...docs.entries()].map(([id, data]) => ({ id, ...data })),
        ]),
      ),
  };

  return { db, touched };
}

function makeDatabase({ user, patient = null, conversationIds = [] } = {}) {
  const statements = [];
  return {
    statements,
    prepare(sql) {
      const normalized = sql.replace(/\s+/g, ' ').trim();
      return {
        get: () => (normalized.startsWith('SELECT id FROM patients') ? patient : user),
        all: (a, b) => {
          if (normalized.includes('FROM conversations')) return conversationIds.map((id) => ({ id }));
          return [];
        },
        run: (...args) => {
          statements.push({ sql: normalized, args });
          return { changes: normalized.startsWith('DELETE') ? 1 : 1 };
        },
      };
    },
    transaction(fn) {
      return fn;
    },
  };
}

function fakeAdmin({ seed, authDelete = async () => {} } = {}) {
  const firestore = makeFirestore(seed);
  return {
    firestore: () => firestore.db,
    auth: () => ({ deleteUser: authDelete }),
    _firestore: firestore,
  };
}

describe('AccountDeletionService', () => {
  test('patient deletion removes only that patient from Firestore and SQLite', async () => {
    const admin = fakeAdmin({
      seed: {
        daily_logs: {
          l1: { patientId: 'p1' },
          l2: { patientId: 'p1' },
          other: { patientId: 'p2' },
        },
        caregiver_links: {
          link1: { patientId: 'p1', caregiverUid: 'c1' },
          link2: { patientId: 'p2', caregiverUid: 'c2' },
        },
        fcm_tokens: { t1: { uid: 'p1' }, t2: { uid: 'p2' } },
        chats: {
          chat1: { participants: ['p1', 't1'] },
          chat2: { participants: ['p2', 't1'] },
        },
        users: { p1: { role: 'patient' }, p2: { role: 'patient' } },
        alert_cooldowns: { p1: { until: 1 } },
      },
    });
    const database = makeDatabase({
      user: { id: 'p1', email: 'P1@Example.com', role: 'patient' },
      patient: { id: 'internal-p1' },
      conversationIds: ['conv1'],
    });

    const summary = await deleteAccount({
      admin, database, uid: 'p1', logger: { info() {} },
    });

    const left = admin._firestore.db.snapshot();
    expect(left.daily_logs).toEqual([{ id: 'other', patientId: 'p2' }]);
    expect(left.caregiver_links).toEqual([
      { id: 'link2', patientId: 'p2', caregiverUid: 'c2' },
    ]);
    expect(left.fcm_tokens).toEqual([{ id: 't2', uid: 'p2' }]);
    expect(left.chats).toEqual([{ id: 'chat2', participants: ['p2', 't1'] }]);
    expect(left.users).toEqual([{ id: 'p2', role: 'patient' }]);
    expect(left.alert_cooldowns).toEqual([]);
    expect(summary.authDeleted).toBe(true);

    const sql = database.statements.map((s) => s.sql);
    expect(sql).toContain('DELETE FROM daily_logs WHERE patient_id = ?');
    expect(sql).toContain('DELETE FROM users WHERE id = ?');
    expect(sql).toContain('DELETE FROM messages WHERE conversation_id = ?');
  });

  test('therapist deletion unassigns patients and removes owned appointments', async () => {
    const admin = fakeAdmin({
      seed: {
        appointments: {
          a1: { therapistId: 't1', patientId: 'p1' },
          a2: { therapistId: 't2', patientId: 'p2' },
        },
        users: {
          t1: { role: 'therapist' },
          p1: { role: 'patient', therapistId: 't1' },
          p2: { role: 'patient', therapistId: 't2' },
        },
        invite_codes: { ABC: { therapistId: 't1' }, XYZ: { therapistId: 't2' } },
      },
    });
    const database = makeDatabase({
      user: { id: 't1', email: 'doc@example.com', role: 'therapist' },
    });

    await deleteAccount({ admin, database, uid: 't1', logger: { info() {} } });

    const left = admin._firestore.db.snapshot();
    expect(left.appointments).toEqual([
      { id: 'a2', therapistId: 't2', patientId: 'p2' },
    ]);
    expect(left.invite_codes).toEqual([
      { id: 'XYZ', therapistId: 't2' },
    ]);
    expect(left.users.find((u) => u.id === 'p1').therapistId).toBeNull();
    expect(left.users.find((u) => u.id === 'p2').therapistId).toBe('t2');
  });

  test('is idempotent when the Auth account is already gone', async () => {
    const admin = fakeAdmin({
      authDelete: async () => {
        const error = new Error('no user');
        error.code = 'auth/user-not-found';
        throw error;
      },
    });
    const database = makeDatabase({
      user: { id: 'p1', role: 'patient' },
      patient: { id: 'internal-p1' },
    });

    const summary = await deleteAccount({
      admin, database, uid: 'p1', logger: { info() {} },
    });
    expect(summary.authDeleted).toBe(true);
  });

  test('fails closed without Firebase Admin', async () => {
    const database = makeDatabase({ user: { id: 'p1', role: 'patient' } });
    await expect(
      deleteAccount({ admin: null, database, uid: 'p1', logger: { info() {} } }),
    ).rejects.toThrow('Firebase Admin is not configured');
  });

  test('SQLite plan removes patient children before the parent row', () => {
    const database = makeDatabase({
      user: { id: 'p1', email: 'p1@example.com', role: 'patient' },
      patient: { id: 'internal-p1' },
      conversationIds: ['conv1'],
    });

    const deleted = deleteSqliteData(database, {
      uid: 'p1', email: 'p1@example.com', role: 'patient',
    });

    const sql = database.statements.map((s) => s.sql);
    expect(sql.indexOf('DELETE FROM daily_logs WHERE patient_id = ?'))
      .toBeLessThan(sql.indexOf('DELETE FROM patients WHERE user_id = ?'));
    expect(sql.indexOf('DELETE FROM messages WHERE conversation_id = ?'))
      .toBeLessThan(sql.indexOf('DELETE FROM conversations WHERE patient_id = ?'));
    expect(deleted).toBeDefined();
  });
});
