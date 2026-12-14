/**
 * Read-only inventory of Auth users + users/{uid} docs, using a Firebase service
 * account key. Never commit the key. Usage:
 *
 *   node functions/tools/admin_inspect.js "C:\path\to\service-account.json"
 *
 * Prints one line per Auth user:
 *   uid | email | users.role | users.therapistId | users.name | customClaims
 */
'use strict';

const path = require('path');
const admin = require('firebase-admin');

const keyPath = process.argv[2];
if (!keyPath) {
  console.error('Usage: node admin_inspect.js <service-account.json>');
  process.exit(1);
}

const serviceAccount = require(path.resolve(keyPath));
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });

(async () => {
  const db = admin.firestore();
  const auth = admin.auth();

  console.log('project:', serviceAccount.project_id);
  console.log('');

  // --- Auth users joined with their users/{uid} doc ---
  let pageToken;
  let total = 0;
  console.log('UID | EMAIL | role(doc) | therapistId | name | claims');
  console.log('---');
  do {
    const page = await auth.listUsers(1000, pageToken);
    for (const u of page.users) {
      total += 1;
      let doc = {};
      try {
        const snap = await db.collection('users').doc(u.uid).get();
        doc = snap.exists ? snap.data() : {};
      } catch (e) {
        doc = { error: String(e.message || e) };
      }
      console.log(
        [
          u.uid,
          u.email || '(no email)',
          doc.role || '-',
          doc.therapistId || '-',
          doc.name || '-',
          JSON.stringify(u.customClaims || {}),
        ].join(' | ')
      );
    }
    pageToken = page.pageToken;
  } while (pageToken);
  console.log('---');
  console.log('total auth users:', total);
  console.log('');

  // --- users docs that have no matching Auth user (orphans) ---
  const snap = await db.collection('users').get();
  console.log('users collection docs:', snap.size);
  snap.forEach((d) => {
    const x = d.data() || {};
    console.log(
      ['DOC', d.id, x.email || '-', x.role || '-', x.therapistId || '-', x.name || '-'].join(' | ')
    );
  });

  process.exit(0);
})().catch((e) => {
  console.error('FAILED:', e);
  process.exit(1);
});
