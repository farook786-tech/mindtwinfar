// Authorization regression tests for least-privilege patient access.
//
// These cover the bug where ANY therapist could read/write ANY patient's
// records (the old `if (req.userRole === 'therapist') return true` branch),
// and where patient-scoped routes had no check at all.

const mockPatients = [
  { id: 'patient-1', user_id: 'uid-patient-1', therapist_id: 'uid-therapist-1' },
  { id: 'patient-2', user_id: 'uid-patient-2', therapist_id: 'uid-therapist-2' },
];

jest.mock('../src/database/Database', () => ({
  getInstance: () => ({
    getDB: () => ({
      prepare: (sql) => ({
        get: (...args) => {
          if (!sql.includes('FROM patients')) return undefined;
          return mockPatients.find(
            (p) => args.includes(p.id) || args.includes(p.user_id),
          );
        },
      }),
    }),
  }),
}));

const {
  canAccessPatient,
  requirePatientAccess,
} = require('../src/middleware/auth');

function callMiddleware(req) {
  const res = {
    statusCode: null,
    status(code) {
      this.statusCode = code;
      return this;
    },
    json() {
      return this;
    },
  };
  const next = jest.fn();
  requirePatientAccess(req, res, next);
  return { res, next };
}

describe('canAccessPatient least-privilege contract', () => {
  test('admin may access any patient', () => {
    expect(canAccessPatient({ userId: 'admin-1', userRole: 'admin' }, 'patient-1')).toBe(true);
  });

  test('a patient may access their own record by uid or internal id', () => {
    const req = { userId: 'uid-patient-1', userRole: 'patient' };
    expect(canAccessPatient(req, 'uid-patient-1')).toBe(true);
    expect(canAccessPatient(req, 'patient-1')).toBe(true);
  });

  test('a patient may not access another patient record', () => {
    expect(canAccessPatient(
      { userId: 'uid-patient-1', userRole: 'patient' },
      'patient-2',
    )).toBe(false);
    expect(canAccessPatient(
      { userId: 'uid-patient-1', userRole: 'patient' },
      'uid-patient-2',
    )).toBe(false);
  });

  test('only the assigned therapist may access the patient', () => {
    expect(canAccessPatient(
      { userId: 'uid-therapist-1', userRole: 'therapist' },
      'patient-1',
    )).toBe(true);
    expect(canAccessPatient(
      { userId: 'uid-therapist-2', userRole: 'therapist' },
      'patient-1',
    )).toBe(false);
  });

  test('a therapist may not access an unknown or unlinked patient', () => {
    expect(canAccessPatient(
      { userId: 'uid-therapist-1', userRole: 'therapist' },
      'unknown-patient',
    )).toBe(false);
  });

  test('missing patient id is never authorised', () => {
    expect(canAccessPatient(
      { userId: 'uid-therapist-1', userRole: 'therapist' },
      '',
    )).toBe(false);
  });
});

describe('requirePatientAccess middleware', () => {
  test('rejects an unassigned therapist with 403', () => {
    const { res, next } = callMiddleware({
      userId: 'uid-therapist-2',
      userRole: 'therapist',
      params: { patientId: 'patient-1' },
      body: {},
    });
    expect(res.statusCode).toBe(403);
    expect(next).not.toHaveBeenCalled();
  });

  test('allows the assigned therapist', () => {
    const { res, next } = callMiddleware({
      userId: 'uid-therapist-1',
      userRole: 'therapist',
      params: { patientId: 'patient-1' },
      body: {},
    });
    expect(res.statusCode).toBeNull();
    expect(next).toHaveBeenCalledTimes(1);
  });

  test('allows a patient acting on their own record', () => {
    const { res, next } = callMiddleware({
      userId: 'uid-patient-2',
      userRole: 'patient',
      params: {},
      body: { patientId: 'patient-2' },
    });
    expect(res.statusCode).toBeNull();
    expect(next).toHaveBeenCalledTimes(1);
  });
});
