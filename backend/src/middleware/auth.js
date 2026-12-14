const jwt = require('jsonwebtoken');
const DatabaseService = require('../database/Database');
const { getFirebaseAdmin } = require('../services/FirebaseAdmin');

const authMiddleware = async (req, res, next) => {
  try {
    const token = req.headers.authorization?.split(' ')[1];
    
    if (!token) {
      return res.status(401).json({ error: 'Token required' });
    }

    try {
      const decoded = jwt.verify(token, process.env.JWT_SECRET);
      req.userId = decoded.id || decoded.userId;
      req.userRole = decoded.role;
      return next();
    } catch (_) {
      // Fallback: accept a valid Firebase ID token (used when client session
      // is restored via Firebase Auth without a local backend JWT).
      const admin = getFirebaseAdmin();
      if (admin) {
<<<<<<< HEAD
        const fbDecoded = await admin.auth().verifyIdToken(token);
        req.userId = fbDecoded.uid;
        req.userRole = fbDecoded.role || 'patient';
=======
        // checkRevoked=true so a token invalidated by an admin (password
        // change, disabled account, explicit revocation) cannot keep working.
        const fbDecoded = await admin.auth().verifyIdToken(token, true);
        req.userId = fbDecoded.uid;
        // SECURITY: never default a missing role claim to 'patient' (or any
        // privileged role). An absent claim means "no clinical privileges";
        // only self-access by uid is still allowed downstream.
        req.userRole = typeof fbDecoded.role === 'string' ? fbDecoded.role : '';
>>>>>>> c33b9b9 (Add MindTwin prototype)
        return next();
      }
      throw new Error('Invalid token');
    }
  } catch (error) {
    res.status(401).json({ error: 'Invalid or expired token' });
  }
};

const requireRole = (allowedRoles) => {
  return (req, res, next) => {
    if (!allowedRoles.includes(req.userRole)) {
      return res.status(403).json({ error: 'Access denied' });
    }
    next();
  };
};

<<<<<<< HEAD
// Resolve a patient row from either the internal patient id or the user id
// (Firebase UID for Firebase accounts).
const findPatientRow = (idOrUserId) => {
  if (!idOrUserId) return null;
  try {
    return DatabaseService.getInstance().getDB()
      .prepare('SELECT id, user_id, therapist_id FROM patients WHERE id = ? OR user_id = ? LIMIT 1')
      .get(idOrUserId, idOrUserId) || null;
  } catch (_) {
    return null;
  }
};

// Returns true when the authenticated caller may access the given patient
// record. Least privilege:
//   * admin: any patient
//   * patient: only their own record (internal id or user id)
//   * therapist: only a patient currently assigned to them
//     (patients.therapist_id == caller), never an arbitrary patient.
const canAccessPatient = (req, patientId) => {
  if (!patientId) return false;
  if (req.userRole === 'admin') return true;
  if (patientId === req.userId) return true;

  const patient = findPatientRow(patientId);
  if (!patient) return false;
  if (patient.user_id === req.userId) return true;
  if (req.userRole === 'therapist' && patient.therapist_id === req.userId) return true;
  return false;
};

// Middleware: rejects a patient who tries to access another patient's record,
// and rejects a therapist who is not assigned to the patient.
=======
// Returns true when the authenticated caller may access the given patient record.
// Admin may access any record; a patient may only access their own record
// (identified by their Firebase UID or their local patient profile id); a
// therapist may only access a patient assigned to them (`patients.therapist_id`).
// This mirrors firestore.rules isTherapistOf() / sessionBrief.js.
const canAccessPatient = (req, patientId) => {
  if (!patientId) return true;
  if (req.userRole === 'admin') return true;
  if (patientId === req.userId) return true;
  try {
    const database = DatabaseService.getInstance().getDB();
    const row = database.prepare(
      'SELECT id, user_id, therapist_id FROM patients WHERE id = ? OR user_id = ?'
    ).get(patientId, patientId);
    if (!row) return false;
    if (row.user_id === req.userId) return true;
    // Therapists only get access to patients actually assigned to them.
    if (req.userRole === 'therapist' && row.therapist_id === req.userId) return true;
  } catch (_) {}
  return false;
};

// Middleware: rejects a patient who tries to access another patient's record.
>>>>>>> c33b9b9 (Add MindTwin prototype)
const requirePatientAccess = (req, res, next) => {
  const patientId = req.params.patientId || req.body.patientId;
  if (patientId && !canAccessPatient(req, patientId)) {
    return res.status(403).json({ error: 'Access denied to this patient record' });
  }
  next();
};

// Middleware: therapist-scoped endpoints must reference the caller's own account.
const requireTherapistSelf = (req, res, next) => {
  const therapistId =
    req.params.therapistId || req.body.therapistId || req.query.therapistId;
  if (therapistId && req.userRole !== 'admin' && req.userId !== therapistId) {
    return res.status(403).json({ error: 'Access denied to this therapist account' });
  }
  next();
};

module.exports = {
  authMiddleware,
  requireRole,
  canAccessPatient,
<<<<<<< HEAD
  findPatientRow,
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
  requirePatientAccess,
  requireTherapistSelf
};
