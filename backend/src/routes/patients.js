const express = require('express');
const { v4: uuidv4 } = require('uuid');
const DatabaseService = require('../database/Database');
const { authMiddleware, requireRole, requirePatientAccess } = require('../middleware/auth');

const router = express.Router();
const db = DatabaseService.getInstance();

// Get all patients (therapist view)
router.get('/', authMiddleware, requireRole(['therapist']), (req, res) => {
  try {
    const database = db.getDB();
    const patients = database.prepare(`
      SELECT p.*, u.name, u.email 
      FROM patients p
      JOIN users u ON p.user_id = u.id
      WHERE p.therapist_id = ?
      ORDER BY p.updated_at DESC
    `).all(req.userId);

    res.json({ patients });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Get patient by ID
<<<<<<< HEAD
router.get('/:patientId', authMiddleware, requirePatientAccess, (req, res) => {
=======
router.get('/:patientId', authMiddleware, (req, res) => {
>>>>>>> c33b9b9 (Add MindTwin prototype)
  try {
    const database = db.getDB();
    const patient = database.prepare(`
      SELECT p.*, u.name, u.email 
      FROM patients p
      JOIN users u ON p.user_id = u.id
<<<<<<< HEAD
      WHERE p.id = ? OR p.user_id = ?
    `).get(req.params.patientId, req.params.patientId);
=======
      WHERE p.id = ?
    `).get(req.params.patientId);
>>>>>>> c33b9b9 (Add MindTwin prototype)

    if (!patient) {
      return res.status(404).json({ error: 'Patient not found' });
    }

<<<<<<< HEAD
=======
    // Check authorization
    if (patient.user_id !== req.userId && patient.therapist_id !== req.userId) {
      return res.status(403).json({ error: 'Access denied' });
    }

>>>>>>> c33b9b9 (Add MindTwin prototype)
    res.json({ patient });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Update patient
<<<<<<< HEAD
router.put('/:patientId', authMiddleware, requirePatientAccess, (req, res) => {
  try {
    const database = db.getDB();
    const patient = database.prepare('SELECT * FROM patients WHERE id = ? OR user_id = ?')
      .get(req.params.patientId, req.params.patientId);
=======
router.put('/:patientId', authMiddleware, (req, res) => {
  try {
    const database = db.getDB();
    const patient = database.prepare('SELECT * FROM patients WHERE id = ?')
      .get(req.params.patientId);
>>>>>>> c33b9b9 (Add MindTwin prototype)

    if (!patient) {
      return res.status(404).json({ error: 'Patient not found' });
    }

<<<<<<< HEAD
    const { risk_score, wellbeing_score, current_risk_score, therapist_id } = req.body;

    // Clinical scores must be finite numbers in range. Reassigning a patient to
    // another therapist is an administrative action, never a patient- or
    // therapist-side edit.
    for (const [name, value] of Object.entries({ risk_score, wellbeing_score, current_risk_score })) {
      if (value !== undefined && value !== null) {
        if (typeof value !== 'number' || !Number.isFinite(value) || value < 0 || value > 100) {
          return res.status(400).json({ error: `${name} must be a number between 0 and 100` });
        }
      }
    }
    if (therapist_id !== undefined && req.userRole !== 'admin') {
      return res.status(403).json({ error: 'Only an administrator can reassign a therapist' });
    }

=======
    // Only patient or their therapist can update
    if (patient.user_id !== req.userId && patient.therapist_id !== req.userId) {
      return res.status(403).json({ error: 'Access denied' });
    }

    // SECURITY: Patients must not be able to rewrite their own clinical
    // scores or reassign themselves to another therapist. Only therapists
    // (and admins) may set these fields.
    const isPrivileged = req.userRole === 'therapist' || req.userRole === 'admin';
    const protectedFields = ['therapist_id', 'risk_score', 'wellbeing_score', 'current_risk_score'];
    const body = req.body || {};
    if (!isPrivileged && protectedFields.some((field) => body[field] !== undefined)) {
      return res.status(403).json({ error: 'Patients cannot modify clinical scores or therapist assignment' });
    }

    const { risk_score, wellbeing_score, current_risk_score, therapist_id } = isPrivileged ? body : {};

>>>>>>> c33b9b9 (Add MindTwin prototype)
    const stmt = database.prepare(`
      UPDATE patients 
      SET risk_score = COALESCE(?, risk_score),
          wellbeing_score = COALESCE(?, wellbeing_score),
          current_risk_score = COALESCE(?, current_risk_score),
          therapist_id = COALESCE(?, therapist_id),
          updated_at = CURRENT_TIMESTAMP
      WHERE id = ?
    `);

    stmt.run(risk_score, wellbeing_score, current_risk_score, therapist_id, req.params.patientId);

    const updatedPatient = database.prepare('SELECT * FROM patients WHERE id = ?')
      .get(req.params.patientId);

    res.json({ patient: updatedPatient, message: 'Patient updated' });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Get patient's daily logs
router.get('/:patientId/daily-logs', authMiddleware, requirePatientAccess, (req, res) => {
  try {
    const database = db.getDB();
    const logs = database.prepare(`
      SELECT * FROM daily_logs 
      WHERE patient_id = ?
      ORDER BY timestamp DESC
      LIMIT 30
    `).all(req.params.patientId);

    res.json({ logs });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Add daily log
router.post('/:patientId/daily-logs', authMiddleware, requirePatientAccess, (req, res) => {
  try {
    const database = db.getDB();
    const { mood_score, sleep_hours, anxiety_level, wellbeing_score, notes, date } = req.body;

    const logId = uuidv4();
    const stmt = database.prepare(`
      INSERT INTO daily_logs 
      (id, patient_id, mood_score, sleep_hours, anxiety_level, wellbeing_score, energy_level, self_report_score, notes, date)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `);

    stmt.run(
      logId,
      req.params.patientId,
      mood_score,
      sleep_hours,
      anxiety_level,
      wellbeing_score,
      wellbeing_score / 10,
      wellbeing_score,
      notes,
      date || new Date().toISOString().split('T')[0]
    );

    res.status(201).json({ id: logId, message: 'Daily log added' });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Get patient's crisis alerts
router.get('/:patientId/alerts', authMiddleware, requirePatientAccess, (req, res) => {
  try {
    const database = db.getDB();
    const alerts = database.prepare(`
      SELECT * FROM crisis_alerts 
      WHERE patient_id = ?
      ORDER BY timestamp DESC
      LIMIT 20
    `).all(req.params.patientId);

    res.json({ alerts });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Add crisis alert
router.post('/:patientId/alerts', authMiddleware, requirePatientAccess, (req, res) => {
  try {
    const database = db.getDB();
    const { alert_type, severity, description } = req.body;

    const alertId = uuidv4();
    const stmt = database.prepare(`
      INSERT INTO crisis_alerts 
      (id, patient_id, alert_type, severity, description)
      VALUES (?, ?, ?, ?, ?)
    `);

    stmt.run(alertId, req.params.patientId, alert_type, severity, description);

    res.status(201).json({ id: alertId, message: 'Alert created' });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
