const express = require('express');
const { v4: uuidv4 } = require('uuid');
const DatabaseService = require('../database/Database');
const NotificationService = require('../services/NotificationService');
const { authMiddleware, requirePatientAccess } = require('../middleware/auth');

const router = express.Router();
const db = DatabaseService.getInstance();
const notificationService = new NotificationService();

<<<<<<< HEAD
=======
// Load an alert together with the owning patient's identity/assignment so the
// caller can be authorized against the same source of truth as the other routes.
function loadAlertWithPatient(database, alertId) {
  return database.prepare(`
    SELECT ca.*,
           p.user_id AS patient_user_id,
           p.therapist_id AS patient_therapist_id
    FROM crisis_alerts ca
    LEFT JOIN patients p ON ca.patient_id = p.id
    WHERE ca.id = ?
  `).get(alertId);
}

// A patient may read their own alerts; only the patient's assigned therapist
// (or an admin) may read someone else's alert. Mirrors firestore.rules.
function canViewAlert(req, alert) {
  if (req.userRole === 'admin') return true;
  if (alert.patient_id === req.userId) return true;
  if (alert.patient_user_id && alert.patient_user_id === req.userId) return true;
  if (req.userRole === 'therapist' && alert.patient_therapist_id === req.userId) return true;
  return false;
}

>>>>>>> c33b9b9 (Add MindTwin prototype)
// POST /api/alerts/sos
// Patient-triggered SOS. Creates a crisis alert and notifies the patient's
// assigned therapist in real time.
router.post('/sos', authMiddleware, requirePatientAccess, async (req, res) => {
  try {
    const { patientId, description } = req.body;

    if (!patientId) {
      return res.status(400).json({ error: 'patientId required' });
    }

    const database = db.getDB();
    const patient = database.prepare(
      'SELECT id, user_id, therapist_id FROM patients WHERE user_id = ? OR id = ?',
    ).get(patientId, patientId);

    if (!patient) {
      return res.status(404).json({ error: 'Patient not found' });
    }

    const alertId = uuidv4();
    const message = description || 'Patient triggered an SOS alert from the app.';
    database.prepare(`
      INSERT INTO crisis_alerts (id, patient_id, alert_type, severity, description)
      VALUES (?, ?, 'sos', 1.0, ?)
    `).run(alertId, patient.id, message);

    if (patient.therapist_id) {
      let patientName = patientId;
      try {
        const user = database.prepare('SELECT name FROM users WHERE id = ?').get(patient.user_id);
        if (user && user.name) patientName = user.name;
      } catch (_) {}

      notificationService.sendClinicalAlertNotification(
        patient.therapist_id,
        patientName,
        'sos',
        'critical',
        message,
        1,
        1,
      );
    }

    res.status(201).json({
      success: true,
      id: alertId,
      message: 'SOS alert sent to your therapist',
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

<<<<<<< HEAD
// Load an alert together with the owning patient's identities so every read
// and write can be authorised (the alert row itself only stores patient_id).
const loadAlert = (alertId) => {
  try {
    return db.getDB().prepare(`
      SELECT ca.*, p.user_id AS patient_user_id, p.therapist_id AS patient_therapist_id
      FROM crisis_alerts ca
      LEFT JOIN patients p ON ca.patient_id = p.id
      WHERE ca.id = ?
    `).get(alertId) || null;
  } catch (_) {
    return null;
  }
};

const canAccessAlert = (req, alert) => {
  if (!alert) return false;
  if (req.userRole === 'admin') return true;
  return alert.patient_user_id === req.userId
    || alert.patient_therapist_id === req.userId;
};

=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
// Get alerts for current user (therapist or patient)
router.get('/', authMiddleware, (req, res) => {
  try {
    const database = db.getDB();
    
    // Get alerts for therapist's patients or patient's own alerts
    const alerts = database.prepare(`
      SELECT ca.*, p.user_id, u.name
      FROM crisis_alerts ca
      JOIN patients p ON ca.patient_id = p.id
      JOIN users u ON p.user_id = u.id
      WHERE p.therapist_id = ? OR p.user_id = ?
      ORDER BY ca.timestamp DESC
      LIMIT 50
    `).all(req.userId, req.userId);

    res.json({ alerts });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Get alert by ID
router.get('/:alertId', authMiddleware, (req, res) => {
  try {
<<<<<<< HEAD
    const alert = loadAlert(req.params.alertId);
=======
    const database = db.getDB();
    const alert = loadAlertWithPatient(database, req.params.alertId);
>>>>>>> c33b9b9 (Add MindTwin prototype)

    if (!alert) {
      return res.status(404).json({ error: 'Alert not found' });
    }
<<<<<<< HEAD
    if (!canAccessAlert(req, alert)) {
      return res.status(403).json({ error: 'Access denied' });
=======

    if (!canViewAlert(req, alert)) {
      return res.status(403).json({ error: 'Access denied to this alert' });
>>>>>>> c33b9b9 (Add MindTwin prototype)
    }

    res.json({ alert });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

<<<<<<< HEAD
// Update alert status (only the patient's therapist or an admin).
router.patch('/:alertId', authMiddleware, (req, res) => {
  try {
    const database = db.getDB();
    const existing = loadAlert(req.params.alertId);
=======
// Update alert status
router.patch('/:alertId', authMiddleware, (req, res) => {
  try {
    const database = db.getDB();
    const existing = loadAlertWithPatient(database, req.params.alertId);
>>>>>>> c33b9b9 (Add MindTwin prototype)

    if (!existing) {
      return res.status(404).json({ error: 'Alert not found' });
    }
<<<<<<< HEAD
    const isOwnerTherapist = existing.patient_therapist_id === req.userId;
    if (req.userRole !== 'admin' && !isOwnerTherapist) {
      return res.status(403).json({ error: 'Only the assigned therapist can update this alert' });
=======

    // Only the patient's assigned therapist (or an admin) may change an alert.
    // Patients can raise SOS alerts but must not resolve/alter their severity.
    const isAssignedTherapist =
      req.userRole === 'therapist' && existing.patient_therapist_id === req.userId;
    if (req.userRole !== 'admin' && !isAssignedTherapist) {
      return res.status(403).json({ error: 'Access denied to this alert' });
>>>>>>> c33b9b9 (Add MindTwin prototype)
    }

    const { resolved, severity, description } = req.body;

<<<<<<< HEAD
    if (resolved !== undefined && typeof resolved !== 'boolean' && resolved !== 0 && resolved !== 1) {
      return res.status(400).json({ error: 'resolved must be a boolean' });
    }
    if (severity !== undefined && severity !== null
        && (typeof severity !== 'number' || !Number.isFinite(severity) || severity < 0 || severity > 10)) {
      return res.status(400).json({ error: 'severity must be a number between 0 and 10' });
    }
    if (description !== undefined && description !== null
        && (typeof description !== 'string' || description.length > 5000)) {
      return res.status(400).json({ error: 'description must be a string of at most 5000 characters' });
    }

=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
    const updateStmt = database.prepare(`
      UPDATE crisis_alerts
      SET resolved = COALESCE(?, resolved),
          severity = COALESCE(?, severity),
          description = COALESCE(?, description),
          resolved_at = CASE WHEN ? = 1 THEN CURRENT_TIMESTAMP ELSE resolved_at END
      WHERE id = ?
    `);

<<<<<<< HEAD
    const resolvedFlag = resolved === undefined
      ? null
      : (resolved === true || resolved === 1 ? 1 : 0);
    updateStmt.run(
      resolvedFlag,
      severity ?? null,
      description ?? null,
      resolvedFlag,
      req.params.alertId,
    );
=======
    updateStmt.run(resolved, severity, description, resolved, req.params.alertId);
>>>>>>> c33b9b9 (Add MindTwin prototype)

    const alert = database.prepare('SELECT * FROM crisis_alerts WHERE id = ?')
      .get(req.params.alertId);

    res.json({ alert, message: 'Alert updated' });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
