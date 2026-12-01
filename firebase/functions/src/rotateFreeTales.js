const { db } = require("./admin");

const FREE_TALES = 5;

/**
 * Monday (YYYY-MM-DD) of the week `date` falls in, using Madrid time.
 * @param {Date} date
 * @returns {string}
 */
function mondayInMadrid(date) {
  const today = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Europe/Madrid", year: "numeric", month: "2-digit", day: "2-digit",
  }).format(date);
  const d = new Date(`${today}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() - ((d.getUTCDay() + 6) % 7));
  return d.toISOString().slice(0, 10);
}

/**
 * Chooses which tale stops being free and which one becomes free.
 * Throws, so that nothing is changed, if the catalog is not as expected.
 * @param {Array<{ref: object, data: () => object}>} docs every `tales` document (one per language)
 * @param {Date} now
 * @returns {null | {out: object, in: object}} null if it already rotated this week
 */
function pickRotation(docs, now) {
  const byId = new Map();
  for (const doc of docs) {
    const d = doc.data(), free = !d.is_premium_tale;
    let t = byId.get(d.tale_id);
    if (!t) {
      // Last change between free and premium; if there was none, publication.
      t = { id: d.tale_id, free, since: (d.free_changed_at ?? d.created_at).toMillis(), langs: new Set(), docs: [] };
      byId.set(t.id, t);
    }
    if (t.free !== free) throw new Error(`Tale ${t.id} is free in one language and premium in another.`);
    t.langs.add(d.lang);
    t.docs.push(doc);
  }

  const week = mondayInMadrid(now);
  if (docs.some((doc) => {
    const changed = doc.data().free_changed_at;
    return changed && mondayInMadrid(new Date(changed.toMillis())) >= week;
  })) return null;

  const tales = [...byId.values()].sort((a, b) => a.since - b.since || a.id - b.id);
  const free = tales.filter((t) => t.free);
  if (free.length !== FREE_TALES) throw new Error(`Expected ${FREE_TALES} free tales, found ${free.length}.`);

  const out = free[0];
  const next = tales.find((t) => !t.free && [...out.langs].every((lang) => t.langs.has(lang)));
  if (!next) throw new Error(`No premium tale is available in every language of tale ${out.id}.`);
  return { out, in: next };
}

/**
 * Weekly swap of one free tale. One transaction: every language changes or none does.
 * @param {import("firebase-functions/v2/scheduler").ScheduledEvent} event
 */
async function rotateFreeTalesHandler(event) {
  const now = new Date();
  const swap = await db.runTransaction(async (tx) => {
    const { docs } = await tx.get(db.collection("tales"));
    const picked = pickRotation(docs, now);
    if (!picked) return null;
    for (const doc of picked.out.docs) tx.update(doc.ref, { is_premium_tale: true, free_changed_at: now });
    for (const doc of picked.in.docs) tx.update(doc.ref, { is_premium_tale: false, free_changed_at: now });
    return picked;
  });
  console.log(swap
    ? `Free tales rotated: ${swap.out.id} is premium again, ${swap.in.id} is now free.`
    : "Free tales already rotated this week.");
}

module.exports = { mondayInMadrid, pickRotation, rotateFreeTalesHandler };
