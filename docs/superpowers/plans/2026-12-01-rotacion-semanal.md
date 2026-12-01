# Rotación semanal Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cambiar cada lunes un cuento gratuito por uno premium, en todos los idiomas a la vez.

**Architecture:** Una función pura elige el cambio y otra lo aplica dentro de una transacción de Firestore. `index.js` la programa.

**Tech Stack:** Node.js 24, firebase-functions 4.9.0 (no actualizar), firebase-admin, Jest.

**Spec:** `docs/superpowers/specs/2026-12-01-rotacion-semanal-design.md`

## Global Constraints

- Lunes a las 6:00, `Europe/Madrid`, región `europe-west1`.
- Siempre cinco cuentos gratis; todos los idiomas a la vez o ninguno; una sola rotación por semana.
- Solo se escriben `is_premium_tale` y `free_changed_at`. Sin notificaciones.
- No desplegar sin el sí de Juan.

## Review Focus

- Reintento el mismo lunes: no hace nada.
- Semana calculada en UTC en vez de Madrid (lunes 00:30 en Madrid es domingo en UTC): cuenta como lunes.
- Seis gratuitos, por ejemplo porque se publicó un borrador sin marcar como premium: error y ningún cambio.
- Cuento gratis en español y premium en inglés: error y ningún cambio.
- El premium que más espera aún no está en todos los idiomas del que sale: entra el siguiente que sí lo está.

### Task 1: Rotación

**Files:**
- Create: `firebase/functions/src/rotateFreeTales.js`
- Modify: `firebase/functions/index.js`
- Test: `firebase/functions/__tests__/rotateFreeTales.test.js`

**Interfaces:**
- Produces: `mondayInMadrid(date: Date): string` (`YYYY-MM-DD`); `pickRotation(docs, now: Date): null | { out, in }`, donde cada lado es `{ id: number, langs: Set<string>, docs }`; `rotateFreeTalesHandler(event): Promise<void>`.

- [ ] **Step 1:** Escribir las pruebas con documentos falsos `{ ref, data() }`:
  - Sale 43 y entra 31 con las fechas reales de los primeros cuentos; con la misma fecha decide el número.
  - Tras 8 semanas simuladas, salen 43, 47, 54, 65, 70, 31, 34 y 35, y siempre hay cinco gratis.
  - Un cuento publicado hoy entra después de los que ya esperaban; uno que dejó de ser gratis ayer entra antes que uno publicado hoy.
  - Una prueba por cada línea de Review Focus, y otra sin ningún premium que pueda entrar (error).
  - El manejador actualiza todos los idiomas de los dos cuentos, solo con los dos campos y en una única transacción; si ya se rotó, no escribe.
- [ ] **Step 2:** `npx jest rotateFreeTales`. Debe fallar porque no existe el módulo.
- [ ] **Step 3:** Implementar las tres funciones. Orden: `free_changed_at ?? created_at` y después `tale_id`. La semana se obtiene con `Intl.DateTimeFormat` en `Europe/Madrid`. Leer la colección dentro de la transacción (`tx.get`).
- [ ] **Step 4:** Exportar `rotateFreeTales` en `index.js` con `onSchedule({ schedule: "0 6 * * 1", timeZone: "Europe/Madrid", region: "europe-west1", retryCount: 3 })`.
- [ ] **Step 5:** `npx jest rotateFreeTales` pasa. En `npx jest` solo fallan las cinco pruebas de `generateTaleAudio` y `generateTaleImage` que ya fallaban.
- [ ] **Step 6:** Simular 10 semanas con los datos reales, solo leyendo, y enseñarle el orden a Juan. Commit.
