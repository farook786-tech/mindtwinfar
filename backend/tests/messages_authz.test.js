/**
 * Authorization regression tests for /api/messages.
 *
 * The old routes read and wrote any conversation by id (IDOR): any signed-in
 * user could open another patient's thread or inject messages into it. These
 * tests pin the participant check.
 */

const mockConversation = {
  id: 'conv-1',
  patient_id: 'patient-1',
  therapist_id: 'uid-therapist',
  patient_user_id: 'uid-patient',
  patient_therapist_id: 'uid-therapist',
};

jest.mock('../src/middleware/auth', () => ({
  authMiddleware: (req, res, next) => next(),
  findPatientRow: (id) => ({ id: 'patient-1', user_id: 'uid-patient', therapist_id: 'uid-therapist' }),
}));

jest.mock('../src/database/Database', () => ({
  getInstance: () => ({
    getDB: () => ({
      prepare: (sql) => ({
        get: () => (sql.includes('FROM conversations') ? mockConversation : undefined),
        all: () => [],
        run: () => ({ changes: 1 }),
      }),
    }),
  }),
}));

const router = require('../src/routes/messages');

const findHandler = (path, method) => {
  const layer = router.stack.find(
    (l) => l.route && l.route.path === path && l.route.methods[method],
  );
  return layer.route.stack[layer.route.stack.length - 1].handle;
};

const readHandler = findHandler('/conversations/:conversationId', 'get');
const sendHandler = findHandler('/conversations/:conversationId/messages', 'post');

function makeRes() {
  return {
    statusCode: 200,
    body: null,
    status(code) { this.statusCode = code; return this; },
    json(body) { this.body = body; return this; },
  };
}

describe('GET /api/messages/conversations/:id', () => {
  test('rejects a signed-in stranger (403)', () => {
    const res = makeRes();
    readHandler(
      { params: { conversationId: 'conv-1' }, userId: 'uid-stranger', userRole: 'patient' },
      res,
    );
    expect(res.statusCode).toBe(403);
  });

  test('allows the patient participant', () => {
    const res = makeRes();
    readHandler(
      { params: { conversationId: 'conv-1' }, userId: 'uid-patient', userRole: 'patient' },
      res,
    );
    expect(res.statusCode).toBe(200);
    expect(res.body.messages).toEqual([]);
  });

  test('allows the assigned therapist and an admin', () => {
    for (const [userId, role] of [['uid-therapist', 'therapist'], ['uid-admin', 'admin']]) {
      const res = makeRes();
      readHandler({ params: { conversationId: 'conv-1' }, userId, userRole: role }, res);
      expect(res.statusCode).toBe(200);
    }
  });
});

describe('POST /api/messages/conversations/:id/messages', () => {
  test('rejects a non-participant before writing (403)', () => {
    const res = makeRes();
    sendHandler(
      {
        params: { conversationId: 'conv-1' },
        body: { content: 'injected' },
        userId: 'uid-stranger',
        userRole: 'patient',
      },
      res,
    );
    expect(res.statusCode).toBe(403);
  });
});
