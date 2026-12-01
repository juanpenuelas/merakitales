# App con vídeos Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ver los cuentos en vídeo, con velocidad y enlaces temporales para proteger los premium.

**Architecture:** `getVideoUrl` comprueba el acceso y firma un enlace de una hora. `TaleMedia` sustituye al reproductor de audio en las pantallas de móvil y tableta, y muestra solo el vídeo o solo el audio.

**Tech Stack:** Flutter 3.29.3, `video_player` 2.10.1, `firebase_app_check` 0.3.2+7, `cloud_functions` (ya instalada), `assets_audio_player` (ya instalada), Node.js 24, RevenueCat REST API v2.

**Spec:** `docs/superpowers/specs/2026-12-01-app-con-videos-design.md`

## Global Constraints

- Velocidades exactas: 1, 1.25, 1.5, 1.75 y 2; siempre empieza en 1.
- App Check es obligatorio solo en `getVideoUrl`. No tocar las reglas, las demás funciones ni `lib/admin`.
- Enlaces de una hora. No escribir enlaces, claves ni `customerId` en el registro.
- iOS sigue con StoreKit 1. No actualizar Flutter ni `firebase-functions`. Sin estadísticas.
- No desplegar, dar permisos, subir vídeos ni enviar versiones sin el sí de Juan.
- Una rama por tarea; merge y push antes de abrir la siguiente.

## Review Focus

- La suscripción caducó, pero la app aún la recuerda: no entrega el enlace y muestra un mensaje con Reintentar.
- El cuento pasó a premium en la rotación mientras estaba abierto: decide el dato actual de Firestore, no el de la app.
- El enlace caduca durante una pausa larga: Reintentar pide otro y sigue donde estaba.
- Se cambia a Audio o se sale mientras carga el vídeo: no se reproduce nada después y se libera el reproductor.
- RevenueCat falla, tarda o no conoce al cliente: nunca da acceso; los dos primeros casos se pueden reintentar.

### Task 1: `getVideoUrl`

**Files:**
- Create: `firebase/functions/src/getVideoUrl.js`
- Modify: `firebase/functions/index.js`
- Test: `firebase/functions/__tests__/getVideoUrl.test.js`

**Interfaces:**
- Produces: `hasPremium(customerId: string, now: Date): Promise<boolean>`; `getVideoUrlHandler(req): Promise<{ url: string }>`. Errores: `invalid-argument`, `not-found`, `permission-denied`, `unavailable`.

- [ ] **Step 1:** Pruebas con Firestore, Storage y `fetch` simulados:
  - Cuento gratis: devuelve el enlace y no llama a RevenueCat.
  - Premium: con `premium` activo devuelve el enlace; sin él, caducado, con otro derecho o con un 404, `permission-denied`.
  - Error 429/500, fallo de red o más de 5 segundos: `unavailable`.
  - `taleDocId` vacío o con `/`, o `customerId` vacío en un premium: `invalid-argument`. Cuento inexistente o sin `video_path`: `not-found`.
  - Un `video_path` fuera de `videos/` da `not-found` y no se firma.
  - Los caracteres especiales de `customerId` se codifican en la URL; la firma usa `version: "v4"`, `action: "read"` y caduca a los 3.600 s.
- [ ] **Step 2:** `npx jest getVideoUrl` falla porque no existe el módulo.
- [ ] **Step 3:** Implementar. RevenueCat: `GET https://api.revenuecat.com/v2/projects/{REVENUECAT_PROJECT_ID}/customers/{id}/active_entitlements` con `Authorization: Bearer`. Da acceso si hay un elemento con `entitlement_id === REVENUECAT_ENTITLEMENT_ID` y `expires_at` nulo o posterior a `now`. La clave está en Secret Manager (`REVENUECAT_SECRET_KEY`); los dos identificadores no son secretos y son constantes de `getVideoUrl.js`. Copiarlos de la configuración de RevenueCat; si no están disponibles, pedírselos a Juan antes de este paso.
- [ ] **Step 4:** Exportar con `onCall({ region: "europe-west1", timeoutSeconds: 15, memory: "256MiB", enforceAppCheck: true, secrets: ["REVENUECAT_SECRET_KEY"] }, getVideoUrlHandler)`.
- [ ] **Step 5:** Las pruebas nuevas pasan, y en el resto solo siguen fallando las cinco de siempre. Comprobar con Node 24 que se cargan las 12 funciones. Commit.

### Task 2: Velocidad en el audio

**Files:**
- Create: `lib/components/speed_selector.dart`
- Modify: `lib/flutter_flow/flutter_flow_audio_player.dart`
- Test: `test/speed_selector_test.dart`

**Interfaces:**
- Produces: `const playbackSpeeds = [1.0, 1.25, 1.5, 1.75, 2.0]`; `SpeedSelector({required double value, required ValueChanged<double> onChanged, required bool isSpanish})`.

- [ ] **Step 1:** Prueba: muestra las cinco velocidades (`1,25×` en español, `1.25×` en inglés), marca la actual, devuelve la pulsada y cabe a 320 px con el texto al 200 %. Cada botón mide al menos 48×48 y tiene una etiqueta accesible.
- [ ] **Step 2:** Comprobar que falla, implementarlo y comprobar que pasa.
- [ ] **Step 3:** Añadirlo al reproductor de audio. Llama a `setPlaySpeed` y vuelve a aplicar la velocidad al reanudar. Al cambiar de audio, vuelve a 1×.
- [ ] **Step 4:** Probar en el emulador de Android y el simulador de iPhone: las cinco velocidades, pausar y reanudar, y entrar en otro cuento. Commit.

### Task 3: Vídeo en la app

**Files:**
- Create: `lib/services/video_url_service.dart`, `lib/components/tale_video_player.dart`, `lib/components/tale_media.dart`
- Modify: `pubspec.yaml`, `pubspec.lock`, `ios/Podfile.lock`, `ios/Runner/Runner.entitlements`, `lib/main.dart`, `lib/backend/schema/tales_record.dart`, `lib/services/subscription_service.dart`, `lib/components/tale_detail_mobile_component_widget.dart`, `lib/components/tale_detail_tablet_component_widget.dart`
- Test: `test/tale_media_test.dart`, `test/tale_video_player_test.dart`

**Interfaces:**
- Consumes: la función `getVideoUrl` (Task 1) y `SpeedSelector` (Task 2).
- Produces: `TalesRecord.videoPath` y `hasVideoPath()`; `VideoUrlService.getUrl(String taleDocId): Future<Uri>`, que obtiene `customerId` con `PurchasesWrapper.getAppUserId(): Future<String>`; `TaleVideoPlayer({required Future<Uri> Function() loadUrl, required String posterUrl, required bool isSpanish, VideoPlayerController Function(Uri) createController})`, donde `createController` usa por defecto `VideoPlayerController.networkUrl`; `TaleMedia({required TalesRecord tale, required bool isSpanish, required Widget audio, required Widget video})`.

- [ ] **Step 1:** Pruebas de `TaleMedia`: con vídeo y audio empieza en Vídeo y solo existe un reproductor; al cambiar, el otro se elimina. Con uno solo, no hay selector; sin ninguno, no aparece nada.
- [ ] **Step 2:** Pruebas de `TaleVideoPlayer` con un controlador falso: no pide el enlace hasta pulsar Reproducir; dos toques seguidos lo piden una sola vez; aplica la velocidad; si hay un error, Reintentar pide otro enlace y conserva la posición y la velocidad; si se cierra durante la carga, no reproduce y libera el controlador; al pasar la app a segundo plano o abrir otra pantalla, se pausa, excepto al entrar en su propia pantalla completa.
- [ ] **Step 3:** Comprobar que fallan, instalar las dos dependencias con las versiones exactas del Tech Stack, implementarlo y comprobar que pasan. Pantalla completa usa **el mismo controlador**; al salir, también con el gesto de volver, se restauran la orientación y las barras del sistema.
- [ ] **Step 4:** Activar App Check después de Firebase y solo en móvil: Play Integrity y App Attest con DeviceCheck de reserva; proveedor de depuración solo con `kDebugMode`. Un fallo de App Check no impide abrir la app ni usar el audio. En iOS, añadir `com.apple.developer.devicecheck.appattest-environment` con el valor `production`.
- [ ] **Step 5:** Sustituir el audio por `TaleMedia` en las pantallas de móvil y tableta, dentro de la condición `!showPremiumTeaser`. El límite de 7 no cambia.
- [ ] **Step 6:** Pasan todas las pruebas; compilan AAB e IPA. Comprobar las librerías de 16 KB y que no hay permisos nuevos. Probar móvil y tableta, modo claro y oscuro, texto grande, giro y gesto de volver. Commit.

### Task 4: Prueba completa

**Files:**
- Create: `video-lab/cuentos-parallax/subir_videos.js` (ignorado por Git)
- Modify: `pubspec.yaml` (siguiente número de compilación)

- [ ] **Step 1:** `subir_videos.js` solo comprueba si no se añade `--aplicar`. Sube sin acceso público, con `video/mp4`, una ruta nueva por versión y sin sobrescribir. Comprueba el MD5 y después cambia solo `video_path`. Antes guarda una copia de los datos que cambia.
- [ ] **Step 2:** Con los permisos de Juan, configurar el servidor, desplegar **solo** `getVideoUrl` y subir un cuento gratis y uno premium en los dos idiomas.
- [ ] **Step 3:** Versiones de prueba en Android y iPhone. Comprobar: gratis sin pagar, premium sin pagar (denegado), premium con suscripción de prueba, suscripción caducada, llamada sin App Check (denegada), acceso directo al archivo (denegado) y enlace caducado.
- [ ] **Step 4:** Enseñar el resultado a Juan. Con su sí, subir los demás vídeos y publicar la política de privacidad antes de enviar la app a revisión.
