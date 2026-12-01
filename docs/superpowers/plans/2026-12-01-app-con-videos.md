# App con vídeos Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ver los cuentos en vídeo y elegir la velocidad del vídeo y del audio.

**Architecture:** `TaleMedia` sustituye al reproductor de audio en las pantallas de móvil y tableta, y muestra solo el vídeo o solo el audio. `TailDetailWidget` le da la misma `GlobalKey` en las dos pantallas para que girar el móvil no cierre el reproductor.

**Tech Stack:** Flutter 3.29.3, `video_player` 2.10.1, `assets_audio_player` (ya instalada).

**Spec:** `docs/superpowers/specs/2026-12-01-app-con-videos-design.md`

## Global Constraints

- Velocidades exactas: 1, 1.25, 1.5, 1.75 y 2; siempre empieza en 1.
- Enlaces públicos en `video_url`. Sin App Check, servidor nuevo, cambios en las reglas ni estadísticas. No tocar `lib/admin`.
- iOS sigue con StoreKit 1. No actualizar Flutter ni otras dependencias.
- No subir vídeos, desplegar ni crear o enviar versiones sin el sí de Juan.
- Tareas 1 y 2 en la rama `feat/app-con-videos`; revisión independiente antes del merge y push.

## Review Focus

- Al girar el móvil en pantalla completa, `TailDetailWidget` pasa de la pantalla de móvil a la de tableta: el vídeo sigue con la misma posición y velocidad.
- La suscripción caduca o el reproductor desaparece estando en pantalla completa: se cierra la pantalla completa sin usar un controlador ya liberado y se restaura la orientación.
- Se cambia a Audio o se sale mientras carga el vídeo: no se reproduce nada después y se libera el reproductor.
- Se corta la conexión durante el vídeo: Reintentar sigue en la misma posición y velocidad.
- La app pasa a segundo plano: el vídeo se pausa y no se reanuda solo.

### Task 1: Velocidad en el audio

**Files:**
- Create: `lib/components/speed_selector.dart`
- Modify: `lib/flutter_flow/flutter_flow_audio_player.dart`
- Test: `test/speed_selector_test.dart`

**Interfaces:**
- Produces: `const playbackSpeeds = [1.0, 1.25, 1.5, 1.75, 2.0]`; `SpeedSelector({required double value, required ValueChanged<double> onChanged, required bool isSpanish})`.

- [ ] **Step 1:** Prueba: muestra las cinco velocidades (`1,25×` en español, `1.25×` en inglés), marca la actual, devuelve la pulsada y cabe a 320 px con el texto al 200 %. Cada botón mide al menos 48×48 y tiene una etiqueta accesible.
- [ ] **Step 2:** `flutter test test/speed_selector_test.dart` falla porque no existe el componente. Implementarlo y comprobar que pasa.
- [ ] **Step 3:** Añadirlo al reproductor de audio con `setPlaySpeed`. Mantiene la velocidad al reanudar; al cambiar de audio, vuelve a 1×.
- [ ] **Step 4:** `flutter test` pasa y `flutter analyze` no añade avisos en los archivos cambiados. Commit.

### Task 2: Vídeo en la app

**Files:**
- Create: `lib/components/tale_video_player.dart`, `lib/components/tale_media.dart`
- Modify: `pubspec.yaml`, `pubspec.lock`, `ios/Podfile.lock`, `lib/backend/schema/tales_record.dart`, `lib/tail_detail/tail_detail_widget.dart`, `lib/components/tale_detail_mobile_component_widget.dart`, `lib/components/tale_detail_tablet_component_widget.dart`
- Test: `test/tale_media_test.dart`, `test/tale_video_player_test.dart`

**Interfaces:**
- Consumes: `SpeedSelector` y `playbackSpeeds` (Task 1).
- Produces: `TalesRecord.videoUrl` y `hasVideoUrl()`; `TaleVideoPlayer({required String url, required String posterUrl, required bool isSpanish, VideoPlayerController Function(Uri) createController})`, donde `createController` usa por defecto `VideoPlayerController.networkUrl`; `TaleMedia({Key? key, Widget? video, Widget? audio, required bool isSpanish})`; las dos pantallas reciben `required GlobalKey mediaKey`.

- [ ] **Step 1:** Pruebas de `TaleMedia`: con vídeo y audio empieza en Vídeo y solo existe un reproductor; al cambiar, el otro se elimina. Con uno solo, no hay selector; sin ninguno, no aparece nada. Al moverlo entre dos pantallas con la misma `GlobalKey`, conserva el reproductor y la pestaña.
- [ ] **Step 2:** Pruebas de `TaleVideoPlayer` con una plataforma de vídeo falsa: no carga hasta pulsar Reproducir; dos toques seguidos cargan una sola vez; aplica la velocidad; tras un error, Reintentar conserva la posición y la velocidad. También, una prueba por cada línea de Review Focus, y otra que compruebe que el vídeo se pausa al abrir otra pantalla, pero no al entrar en su propia pantalla completa.
- [ ] **Step 3:** Comprobar que fallan, añadir `video_player: 2.10.1`, implementarlo y comprobar que pasan. Pantalla completa usa **el mismo controlador**; al salir, también con el gesto de volver, se restauran la orientación y las barras del sistema.
- [ ] **Step 4:** Sustituir el audio por `TaleMedia` en las dos pantallas, dentro de la condición `!showPremiumTeaser`. El límite de 7 no cambia.
- [ ] **Step 5:** Pasan todas las pruebas y compilan Android y iOS. Comprobar las librerías de 16 KB y que no hay permisos nuevos. Commit.

### Task 3: Prueba completa

**Files:**
- Create: `video-lab/cuentos-parallax/subir_videos.js` (ignorado por Git)

- [ ] **Step 1:** Probar en el emulador de Android y el simulador de iPhone, con un vídeo local y sin cambiar datos reales: velocidades del audio y del vídeo, pausar y reanudar, pantalla completa, giro, gesto de volver, segundo plano, móvil y tableta, modo claro y oscuro, y texto grande.
- [ ] **Step 2:** `subir_videos.js` solo comprueba si no se añade `--aplicar`. Usa una ruta nueva por versión, con `video/mp4`, y no sobrescribe nada. Comprueba el MD5 y después cambia solo `video_url`. Antes guarda una copia de los datos que cambia.
- [ ] **Step 3:** Confirmar los precios y pedir permiso para subir un cuento gratis y uno premium en los dos idiomas, y para crear las versiones de prueba.
- [ ] **Step 4:** En móviles reales: gratis sin pagar, premium sin pagar (sin reproductor), premium con una suscripción de prueba y después de que caduque, en español e inglés.
- [ ] **Step 5:** Enseñar el resultado a Juan. Con su sí, subir los demás vídeos. Publicar la política de privacidad antes de enviar la app a revisión.
