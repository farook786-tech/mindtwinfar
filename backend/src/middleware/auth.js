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
        const fbDecoded = await admin.auth().verifyIdToken(token, true);
        req.userId = fbDecoded.uid;
        req.userRole = typeof fbDecoded.role === 'string' ? fbDecoded.role : '';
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
  findPatientRow,
  requirePatientAccess,
  requireTherapistSelf
};
