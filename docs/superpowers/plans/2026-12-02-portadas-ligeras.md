# Plan de implementación: portadas ligeras

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Objetivo:** guardar las portadas en el móvil y pasar de PNG de ~988 KB a WebP de ~41 KB, tanto en los cuentos publicados como en los nuevos.

**Arquitectura:** la app usa `CachedNetworkImage`, que ya está instalado. Al publicar, Functions crea el WebP a partir de `image_1024.png`, con un hash en el nombre. Un programa local convierte una sola vez las 37 portadas actuales.

**Tecnología:** Flutter 3.29.3, `cached_network_image` 3.4.1, Node 24, `sharp` 0.33 y Firestore/Storage (`merakitales-5rltbl`).

**Diseño:** `docs/superpowers/specs/2026-12-02-portadas-ligeras-design.md`

## Condiciones generales
- WebP de 640 px de ancho máximo, calidad 80 y sin ampliar.
- Nombre: `tales/<id>/image_640_<8 primeros caracteres del sha1 del WebP>.webp`, con `Cache-Control: public, max-age=31536000, immutable`.
- Si la conversión falla al publicar, se publica con el PNG, como ahora. **Nunca se borra un PNG.**
- No se añaden dependencias ni se actualiza Flutter. `useMaterial3: false`.
- No se despliega, no se sube nada a Storage, no se cambia Firestore y no se crea ninguna versión sin el sí de Juan.
- Pruebas de Functions: 77 pasan y 5 fallaban antes del cambio. Cualquier fallo nuevo es un error.

## Puntos que hay que vigilar
1. Un borrador sin `image_1024.png` en su carpeta se publica con el PNG anterior, sin dar error (tarea 2).
2. Si una portada no carga, se muestra el icono de libro, como ahora (tarea 3).
3. Si se reutiliza un ID de cuento, la nueva portada debe tener otro nombre. Lo garantiza el hash (tarea 1).
4. Si el programa de las 37 se interrumpe, al repetirlo no se duplica nada y se saltan las ya convertidas (tarea 4).
5. Si el original es más grande, por ejemplo de 2048 px, debe salir con 640 px de ancho (tarea 1).

---

### Tarea 1: crear la portada ligera

**Archivos:** modificar `firebase/functions/src/storage.js` y probar en `firebase/functions/__tests__/storage.test.js`.

**Interfaces:**
- Produce `makeCover({ buffer }) -> Promise<{ buffer: Buffer, name: string }>`, con un nombre como `image_640_<hash8>.webp`.
- Produce `uploadBuffer({ bucket, path, buffer, contentType, cacheControl })`. `cacheControl` es opcional: si no se indica, no se envía y todo funciona como hasta ahora.

- [ ] **Paso 1: escribir las pruebas que deben fallar**
  - `makeCover convierte a WebP de 640`: con un PNG de 2048 × 2048, el resultado tiene `format === "webp"`, `width === 640` y un nombre que cumple `/^image_640_[0-9a-f]{8}\.webp$/`.
  - `makeCover cambia el nombre si cambia la imagen`: dos PNG de colores distintos dan nombres distintos.
  - `uploadBuffer guarda cacheControl`: con un `file.save` simulado, recibe `metadata: { contentType: "image/webp", cacheControl: "public, max-age=31536000, immutable" }`.
- [ ] **Paso 2:** ejecutar `npx jest __tests__/storage.test.js`. Esperado: fallan las 3 nuevas.
- [ ] **Paso 3:** implementar `makeCover` con `sharp(...).resize({ width: 640, withoutEnlargement: true }).webp({ quality: 80 })` y `crypto` sha1. Añadir `cacheControl` a `uploadBuffer`.
- [ ] **Paso 4:** ejecutar `npx jest`. Esperado: 80 pasan y fallan solo las 5 anteriores.
- [ ] **Paso 5:** hacer commit con `feat(functions): portada ligera en WebP`.

### Tarea 2: publicar con portada ligera

**Archivos:** modificar `firebase/functions/src/approveDraft.js` (`publishDraft`) y `firebase/functions/index.js` (`publishScheduledTales`, `memory: "512MiB"`). Probar en `firebase/functions/__tests__/approveDraft.test.js`.

**Interfaces:**
- Usa `makeCover` y `uploadBuffer` de la tarea 1, y `downloadFile` de `storage.js`.
- Comportamiento: se sigue moviendo `image_640.png` como ahora, para que retirar un cuento funcione igual. Después, si `image_1024.png` está en `tales/<id>/`, se crea el WebP y se usa su URL en `image_url_640px` de la ficha común y de los dos cuentos. Si algo falla, se registra con `console.warn` y se usa el PNG.

- [ ] **Paso 1: escribir las pruebas que deben fallar**
  - En el mock de `../src/storage`, añadir `downloadFile`, `makeCover` y `uploadBuffer`.
  - `publica la portada ligera`: el WebP se sube a `tales/31/image_640_abcd1234.webp`, con `contentType: "image/webp"` y el `cacheControl` de un año. Su URL aparece en `image_url_640px` de los tres documentos.
  - `si no se puede crear el WebP, publica con el PNG`: si `downloadFile` da error, `image_url_640px` termina en `tales/31/image_640.png` y la publicación funciona.
- [ ] **Paso 2:** ejecutar `npx jest __tests__/approveDraft.test.js`. Esperado: fallan las 2 nuevas.
- [ ] **Paso 3:** implementarlo en `publishDraft` y añadir `memory: "512MiB"` a `publishScheduledTales`.
- [ ] **Paso 4:** ejecutar `npx jest`. Esperado: 82 pasan y fallan solo las 5 anteriores.
- [ ] **Paso 5:** hacer commit con `feat(functions): publicar con portada ligera`.

### Tarea 3: guardar las portadas en el móvil

**Archivos:** modificar `lib/components/tale_cover_card.dart`, `lib/components/tale_detail_mobile_component_widget.dart` y `lib/components/tale_detail_tablet_component_widget.dart`. Probar en `test/tale_cover_card_test.dart`.

**Interfaces:** cambiar cada `Image.network(<portada>)` por `CachedNetworkImage(imageUrl: ...)`, también en la imagen ampliada. Mantener `width`, `height` y `fit`. El icono actual pasa a `errorWidget`. Añadir un `placeholder` del color `alternate` del tema y `fadeInDuration: Duration(milliseconds: 150)`. En la imagen ampliada, usar `CachedNetworkImageProvider` si hace falta un `ImageProvider`.

- [ ] **Paso 1: escribir la prueba que debe fallar**
  - `la portada usa la caché`: `expect(find.byType(CachedNetworkImage), findsOneWidget)` y `expect(find.byType(Image), findsNothing)` antes de que cargue.
  - Si `path_provider` no está disponible en las pruebas, simularlo dentro de la prueba sin cambiar el código de la app.
- [ ] **Paso 2:** ejecutar `flutter test test/tale_cover_card_test.dart`. Esperado: falla la nueva.
- [ ] **Paso 3:** cambiar los tres archivos.
- [ ] **Paso 4:** ejecutar `grep -c "Image.network" <los tres archivos>`. Esperado: `0` en los tres. Después ejecutar `flutter test`. Esperado: pasan 115, las 114 anteriores y la nueva.
- [ ] **Paso 5:** hacer commit con `feat(app): portadas guardadas en el móvil`.

### Tarea 4: convertir las 37 portadas actuales (sin aplicar)

**Archivo:** crear `video-lab/portadas/portadas_ligeras.js`. Git no lo guarda y se ejecuta desde `firebase/functions`.

**Interfaces:** `node ../../video-lab/portadas/portadas_ligeras.js [--aplicar]`. Usa `makeCover` y `uploadBuffer` de la tarea 1.

- **Sin `--aplicar`:** lee las 37 `tales_common_data` y descarga su `image_url_640px`. Crea el WebP y guarda en `video-lab/portadas/muestras/` el PNG y el WebP de 5 portadas, para enseñárselas a Juan. Muestra el total de MB antes y después. Salta las que ya terminan en `.webp`. No escribe nada en Firebase.
- **Con `--aplicar`:** solo con el sí de Juan. Primero guarda una copia con los 111 enlaces y `updateTime` en `video-lab/portadas/copia-<fecha>.json`. Después sube los WebP y actualiza la ficha común y los dos cuentos de cada `tale_id` en un batch, comprobando `lastUpdateTime`. Al final, vuelve a leer los datos y comprueba que cada enlace responde 200 con `image/webp`.

- [ ] **Paso 1:** ejecutar el programa sin `--aplicar`. Esperado: 37 portadas, unos 35,7 MiB antes y unos 1,5 MiB después, y las muestras guardadas.
- [ ] **Paso 2:** comparar las muestras y enviárselas a Juan. Si no le convencen, usar JPEG con calidad 82.

### Tarea 5: comprobación final
- [ ] Ejecutar `flutter test`, `npx jest` y `flutter analyze` en los archivos modificados. Esperado: sin fallos ni avisos nuevos.
- [ ] En el simulador de iOS, cargar el menú, cerrar la app del todo, cortar la conexión del Mac y volver a abrirla. Las portadas ya vistas deben aparecer.
- [ ] Revisión independiente de la rama completa y merge en `main`.
- [ ] **Pedir permiso a Juan** para: ejecutar `--aplicar`, desplegar `approveDraft` y `publishScheduledTales`, y crear o subir la versión de prueba.
