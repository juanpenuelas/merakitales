const mockTx = { get: jest.fn(), update: jest.fn() };
const mockDb = {
  collection: jest.fn((name) => ({ name })),
  runTransaction: jest.fn((fn) => fn(mockTx)),
};
jest.mock("../src/admin", () => ({ db: mockDb }));

const { mondayInMadrid, pickRotation, rotateFreeTalesHandler } = require("../src/rotateFreeTales");

const ts = (iso) => ({ toMillis: () => Date.parse(iso) });
const LUNES = new Date("2026-12-07T05:00:00Z"); // lunes, 6:00 en Madrid
const SEMANA = 7 * 24 * 3600 * 1000;

/** Un documento por idioma, como en `tales`. */
function cuento(id, { free = false, created = "2026-07-28T08:00:00Z", changed, langs = ["es", "en"] } = {}) {
  return langs.map((lang) => {
    const data = { tale_id: id, lang, is_premium_tale: !free, created_at: ts(created) };
    if (changed) data.free_changed_at = ts(changed);
    return { ref: `${id}-${lang}`, data: () => data };
  });
}
const gratis = () => [43, 47, 54, 65, 70].flatMap((id) => cuento(id, { free: true }));
const ids = (r) => [r.out.id, r.in.id];

function aplicar({ out, in: entra }, now) {
  for (const [t, premium] of [[out, true], [entra, false]]) {
    t.docs.forEach((d) => Object.assign(d.data(), { is_premium_tale: premium, free_changed_at: ts(now.toISOString()) }));
  }
}

describe("mondayInMadrid", () => {
  test("usa la hora de Madrid, no UTC", () => {
    expect(mondayInMadrid(new Date("2026-12-06T22:30:00Z"))).toBe("2026-11-30"); // domingo 23:30
    expect(mondayInMadrid(new Date("2026-12-06T23:30:00Z"))).toBe("2026-12-07"); // lunes 00:30
    expect(mondayInMadrid(new Date("2026-07-05T22:30:00Z"))).toBe("2026-07-06"); // lunes 00:30, verano
    expect(mondayInMadrid(new Date("2027-01-01T12:00:00Z"))).toBe("2026-12-28");
  });
});

describe("pickRotation", () => {
  test("sale el más antiguo de los gratuitos y entra el premium que más espera", () => {
    const docs = [
      ...cuento(47, { free: true, created: "2026-07-28T12:14:00Z" }),
      ...cuento(43, { free: true, created: "2026-07-28T12:08:00Z" }),
      ...[54, 65, 70].flatMap((id) => cuento(id, { free: true, created: "2026-07-28T13:00:00Z" })),
      ...cuento(34, { created: "2026-07-28T10:57:00Z" }),
      ...cuento(31, { created: "2026-07-28T08:04:00Z" }),
    ];
    expect(ids(pickRotation(docs, LUNES))).toEqual([43, 31]);
  });

  test("con la misma fecha decide el número más bajo", () => {
    expect(ids(pickRotation([...cuento(34), ...cuento(31), ...gratis().reverse()], LUNES))).toEqual([43, 31]);
  });

  test("ocho semanas seguidas: orden aprobado y siempre cinco gratis", () => {
    const docs = [...gratis(), ...[31, 34, 35, 36, 37, 38, 39, 40].flatMap((id) => cuento(id))];
    const salen = [], entran = [];
    for (let n = 0; n < 8; n++) {
      const now = new Date(LUNES.getTime() + n * SEMANA), r = pickRotation(docs, now);
      salen.push(r.out.id); entran.push(r.in.id);
      aplicar(r, now);
      for (const lang of ["es", "en"]) {
        expect(docs.filter((d) => d.data().lang === lang && !d.data().is_premium_tale)).toHaveLength(5);
      }
    }
    expect(salen).toEqual([43, 47, 54, 65, 70, 31, 34, 35]);
    expect(entran).toEqual([31, 34, 35, 36, 37, 38, 39, 40]);
  });

  test("un cuento recién publicado entra el último", () => {
    const docs = [
      ...gratis(),
      ...cuento(71, { created: "2026-12-06T10:00:00Z" }),
      ...cuento(40, { changed: "2026-11-30T05:00:00Z" }),
    ];
    expect(pickRotation(docs, LUNES).in.id).toBe(40);
  });

  test("no rota dos veces la misma semana, pero sí el lunes siguiente", () => {
    const docs = [...gratis(), ...cuento(31), ...cuento(34)];
    aplicar(pickRotation(docs, LUNES), LUNES);
    expect(pickRotation(docs, new Date("2026-12-07T05:10:00Z"))).toBeNull();
    expect(pickRotation(docs, new Date("2026-12-13T22:30:00Z"))).toBeNull(); // domingo
    expect(ids(pickRotation(docs, new Date("2026-12-14T05:00:00Z")))).toEqual([47, 34]);
  });

  test("si no hay exactamente cinco gratis, da error", () => {
    expect(() => pickRotation([...gratis(), ...cuento(71, { free: true }), ...cuento(31)], LUNES)).toThrow(/6/);
    expect(() => pickRotation([...gratis().slice(2), ...cuento(31)], LUNES)).toThrow(/4/);
  });

  test("si un cuento es gratis solo en un idioma, da error", () => {
    const docs = [...gratis(), ...cuento(31, { free: true, langs: ["es"] }), ...cuento(31, { langs: ["en"] })];
    expect(() => pickRotation(docs, LUNES)).toThrow(/31/);
  });

  test("el que entra debe estar en todos los idiomas del que sale", () => {
    const soloEs = cuento(31, { langs: ["es"] });
    expect(pickRotation([...gratis(), ...soloEs, ...cuento(34)], LUNES).in.id).toBe(34);
    expect(() => pickRotation([...gratis(), ...soloEs], LUNES)).toThrow(/premium/);
  });
});

describe("rotateFreeTalesHandler", () => {
  beforeEach(() => jest.clearAllMocks());

  test("cambia los dos cuentos en todos los idiomas, en una transacción y solo dos campos", async () => {
    mockTx.get.mockResolvedValue({ docs: [...gratis(), ...cuento(31)] });
    await rotateFreeTalesHandler({});

    expect(mockDb.runTransaction).toHaveBeenCalledTimes(1);
    expect(mockTx.get).toHaveBeenCalledWith({ name: "tales" });
    const cambios = mockTx.update.mock.calls.map(([ref, d]) => [ref, d.is_premium_tale]);
    expect(cambios.sort()).toEqual([["31-en", false], ["31-es", false], ["43-en", true], ["43-es", true]]);
    for (const [, d] of mockTx.update.mock.calls) {
      expect(Object.keys(d).sort()).toEqual(["free_changed_at", "is_premium_tale"]);
      expect(d.free_changed_at).toBeInstanceOf(Date);
    }
  });

  test("si ya se rotó esta semana, no escribe nada", async () => {
    mockTx.get.mockResolvedValue({
      docs: [...gratis(), ...cuento(31, { changed: new Date().toISOString() }), ...cuento(34)],
    });
    await rotateFreeTalesHandler({});
    expect(mockTx.update).not.toHaveBeenCalled();
  });

  test("si algo no cuadra, da error y no escribe nada", async () => {
    mockTx.get.mockResolvedValue({ docs: [...gratis(), ...cuento(71, { free: true }), ...cuento(31)] });
    await expect(rotateFreeTalesHandler({})).rejects.toThrow();
    expect(mockTx.update).not.toHaveBeenCalled();
  });
});
