// Corrected test for approveDraft.
// The brief's original test had three defects:
//  1. draftDoc lacked `status: "pending"`, so the handler threw failed-precondition.
//  2. db.collection(name) returned a NEW object on every call, so the
//     toHaveBeenCalledTimes assertions inspected fresh doc mocks (always 0 calls).
//  3. The runTransaction mock returned no `empty` field.
// This corrected mock memoizes per-collection objects (stable doc jest.fn),
// injects status, and adds edge-case + requireAuth tests.
const { approveDraftHandler } = require("../src/approveDraft");

const draftDoc = {
  name_es: "El Dragón", description_es: "de", specifications_es: "te_es",
  name_en: "The Dragon", description_en: "den", specifications_en: "te_en",
  audio_url_es: "https://storage.googleapis.com/b/drafts/d1/audio_es.mp3",
  audio_url_en: "https://storage.googleapis.com/b/drafts/d1/audio_en.mp3",
  image_url: "https://storage.googleapis.com/b/drafts/d1/image_1024.png",
  image_url_640px: "https://storage.googleapis.com/b/drafts/d1/image_640.png",
  image_prompt_es: "a dragon",
};

jest.mock("../src/admin", () => {
  const collections = {};
  const sets = [];
  const updates = [];
  let draftStatus = "pending";
  let draftExists = true;
  let draftOverrides = {};
  function getCollection(name) {
    if (!collections[name]) {
      collections[name] = {
        doc: jest.fn((id) => ({
          get: jest.fn(async () => ({
            exists: name === "tale_drafts" ? draftExists : true,
            id,
            data: () => (name === "tale_drafts" ? { ...draftDoc, status: draftStatus, ...draftOverrides } : {}),
          })),
          set: jest.fn(async (d) => { sets.push({ name, id, d }); }),
          update: jest.fn(async (d) => { updates.push({ name, id, d }); }),
        })),
        add: jest.fn(),
        orderBy: jest.fn(() => ({ limit: jest.fn(() => ({ get: jest.fn(async () => ({ docs: [], empty: true })) })) })),
      };
    }
    return collections[name];
  }
  return {
    db: {
      collection: jest.fn((name) => getCollection(name)),
      runTransaction: jest.fn(async (fn) =>
        fn({ get: jest.fn(async () => ({ docs: [{ data: () => ({ tale_id: 30 }) }], empty: false })) })
      ),
    },
    bucket: { name: "b" },
    requireAuth: jest.fn(),
    __sets: sets,
    __updates: updates,
    __collections: collections,
    __setDraft: (status, exists = true) => { draftStatus = status; draftExists = exists; },
    __setDraftOverrides: (overrides) => { draftOverrides = overrides; },
  };
});

jest.mock("../src/storage", () => ({
  moveFile: jest.fn(async ({ toPath }) => `https://storage.googleapis.com/b/${toPath}`),
  downloadFile: jest.fn(async () => Buffer.from("png")),
  makeCover: jest.fn(async () => ({ buffer: Buffer.from("webp"), name: "image_640_abcd1234.webp" })),
  uploadBuffer: jest.fn(async ({ path }) => `https://storage.googleapis.com/b/${path}`),
}));

describe("approveDraft", () => {
  test("writes 2 tales docs + 1 common_data, marks draft approved, moves 4 files", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("pending", true);
    const { moveFile } = require("../src/storage");
    moveFile.mockClear();

    const result = await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    expect(result.taleId).toBe(31);
    // tales collection: doc() called twice, both times with no id (Firestore auto-generates), not a guessed "31_es"/"31_en"
    expect(admin.__collections["tales"].doc).toHaveBeenCalledTimes(2);
    expect(admin.__collections["tales"].doc).toHaveBeenNthCalledWith(1);
    expect(admin.__collections["tales"].doc).toHaveBeenNthCalledWith(2);
    // tales_common_data: doc() called once, no id
    expect(admin.__collections["tales_common_data"].doc).toHaveBeenCalledTimes(1);
    expect(admin.__collections["tales_common_data"].doc).toHaveBeenCalledWith();
    // 3 sets: 1 common_data + 2 tales
    const talesSets = admin.__sets.filter((s) => s.name === "tales");
    expect(talesSets).toHaveLength(2);
    expect(talesSets[0].d.lang).toBe("es");
    expect(talesSets[1].d.lang).toBe("en");
    expect(talesSets[0].d.tale_id).toBe(31);
    expect(talesSets[0].d.tale_common_data_ref).toBeDefined();
    expect(talesSets[0].d.audio_url).toContain("tales/31/audio_es.mp3");
    expect(talesSets[1].d.audio_url).toContain("tales/31/audio_en.mp3");
    const commonSets = admin.__sets.filter((s) => s.name === "tales_common_data");
    expect(commonSets).toHaveLength(1);
    expect(commonSets[0].d.image_url_1024px).toContain("tales/31/image_1024.png");
    // draft marked approved
    const draftUpdates = admin.__updates.filter((u) => u.name === "tale_drafts");
    expect(draftUpdates).toHaveLength(1);
    expect(draftUpdates[0].d.status).toBe("approved");
    expect(draftUpdates[0].d.assigned_tale_id).toBe(31);
    expect(draftUpdates[0].d.decided_by).toBe("admin");
    // moveFile called 4 times
    expect(moveFile).toHaveBeenCalledTimes(4);
  });

  test("requireAuth is called with the request", async () => {
    const admin = require("../src/admin");
    admin.requireAuth.mockClear();
    admin.__setDraft("pending", true);
    const req = { data: { draftId: "d1" }, auth: { uid: "admin" } };
    await approveDraftHandler(req);
    expect(admin.requireAuth).toHaveBeenCalledWith(req);
  });

  test("throws not-found when draft does not exist", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("pending", false);
    await expect(
      approveDraftHandler({ data: { draftId: "missing" }, auth: { uid: "admin" } })
    ).rejects.toThrow("Draft not found");
    admin.__setDraft("pending", true);
  });

  test("throws failed-precondition when draft already approved", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("approved", true);
    await expect(
      approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } })
    ).rejects.toThrow(/already/);
    admin.__setDraft("pending", true);
  });

  test("throws invalid-argument when draftId missing", async () => {
    await expect(
      approveDraftHandler({ data: {}, auth: { uid: "admin" } })
    ).rejects.toThrow("draftId required");
  });

  test("throws failed-precondition when the draft is missing an asset (e.g. no image yet)", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("pending", true);
    admin.__setDraftOverrides({ image_url: "" });
    await expect(
      approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } })
    ).rejects.toThrow(/missing image\/audio assets/);
    admin.__setDraftOverrides({});
  });

  // __sets acumula entradas de TODOS los tests anteriores en este archivo
  // (el mock de admin no resetea el array entre tests), así que cada test
  // aquí sólo mira las 2 últimas entradas "tales" — las que genera su propia
  // llamada a approveDraftHandler.
  test("propagates is_premium_tale: true from draft to both published tales", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("pending", true);
    admin.__setDraftOverrides({ is_premium_tale: true });

    await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    const talesSets = admin.__sets.filter((s) => s.name === "tales").slice(-2);
    expect(talesSets[0].d.is_premium_tale).toBe(true);
    expect(talesSets[1].d.is_premium_tale).toBe(true);
    admin.__setDraftOverrides({});
  });

  test("defaults is_premium_tale to false when the draft has no such field", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("pending", true);

    await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    const talesSets = admin.__sets.filter((s) => s.name === "tales").slice(-2);
    expect(talesSets[0].d.is_premium_tale).toBe(false);
    expect(talesSets[1].d.is_premium_tale).toBe(false);
  });

  test("propagates category_id from draft to both published tales", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("pending", true);
    admin.__setDraftOverrides({ category_id: "cat_abc" });

    await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    const talesSets = admin.__sets.filter((s) => s.name === "tales").slice(-2);
    expect(talesSets[0].d.category_id).toBe("cat_abc");
    expect(talesSets[1].d.category_id).toBe("cat_abc");
    admin.__setDraftOverrides({});
  });

  test("defaults category_id to null when the draft has no such field", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("pending", true);

    await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    const talesSets = admin.__sets.filter((s) => s.name === "tales").slice(-2);
    expect(talesSets[0].d.category_id).toBe(null);
    expect(talesSets[1].d.category_id).toBe(null);
  });

  test("falls back to the draft's existing asset URL when the storage move fails (e.g. a re-published legacy tale with no file at drafts/{id}/)", async () => {
    const admin = require("../src/admin");
    const { moveFile } = require("../src/storage");
    admin.__setDraft("pending", true);
    moveFile.mockRejectedValueOnce(new Error("No such object: drafts/d1/image_1024.png"));

    await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    const talesSets = admin.__sets.filter((s) => s.name === "tales").slice(-2);
    // image_1024.png move failed -> falls back to draftDoc.image_url; the other 3 moves still succeeded normally
    expect(talesSets[0].d.image_url).toBe("https://storage.googleapis.com/b/drafts/d1/image_1024.png");
    expect(talesSets[0].d.audio_url).toContain("tales/31/audio_es.mp3");
    const commonSets = admin.__sets.filter((s) => s.name === "tales_common_data").slice(-1);
    expect(commonSets[0].d.image_url_1024px).toBe("https://storage.googleapis.com/b/drafts/d1/image_1024.png");
  });

  test("publica la portada ligera", async () => {
    const admin = require("../src/admin");
    const { uploadBuffer, downloadFile } = require("../src/storage");
    admin.__setDraft("pending", true);
    uploadBuffer.mockClear();
    downloadFile.mockClear();

    await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    expect(downloadFile).toHaveBeenCalledWith(expect.objectContaining({ path: "tales/31/image_1024.png" }));
    const url = "https://storage.googleapis.com/b/tales/31/image_640_abcd1234.webp";
    expect(uploadBuffer).toHaveBeenCalledWith(expect.objectContaining({
      path: "tales/31/image_640_abcd1234.webp",
      contentType: "image/webp",
      cacheControl: "public, max-age=31536000, immutable",
    }));
    const talesSets = admin.__sets.filter((s) => s.name === "tales").slice(-2);
    const commonSets = admin.__sets.filter((s) => s.name === "tales_common_data").slice(-1);
    expect(talesSets[0].d.image_url_640px).toBe(url);
    expect(talesSets[1].d.image_url_640px).toBe(url);
    expect(commonSets[0].d.image_url_640px).toBe(url);
  });

  test("no intenta el WebP si la imagen 1024 no se movió a la carpeta del cuento", async () => {
    const admin = require("../src/admin");
    const { moveFile, downloadFile } = require("../src/storage");
    admin.__setDraft("pending", true);
    downloadFile.mockClear();
    moveFile.mockRejectedValueOnce(new Error("No such object"));

    await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    expect(downloadFile).not.toHaveBeenCalled();
    const commonSets = admin.__sets.filter((s) => s.name === "tales_common_data").slice(-1);
    expect(commonSets[0].d.image_url_640px).toMatch(/tales\/31\/image_640\.png$/);
  });

  test("si no se puede crear el WebP, publica con el PNG", async () => {
    const admin = require("../src/admin");
    const { downloadFile } = require("../src/storage");
    admin.__setDraft("pending", true);
    downloadFile.mockRejectedValueOnce(new Error("boom"));
    const warn = jest.spyOn(console, "warn").mockImplementation(() => {});

    const result = await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    expect(result.taleId).toBe(31);
    expect(warn).toHaveBeenCalled();
    warn.mockRestore();
    const talesSets = admin.__sets.filter((s) => s.name === "tales").slice(-2);
    expect(talesSets[0].d.image_url_640px).toMatch(/tales\/31\/image_640\.png$/);
  });

  test("lleva el vídeo de cada idioma del borrador a su cuento", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("scheduled", true);
    admin.__setDraftOverrides({ video_url_es: "https://v/es.mp4", video_url_en: "https://v/en.mp4" });

    await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    const talesSets = admin.__sets.filter((s) => s.name === "tales").slice(-2);
    expect(talesSets[0].d.video_url).toBe("https://v/es.mp4");
    expect(talesSets[1].d.video_url).toBe("https://v/en.mp4");
    admin.__setDraftOverrides({});
  });

  test("sin vídeo en el borrador, el cuento se publica sin video_url", async () => {
    const admin = require("../src/admin");
    admin.__setDraft("pending", true);

    await approveDraftHandler({ data: { draftId: "d1" }, auth: { uid: "admin" } });

    const talesSets = admin.__sets.filter((s) => s.name === "tales").slice(-2);
    expect("video_url" in talesSets[0].d).toBe(false);
    expect("video_url" in talesSets[1].d).toBe(false);
  });
});
