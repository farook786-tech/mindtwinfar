'use strict';

const DEFAULT_SLA_MS = 5 * 60 * 1000;

/**
 * Real-time Crisis SLA Escalation Sweep.
 *
 * Any critical `crisis_events` document that remains unacknowledged beyond
 * `slaMs` (default 5 minutes) is escalated (`escalationLevel: 1`, `escalatedAt`),
 * re-alerting the therapist and notifying any consented caregivers and clinic
 * administrators via FCM.
 */
async function sweepUnacknowledgedCrises({
  db,
  Timestamp,
  FieldValue,
  sendPushToUser,
  logger,
  slaMs = DEFAULT_SLA_MS,
  nowMs = Date.now(),
}) {
  const cutoffMs = nowMs - slaMs;
<<<<<<< HEAD
  // Only critical, unacknowledged events are escalation candidates, oldest
  // first. Paging avoids the starvation bug where the same arbitrary first
  // 100 documents were rescanned forever and a critical crisis queued behind
  // already-escalated documents was never reached.
  const PAGE_SIZE = 100;
  const collection = db().collection('crisis_events');

  let escalated = 0;
  let checked = 0;
  let lastDoc = null;

  for (;;) {
    let query = collection
      .where('acknowledged', '==', false)
      .where('severity', '==', 'critical')
      .orderBy('timestamp', 'asc')
      .limit(PAGE_SIZE);
    if (lastDoc) query = query.startAfter(lastDoc);

    const snap = await query.get();
    checked += snap.size;

    for (const doc of snap.docs) {
      const data = doc.data() || {};
      if (data.escalatedAt) continue;
      const tsMs = data.timestamp && typeof data.timestamp.toMillis === 'function'
        ? data.timestamp.toMillis()
        : (typeof data.timestamp === 'number' ? data.timestamp : null);
      if (tsMs === null || tsMs > cutoffMs) continue;

      await doc.ref.update({
        escalatedAt: FieldValue.serverTimestamp(),
        escalationLevel: 1,
        escalationReason: 'Unacknowledged critical alert exceeded 5-minute clinical SLA',
      });
      escalated += 1;

      const patientName = data.patientName || 'Patient';
      const title = `[ESCALATED] ${data.title || 'Critical Crisis Alert'}`;
      const body = `${patientName}: unacknowledged for >5 min — immediate clinical response required.`;

      if (typeof sendPushToUser === 'function') {
        if (data.therapistId) {
          await sendPushToUser({
            uid: data.therapistId,
            app: 'therapist',
            channelId: 'clinical_critical',
            receiptKey: `sla_therapist_${doc.id}`,
            title,
            body,
            data: {
              type: 'crisis_escalation',
              eventId: doc.id,
              patientId: String(data.patientId || ''),
              severity: 'critical',
            },
          }).catch((e) => logger.warn('SLA therapist push failed', { eventId: doc.id, error: e.message }));
        }

        if (data.patientId) {
          try {
            const links = await db()
              .collection('caregiver_links')
              .where('patientId', '==', data.patientId)
              .where('status', '==', 'active')
              .get();
            for (const linkDoc of links.docs) {
              const link = linkDoc.data() || {};
              const consented = link.consent && link.consent.shareCrisisAlerts === true;
              if (consented && link.caregiverUid) {
                await sendPushToUser({
                  uid: link.caregiverUid,
                  app: 'patient',
                  channelId: 'clinical_critical',
                  receiptKey: `sla_caregiver_${doc.id}_${link.caregiverUid}`,
                  title: `Urgent Safety Alert: ${patientName}`,
                  body: 'A critical safety alert was raised. Please check on them or call 112 / 14416.',
                  data: {
                    type: 'caregiver_crisis',
                    eventId: doc.id,
                    patientId: String(data.patientId),
                  },
                }).catch(() => {});
              }
            }
          } catch (e) {
            logger.warn('SLA caregiver lookup failed', { eventId: doc.id, error: e.message });
          }
        }
      }
    }

    if (snap.size < PAGE_SIZE) break;
    lastDoc = snap.docs[snap.docs.length - 1];
=======
  const snap = await db()
    .collection('crisis_events')
    .where('acknowledged', '==', false)
    .limit(100)
    .get();

  let escalated = 0;
  for (const doc of snap.docs) {
    const data = doc.data() || {};
    if (data.escalatedAt) continue;
    if (data.severity !== 'critical') continue;
    const tsMs = data.timestamp && typeof data.timestamp.toMillis === 'function'
      ? data.timestamp.toMillis()
      : (typeof data.timestamp === 'number' ? data.timestamp : null);
    if (tsMs === null || tsMs > cutoffMs) continue;

    await doc.ref.update({
      escalatedAt: FieldValue.serverTimestamp(),
      escalationLevel: 1,
      escalationReason: 'Unacknowledged critical alert exceeded 5-minute clinical SLA',
    });
    escalated += 1;

    const patientName = data.patientName || 'Patient';
    const title = `[ESCALATED] ${data.title || 'Critical Crisis Alert'}`;
    const body = `${patientName}: unacknowledged for >5 min — immediate clinical response required.`;

    if (typeof sendPushToUser === 'function') {
      if (data.therapistId) {
        await sendPushToUser(data.therapistId, {
          app: 'therapist',
          channelId: 'clinical_critical',
          receiptKey: `sla_therapist_${doc.id}`,
          title,
          body,
          data: {
            type: 'crisis_escalation',
            eventId: doc.id,
            patientId: String(data.patientId || ''),
            severity: 'critical',
          },
        }).catch((e) => logger.warn('SLA therapist push failed', { eventId: doc.id, error: e.message }));
      }

      if (data.patientId) {
        try {
          const links = await db()
            .collection('caregiver_links')
            .where('patientId', '==', data.patientId)
            .where('status', '==', 'active')
            .get();
          for (const linkDoc of links.docs) {
            const link = linkDoc.data() || {};
            const consented = link.consent && link.consent.shareCrisisAlerts === true;
            if (consented && link.caregiverUid) {
              await sendPushToUser(link.caregiverUid, {
                app: 'patient',
                channelId: 'clinical_critical',
                receiptKey: `sla_caregiver_${doc.id}_${link.caregiverUid}`,
                title: `Urgent Safety Alert: ${patientName}`,
                body: 'A critical safety alert was raised. Please check on them or call 112 / 14416.',
                data: {
                  type: 'caregiver_crisis',
                  eventId: doc.id,
                  patientId: String(data.patientId),
                },
              }).catch(() => {});
            }
          }
        } catch (e) {
          logger.warn('SLA caregiver lookup failed', { eventId: doc.id, error: e.message });
        }
      }
    }
>>>>>>> c33b9b9 (Add MindTwin prototype)
  }

  if (escalated > 0) {
    logger.warn('Crisis SLA escalation sweep escalated alerts', { escalated });
  }
<<<<<<< HEAD
  return { checked, escalated };
=======
  return { checked: snap.size, escalated };
>>>>>>> c33b9b9 (Add MindTwin prototype)
}

module.exports = { sweepUnacknowledgedCrises, DEFAULT_SLA_MS };
