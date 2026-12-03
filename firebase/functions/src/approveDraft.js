const { db, bucket, requireAuth } = require("./admin");
const { moveFile, downloadFile, makeCover, uploadBuffer } = require("./storage");
const { computeStep } = require("./draftStep");
const { getMessaging } = require("firebase-admin/messaging");

/**
 * Core logic to publish a draft. Can be called by HTTP handler or Cron Job.
 */
async function publishDraft(draftId, decidedByUid) {
  const draftRef = db.collection("tale_drafts").doc(draftId);
  const draftSnap = await draftRef.get();
  if (!draftSnap.exists) {
    throw new Error("Draft not found");
  }
  const d = draftSnap.data();
  if (d.status !== "pending" && d.status !== "scheduled") {
    throw new Error(`Draft is already ${d.status}`);
  }
  if (computeStep(d) !== "audio") {
    throw new Error("Draft is missing image/audio assets and cannot be published yet");
  }

  // Assign next tale_id in a transaction
  const taleId = await db.runTransaction(async (tx) => {
    const q = await tx.get(db.collection("tales").orderBy("tale_id", "desc").limit(1));
    const maxId = q.empty ? 0 : q.docs[0].data().tale_id || 0;
    return maxId + 1;
  });

  // Move storage files drafts/{draftId}/ -> tales/{taleId}/. If there's nothing
  // to move (e.g. a re-published legacy tale whose asset was never placed at
  // drafts/{draftId}/... in the first place), keep the draft's existing URL —
  // same tolerance retractTale.js already applies on the way out.
  const fromPrefix = `drafts/${draftId}`;
  const toPrefix = `tales/${taleId}`;
  const moveOrKeep = async (filename, fallback) => {
    try {
      return await moveFile({ bucket, fromPath: `${fromPrefix}/${filename}`, toPath: `${toPrefix}/${filename}` });
    } catch (_) {
      return fallback;
    }
  };
  const imageUrl = await moveOrKeep("image_1024.png", d.image_url);
  let imageUrl640 = await moveOrKeep("image_640.png", d.image_url_640px);
  const audioUrlEs = await moveOrKeep("audio_es.mp3", d.audio_url_es);
  const audioUrlEn = await moveOrKeep("audio_en.mp3", d.audio_url_en);

  // Light WebP cover; the PNGs stay (retracting a tale depends on them).
  // Never fail the publication because of it: fall back to the PNG URL.
  // Only when the 1024 PNG really lives in this tale's folder now.
  if (imageUrl.endsWith(`${toPrefix}/image_1024.png`)) try {
    const png = await downloadFile({ bucket, path: `${toPrefix}/image_1024.png` });
    const cover = await makeCover({ buffer: png });
    imageUrl640 = await uploadBuffer({
      bucket,
      path: `${toPrefix}/${cover.name}`,
      buffer: cover.buffer,
      contentType: "image/webp",
      cacheControl: "public, max-age=31536000, immutable",
    });
  } catch (e) {
    console.warn(`Light cover failed for tale ${taleId}, keeping the PNG:`, e);
  }

  const now = new Date();
  const commonRef = db.collection("tales_common_data").doc();

  // Write common_data
  await commonRef.set({
    tale_id: taleId,
    image_url_1024px: imageUrl,
    image_url_640px: imageUrl640,
  });

  // Write ES tale
  await db.collection("tales").doc().set({
    name: d.name_es,
    description: d.description_es,
    specifications: d.specifications_es,
    price: 0,
    created_at: now,
    modified_at: now,
    on_sale: false,
    sale_price: 0,
    quantity: 0,
    image_url: imageUrl,
    image_url_640px: imageUrl640,
    lang: "es",
    tale_id: taleId,
    tale_common_data_ref: commonRef,
    audio_url: audioUrlEs,
    // El vídeo ya está subido; el borrador solo guarda su enlace (opcional).
    ...(d.video_url_es && { video_url: d.video_url_es }),
    is_premium_tale: d.is_premium_tale ?? false,
    category_id: d.category_id ?? null,
  });

  // Write EN tale
  await db.collection("tales").doc().set({
    name: d.name_en,
    description: d.description_en,
    specifications: d.specifications_en,
    price: 0,
    created_at: now,
    modified_at: now,
    on_sale: false,
    sale_price: 0,
    quantity: 0,
    image_url: imageUrl,
    image_url_640px: imageUrl640,
    lang: "en",
    tale_id: taleId,
    tale_common_data_ref: commonRef,
    audio_url: audioUrlEn,
    // El vídeo ya está subido; el borrador solo guarda su enlace (opcional).
    ...(d.video_url_en && { video_url: d.video_url_en }),
    is_premium_tale: d.is_premium_tale ?? false,
    category_id: d.category_id ?? null,
  });

  // Mark draft approved
  await draftRef.update({
    status: "approved",
    decided_at: now,
    decided_by: decidedByUid,
    assigned_tale_id: taleId,
  });

  // ---------------------------------------------------------
  // Send Push Notifications
  // ---------------------------------------------------------
  try {
    const messaging = getMessaging();
    
    // Notification payload for Spanish users
    const messageEs = {
      notification: {
        title: "¡Nuevo cuento disponible!",
        body: d.name_es,
      },
      topic: "new_tales_es",
      data: {
        taleId: taleId.toString(),
      }
    };

    // Notification payload for English users
    const messageEn = {
      notification: {
        title: "New tale available!",
        body: d.name_en,
      },
      topic: "new_tales_en",
      data: {
        taleId: taleId.toString(),
      }
    };

    const results = await Promise.allSettled([
      messaging.send(messageEs),
      messaging.send(messageEn)
    ]);
    
    results.forEach((result, index) => {
      if (result.status === "rejected") {
        const lang = index === 0 ? "es" : "en";
        console.error(`Error sending ${lang} push notification for tale ${taleId}:`, result.reason);
      }
    });
    console.log(`Push notifications dispatch completed for tale ${taleId}`);
  } catch (error) {
    console.error("Error sending push notifications:", error);
    // We don't throw here to avoid failing the draft publication if notifications fail
  }

  return taleId;
}

/**
 * @param {import("firebase-functions/v2/https").CallableRequest} req
 * @returns {Promise<{ taleId: number }>}
 */
async function approveDraftHandler(req) {
  requireAuth(req);
  const { draftId } = req.data;
  if (!draftId) {
    const { HttpsError } = require("firebase-functions/v2/https");
    throw new HttpsError("invalid-argument", "draftId required");
  }

  try {
    const taleId = await publishDraft(draftId, req.auth.uid);
    return { taleId };
  } catch (e) {
    const { HttpsError } = require("firebase-functions/v2/https");
    throw new HttpsError("failed-precondition", e.message);
  }
}

module.exports = { approveDraftHandler, publishDraft };
