const express = require('express');
const router = express.Router();
const LLMService = require('../services/LLMService');
<<<<<<< HEAD
=======
const DatabaseService = require('../database/Database');
>>>>>>> c33b9b9 (Add MindTwin prototype)
const { authMiddleware, canAccessPatient } = require('../middleware/auth');

const llm = new LLMService();

<<<<<<< HEAD
=======
// True when the conversation contains at least one message owned by userId.
// LLM chat conversations are stored per calling user in chat_messages, so this
// is the ownership check for reads/posts on a conversationId.
function conversationOwnedBy(conversationId, userId) {
  try {
    const row = DatabaseService.getInstance().getDB().prepare(
      'SELECT 1 AS ok FROM chat_messages WHERE conversation_id = ? AND user_id = ? LIMIT 1',
    ).get(conversationId, userId);
    return Boolean(row);
  } catch (_) {
    return false;
  }
}

const CHAT_ROLES = new Set(['patient', 'therapist', 'admin']);

>>>>>>> c33b9b9 (Add MindTwin prototype)
/**
 * POST /api/chat/message
 * Send a message and get AI response
 */
router.post('/message', authMiddleware, async (req, res) => {
  try {
<<<<<<< HEAD
    const { userId, userRole, message, conversationId, context } = req.body;

    if (!userId || !userRole || !message) {
      return res.status(400).json({
        success: false,
        error: 'Missing required fields: userId, userRole, message'
      });
    }

    // Never trust the body for identity or role: a caller may only chat as
    // themselves, and the token role wins over a supplied userRole.
    if (req.userRole !== 'admin' && userId !== req.userId) {
      return res.status(403).json({ success: false, error: 'Access denied' });
    }
    const effectiveRole = req.userRole === 'admin' ? userRole : (req.userRole || userRole);

    const result = await llm.sendChatMessage(userId, effectiveRole, message, conversationId, context || {});
=======
    const { userId: bodyUserId, message, conversationId, context } = req.body;

    if (!message) {
      return res.status(400).json({
        success: false,
        error: 'Missing required field: message'
      });
    }

    // SECURITY: identity and role come from the verified token, never the body.
    // A caller may only chat on their own behalf.
    const userRole = req.userRole;
    if (!CHAT_ROLES.has(userRole)) {
      return res.status(403).json({ success: false, error: 'Account role is not provisioned' });
    }
    if (bodyUserId && bodyUserId !== req.userId && userRole !== 'admin') {
      return res.status(403).json({ success: false, error: 'Access denied' });
    }
    const userId = req.userId;

    // A provided conversation must belong to the caller.
    if (conversationId && userRole !== 'admin' && !conversationOwnedBy(conversationId, userId)) {
      return res.status(403).json({ success: false, error: 'Access denied to this conversation' });
    }

    // Therapist context may reference a patient only if they are assigned to them.
    const targetPatientId = context && typeof context === 'object' ? context.targetPatientId : null;
    if (targetPatientId && !canAccessPatient(req, targetPatientId)) {
      return res.status(403).json({ success: false, error: 'Access denied to this patient' });
    }

    const result = await llm.sendChatMessage(userId, userRole, message, conversationId, context || {});
>>>>>>> c33b9b9 (Add MindTwin prototype)

    if (!result.success) {
      return res.status(429).json(result); // 429 Too Many Requests
    }

    res.json(result);
  } catch (error) {
    console.error('Chat message error:', error);
    res.status(500).json({
      success: false,
      error: 'Failed to process chat message'
    });
  }
});

/**
 * GET /api/chat/conversation/:conversationId
 * Retrieve chat conversation history
 */
router.get('/conversation/:conversationId', authMiddleware, (req, res) => {
  try {
    const { conversationId } = req.params;
<<<<<<< HEAD
    const ownerId = llm.getConversationOwner(conversationId);

    if (!ownerId) {
      return res.status(404).json({ success: false, error: 'Conversation not found' });
    }
    // Owner, or the owner's assigned therapist, or an admin.
    const allowed = req.userRole === 'admin'
      || ownerId === req.userId
      || (req.userRole === 'therapist' && canAccessPatient(req, ownerId));
    if (!allowed) {
      return res.status(403).json({ success: false, error: 'Access denied' });
=======

    // Only the participant who owns this conversation may read it.
    if (req.userRole !== 'admin' && !conversationOwnedBy(conversationId, req.userId)) {
      return res.status(403).json({ success: false, error: 'Access denied to this conversation' });
>>>>>>> c33b9b9 (Add MindTwin prototype)
    }

    const messages = llm.getConversation(conversationId);

    res.json({
      success: true,
      conversationId,
      messages
    });
  } catch (error) {
    console.error('Get conversation error:', error);
    res.status(500).json({
      success: false,
      error: 'Failed to retrieve conversation'
    });
  }
});

/**
 * GET /api/chat/conversations/:userId
 * Get all conversations for a user
 */
router.get('/conversations/:userId', authMiddleware, (req, res) => {
  try {
    const { userId } = req.params;

<<<<<<< HEAD
    // You may list your own conversations; a therapist may list those of an
    // assigned patient; an admin may list any.
    const allowed = req.userRole === 'admin'
      || userId === req.userId
      || (req.userRole === 'therapist' && canAccessPatient(req, userId));
    if (!allowed) {
=======
    // Every caller may only list their own conversations (admins excepted).
    if (req.userRole !== 'admin' && userId !== req.userId) {
>>>>>>> c33b9b9 (Add MindTwin prototype)
      return res.status(403).json({ success: false, error: 'Access denied' });
    }

    const conversations = llm.getUserConversations(userId);

    res.json({
      success: true,
      userId,
      conversations: conversations || []
    });
  } catch (error) {
    console.error('Get conversations error:', error);
    res.status(500).json({
      success: false,
      error: 'Failed to retrieve conversations'
    });
  }
});

/**
 * GET /api/chat/tokens/status
 * Get current token usage status
 */
router.get('/tokens/status', authMiddleware, (req, res) => {
  try {
    const status = llm.getTokenStatus();
    res.json({
      success: true,
      tokenStatus: status
    });
  } catch (error) {
    console.error('Token status error:', error);
    res.status(500).json({
      success: false,
      error: 'Failed to get token status'
    });
  }
});

/**
 * POST /api/chat/crisis-response
 * Generate crisis intervention message (minimal token use)
 */
router.post('/crisis-response', authMiddleware, async (req, res) => {
  try {
    const { patientId, riskLevel } = req.body;

    if (!patientId || !riskLevel) {
      return res.status(400).json({
        success: false,
        error: 'Missing patientId or riskLevel'
      });
    }

    if (!canAccessPatient(req, patientId)) {
      return res.status(403).json({ success: false, error: 'Access denied' });
    }

    const result = await llm.generateCrisisResponse(patientId, riskLevel);

    if (result.error) {
      return res.status(429).json(result);
    }

    res.json(result);
  } catch (error) {
    console.error('Crisis response error:', error);
    res.status(500).json({
      success: false,
      error: 'Failed to generate crisis response'
    });
  }
});

/**
 * POST /api/chat/analyze-assessment
 * Analyze patient assessment with AI
 */
router.post('/analyze-assessment', authMiddleware, async (req, res) => {
  try {
    const { assessmentData } = req.body;

    if (!assessmentData) {
      return res.status(400).json({
        success: false,
        error: 'Missing assessment data'
      });
    }

    const result = await llm.analyzeAssessment(assessmentData);

    if (result.error) {
      return res.status(429).json(result);
    }

    res.json(result);
  } catch (error) {
    console.error('Assessment analysis error:', error);
    res.status(500).json({
      success: false,
      error: 'Failed to analyze assessment'
    });
  }
});

module.exports = router;
