'use strict';

const { sweepUnacknowledgedCrises } = require('../src/firebase/crisisEscalationSweep');

describe('sweepUnacknowledgedCrises', () => {
  test('escalates unacknowledged critical crisis past SLA and notifies therapist + consented caregiver', async () => {
    const updates = [];
    const pushes = [];
    const fakeDoc = {
      id: 'evt_1',
      data: () => ({
        patientId: 'pat_1',
        therapistId: 'ther_1',
        patientName: 'Asha',
        title: 'SOS',
        acknowledged: false,
        severity: 'critical',
        timestamp: 100000,
      }),
      ref: {
        update: async (payload) => {
          updates.push(payload);
        },
      },
    };
    const fakeCaregiverLink = {
      id: 'pat_1_care_1',
      data: () => ({
        patientId: 'pat_1',
        caregiverUid: 'care_1',
        status: 'active',
        consent: { shareCrisisAlerts: true },
      }),
    };

<<<<<<< HEAD
    const query = {
      where: () => query,
      orderBy: () => query,
      limit: () => query,
      startAfter: () => query,
      get: async () => ({ size: 1, docs: [fakeDoc] }),
    };

    const fakeDb = () => ({
      collection: (name) => {
        if (name === 'crisis_events') return query;
=======
    const fakeDb = () => ({
      collection: (name) => {
        if (name === 'crisis_events') {
          return {
            where: () => ({
              limit: () => ({
                get: async () => ({ size: 1, docs: [fakeDoc] }),
              }),
            }),
          };
        }
>>>>>>> c33b9b9 (Add MindTwin prototype)
        if (name === 'caregiver_links') {
          return {
            where: () => ({
              where: () => ({
                get: async () => ({ docs: [fakeCaregiverLink] }),
              }),
            }),
          };
        }
        throw new Error(`Unexpected collection ${name}`);
      },
    });

    const result = await sweepUnacknowledgedCrises({
      db: fakeDb,
      Timestamp: { fromMillis: (ms) => ms },
      FieldValue: { serverTimestamp: () => 'SERVER_TS' },
<<<<<<< HEAD
      // Push API takes a single object (uid + payload). Positional calls used
      // to silently drop every escalation push because uid was undefined.
      sendPushToUser: async (payload) => {
        pushes.push(payload);
=======
      sendPushToUser: async (uid, payload) => {
        pushes.push({ uid, payload });
>>>>>>> c33b9b9 (Add MindTwin prototype)
      },
      logger: { warn: () => {}, info: () => {} },
      slaMs: 5 * 60 * 1000,
      nowMs: 1000000,
    });

    expect(result).toEqual({ checked: 1, escalated: 1 });
    expect(updates).toHaveLength(1);
    expect(updates[0].escalationLevel).toBe(1);
    expect(pushes).toHaveLength(2);
    expect(pushes.map((p) => p.uid)).toEqual(['ther_1', 'care_1']);
<<<<<<< HEAD
    expect(pushes[0]).toMatchObject({ app: 'therapist', channelId: 'clinical_critical' });
    expect(pushes[1]).toMatchObject({ app: 'patient', channelId: 'clinical_critical' });
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
  });
});
