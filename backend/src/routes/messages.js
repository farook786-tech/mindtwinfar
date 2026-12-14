const express = require('express');
const { v4: uuidv4 } = require('uuid');
const DatabaseService = require('../database/Database');
<<<<<<< HEAD
const { authMiddleware, findPatientRow } = require('../middleware/auth');
=======
const { authMiddleware } = require('../middleware/auth');
>>>>>>> c33b9b9 (Add MindTwin prototype)

const router = express.Router();
const db = DatabaseService.getInstance();

<<<<<<< HEAD
// Load a conversation with the owning patient's identities so every read and
// write can be authorised (the conversation row only stores internal ids).
const loadConversation = (conversationId) => {
  try {
    return db.getDB().prepare(`
      SELECT c.*, p.user_id AS patient_user_id, p.therapist_id AS patient_therapist_id
      FROM conversations c
      LEFT JOIN patients p ON c.patient_id = p.id
      WHERE c.id = ?
    `).get(conversationId) || null;
  } catch (_) {
    return null;
  }
};

// Only the patient, their assigned therapist, or an admin may touch a thread.
const canAccessConversation = (req, conversation) => {
  if (!conversation) return false;
  if (req.userRole === 'admin') return true;
  if (conversation.therapist_id === req.userId) return true;
  return conversation.patient_user_id === req.userId;
};
=======
// Resolve a conversation and whether the authenticated caller is one of its two
// parties (the patient owner or the assigned therapist). conversations.patient_id
// references patients.id, but older rows may store the patient's user id, so
// both are accepted.
function loadConversationForCaller(database, conversationId, req) {
  const conversation = database.prepare(`
    SELECT c.*, p.user_id AS patient_user_id
    FROM conversations c
    LEFT JOIN patients p ON c.patient_id = p.id
    WHERE c.id = ?
  `).get(conversationId);

  if (!conversation) return { conversation: null, allowed: false };

  const allowed =
    req.userRole === 'admin' ||
    conversation.therapist_id === req.userId ||
    conversation.patient_user_id === req.userId ||
    conversation.patient_id === req.userId;

  return { conversation, allowed };
}
>>>>>>> c33b9b9 (Add MindTwin prototype)

// Get conversations for current user
router.get('/conversations', authMiddleware, (req, res) => {
  try {
    const database = db.getDB();
    const conversations = database.prepare(`
      SELECT c.*, p.user_id as patient_user_id, u.name as other_user_name
      FROM conversations c
      LEFT JOIN patients p ON c.patient_id = p.id
      LEFT JOIN users u ON CASE 
        WHEN c.therapist_id = ? THEN p.user_id = u.id
        ELSE c.therapist_id = u.id
      END
      WHERE c.patient_id IN (
        SELECT id FROM patients WHERE user_id = ?
      ) OR c.therapist_id = ?
      ORDER BY c.last_message_at DESC
    `).all(req.userId, req.userId, req.userId);

    res.json({ conversations });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Get messages for a conversation
router.get('/conversations/:conversationId', authMiddleware, (req, res) => {
  try {
    const database = db.getDB();
<<<<<<< HEAD
    const conversation = loadConversation(req.params.conversationId);

    if (!conversation) {
      return res.status(404).json({ error: 'Conversation not found' });
    }
    if (!canAccessConversation(req, conversation)) {
=======
    const { conversation, allowed } = loadConversationForCaller(
      database, req.params.conversationId, req,
    );
    if (!conversation) {
      return res.status(404).json({ error: 'Conversation not found' });
    }
    if (!allowed) {
>>>>>>> c33b9b9 (Add MindTwin prototype)
      return res.status(403).json({ error: 'Access denied to this conversation' });
    }

    const messages = database.prepare(`
      SELECT m.*, u.name as sender_name
      FROM messages m
      LEFT JOIN users u ON m.sender_id = u.id
      WHERE m.conversation_id = ?
      ORDER BY m.timestamp ASC
      LIMIT 100
    `).all(req.params.conversationId);

    res.json({ messages });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Send message
router.post('/conversations/:conversationId/messages', authMiddleware, (req, res) => {
  try {
    const database = db.getDB();
    const { content, message_type = 'text' } = req.body;

<<<<<<< HEAD
    const conversation = loadConversation(req.params.conversationId);
    if (!conversation) {
      return res.status(404).json({ error: 'Conversation not found' });
    }
    if (!canAccessConversation(req, conversation)) {
      return res.status(403).json({ error: 'Access denied to this conversation' });
    }

    if (!content) {
      return res.status(400).json({ error: 'Content required' });
    }

=======
    if (!content) {
      return res.status(400).json({ error: 'Content required' });
    }

    const { conversation, allowed } = loadConversationForCaller(
      database, req.params.conversationId, req,
    );
    if (!conversation) {
      return res.status(404).json({ error: 'Conversation not found' });
    }
    if (!allowed) {
      return res.status(403).json({ error: 'Access denied to this conversation' });
    }

>>>>>>> c33b9b9 (Add MindTwin prototype)
    const messageId = uuidv4();
    const stmt = database.prepare(`
      INSERT INTO messages 
      (id, conversation_id, sender_id, content, message_type)
      VALUES (?, ?, ?, ?, ?)
    `);

    stmt.run(messageId, req.params.conversationId, req.userId, content, message_type);

    // Update last_message_at
    const updateStmt = database.prepare(`
      UPDATE conversations
      SET last_message_at = CURRENT_TIMESTAMP
      WHERE id = ?
    `);
    updateStmt.run(req.params.conversationId);

    res.status(201).json({ 
      id: messageId, 
      message: 'Message sent',
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// Create or get conversation
router.post('/conversations', authMiddleware, (req, res) => {
  try {
    const database = db.getDB();
    const { patient_id, therapist_id, title } = req.body;

<<<<<<< HEAD
    if (!patient_id || !therapist_id) {
      return res.status(400).json({ error: 'patient_id and therapist_id are required' });
    }

    const patient = findPatientRow(patient_id);
=======
    if (!patient_id) {
      return res.status(400).json({ error: 'patient_id required' });
    }

    const patient = database.prepare(
      'SELECT id, user_id, therapist_id FROM patients WHERE id = ? OR user_id = ?',
    ).get(patient_id, patient_id);

>>>>>>> c33b9b9 (Add MindTwin prototype)
    if (!patient) {
      return res.status(404).json({ error: 'Patient not found' });
    }

<<<<<<< HEAD
    // A conversation may only be created by one of its two participants:
    //   * the patient for their own record and their assigned therapist,
    //   * the assigned therapist for their own patient,
    //   * an admin for any pairing.
    const isAdmin = req.userRole === 'admin';
    const isOwnPatient = patient.user_id === req.userId;
    const isAssignedTherapist = req.userRole === 'therapist'
      && patient.therapist_id === req.userId
      && therapist_id === req.userId;

    if (!isAdmin && !isAssignedTherapist
        && !(isOwnPatient && patient.therapist_id && patient.therapist_id === therapist_id)) {
      return res.status(403).json({ error: 'Access denied to this patient conversation' });
=======
    // Caller must be the patient, their assigned therapist, or an admin.
    const isAdmin = req.userRole === 'admin';
    const isPatientOwner = patient.user_id === req.userId || patient.id === req.userId;
    const isAssignedTherapist = patient.therapist_id && patient.therapist_id === req.userId;
    if (!isAdmin && !isPatientOwner && !isAssignedTherapist) {
      return res.status(403).json({ error: 'Access denied to this patient' });
    }

    // A non-admin may only open a conversation with the patient's actual
    // therapist (or themselves, when they are that therapist).
    if (!isAdmin && therapist_id && therapist_id !== req.userId && therapist_id !== patient.therapist_id) {
      return res.status(403).json({ error: 'Therapist is not assigned to this patient' });
>>>>>>> c33b9b9 (Add MindTwin prototype)
    }

    // Check if conversation already exists
    const existing = database.prepare(`
      SELECT * FROM conversations
      WHERE patient_id = ? AND therapist_id = ?
<<<<<<< HEAD
    `).get(patient.id, therapist_id);
=======
    `).get(patient_id, therapist_id);
>>>>>>> c33b9b9 (Add MindTwin prototype)

    if (existing) {
      return res.json({ conversation: existing });
    }

    // Create new conversation
    const conversationId = uuidv4();
    const stmt = database.prepare(`
      INSERT INTO conversations 
      (id, patient_id, therapist_id, title)
      VALUES (?, ?, ?, ?)
    `);

<<<<<<< HEAD
    stmt.run(conversationId, patient.id, therapist_id, title || 'New Conversation');
=======
    stmt.run(conversationId, patient_id, therapist_id, title || 'New Conversation');
>>>>>>> c33b9b9 (Add MindTwin prototype)

    const conversation = database.prepare('SELECT * FROM conversations WHERE id = ?')
      .get(conversationId);

    res.status(201).json({ conversation, message: 'Conversation created' });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
