const FORMER = 'A former caregiver';

/**
 * Removes everything stored about one person, on both sides of every link,
 * and then the account itself. Safe to run again if it stops halfway.
 */
export async function deleteAccount({ auth, db, uid }) {
  const me = db.collection('users').doc(uid);
  const myWearer = db.collection('wearers').doc(uid);
  const writer = db.bulkWriter();

  // As a wearer: the people who were linked to me.
  for (const c of (await myWearer.collection('caregivers').get()).docs) {
    writer.delete(db.collection('users').doc(c.id).collection('watching').doc(uid));
  }
  // As a caregiver: my entry with every wearer, and my name on their alerts.
  for (const w of (await me.collection('watching').get()).docs) {
    const wearer = db.collection('wearers').doc(w.id);
    const mine = await wearer.collection('alerts').where('acknowledgedBy', '==', uid).get();
    for (const a of mine.docs) {
      writer.update(a.ref, { acknowledgedBy: 'deleted', acknowledgedByName: FORMER });
    }
    writer.delete(wearer.collection('caregivers').doc(uid));
  }
  for (const i of (await db.collection('invites').where('wearerId', '==', uid).get()).docs) {
    writer.delete(i.ref);
  }
  await writer.close();

  await db.recursiveDelete(myWearer);
  await db.recursiveDelete(me);
  // Last, so that a failure above can be retried by the same person.
  await auth.deleteUser(uid);
  return { deleted: true };
}
