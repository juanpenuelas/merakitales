const sharp = require("sharp");
const { resizeToWidth, downloadFile, fileExists, makeCover, uploadBuffer } = require("../src/storage");

describe("storage helpers", () => {
  test("resizeToWidth scales a PNG buffer down", async () => {
    const original = await sharp({
      create: { width: 1024, height: 1024, channels: 4, background: "#fff" },
    }).png().toBuffer();
    const resized = await resizeToWidth({ buffer: original, width: 640 });
    const meta = await sharp(resized).metadata();
    expect(meta.width).toBe(640);
  });

  test("resizeToWidth does not upscale", async () => {
    const original = await sharp({
      create: { width: 400, height: 400, channels: 4, background: "#fff" },
    }).png().toBuffer();
    const resized = await resizeToWidth({ buffer: original, width: 640 });
    const meta = await sharp(resized).metadata();
    expect(meta.width).toBe(400);
  });
});

describe("downloadFile", () => {
  test("returns the file's buffer contents", async () => {
    const mockBuffer = Buffer.from("hello");
    const bucket = { file: jest.fn(() => ({ download: jest.fn(async () => [mockBuffer]) })) };
    const result = await downloadFile({ bucket, path: "some/path.png" });
    expect(result).toBe(mockBuffer);
    expect(bucket.file).toHaveBeenCalledWith("some/path.png");
  });
});

describe("fileExists", () => {
  test("returns true when the file exists", async () => {
    const bucket = { file: jest.fn(() => ({ exists: jest.fn(async () => [true]) })) };
    expect(await fileExists({ bucket, path: "a" })).toBe(true);
  });

  test("returns false when the file does not exist", async () => {
    const bucket = { file: jest.fn(() => ({ exists: jest.fn(async () => [false]) })) };
    expect(await fileExists({ bucket, path: "a" })).toBe(false);
  });
});

describe("makeCover", () => {
  const png = (background) => sharp({
    create: { width: 2048, height: 2048, channels: 4, background },
  }).png().toBuffer();

  test("makeCover convierte a WebP de 640", async () => {
    const { buffer, name } = await makeCover({ buffer: await png("#fff") });
    const meta = await sharp(buffer).metadata();
    expect(meta.format).toBe("webp");
    expect(meta.width).toBe(640);
    expect(name).toMatch(/^image_640_[0-9a-f]{8}\.webp$/);
  });

  test("makeCover cambia el nombre si cambia la imagen", async () => {
    const a = await makeCover({ buffer: await png("#ff0000") });
    const b = await makeCover({ buffer: await png("#0000ff") });
    expect(a.name).not.toBe(b.name);
  });
});

describe("uploadBuffer", () => {
  test("uploadBuffer guarda cacheControl", async () => {
    const file = { save: jest.fn(async () => {}), makePublic: jest.fn(async () => {}) };
    const bucket = { name: "b", file: jest.fn(() => file) };
    await uploadBuffer({
      bucket, path: "p.webp", buffer: Buffer.from("x"), contentType: "image/webp",
      cacheControl: "public, max-age=31536000, immutable",
    });
    expect(file.save).toHaveBeenCalledWith(expect.any(Buffer), {
      metadata: { contentType: "image/webp", cacheControl: "public, max-age=31536000, immutable" },
    });
  });
});
