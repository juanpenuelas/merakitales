# App con vídeos

**Estado:** diseño y opción B aprobados por Juan el 2026-12-01.

## Por qué
La suscripción debe ofrecer los cuentos en vídeo, y quien no paga no debe poder abrir los vídeos premium con un enlace fijo.

## Qué verá el usuario
- Si el cuento tiene vídeo, puede elegir **Vídeo** (por defecto) o **Audio**. El texto sigue debajo. Solo hay un reproductor en pantalla, así que al cambiar se para el otro y se empieza desde el principio.
- El vídeo tiene pausa, barra de avance y pantalla completa en horizontal. Se pide el enlace al pulsar Reproducir, no al abrir el cuento.
- Vídeo y audio: 1×, 1,25×, 1,5×, 1,75× y 2×. Cada cuento empieza a 1×.
- Sin vídeo, el cuento queda como ahora, con velocidades en el audio.
- Si el vídeo falla, se muestra un mensaje con **Reintentar**. El audio sigue disponible.
- Un premium sin suscripción muestra lo mismo que ahora y no pide ningún enlace.
- El límite de 7 se sigue contando al abrir el cuento: vídeo y audio cuentan como uno.

## Protección
1. Los vídeos están en `videos/<tale_id>/<idioma>/<versión>.mp4`, sin acceso público. Las reglas de Storage ya bloquean esa carpeta. Cada documento de `tales` guarda su `video_path`; un idioma nuevo no necesita cambios en la app.
2. La app llama a `getVideoUrl({ taleDocId, customerId })`. App Check es obligatorio **solo en esta función**. No se activa en Firestore, Storage ni las demás, para no romper las versiones instaladas ni el panel.
3. Si el cuento es premium, la función pregunta a RevenueCat si `customerId` tiene la suscripción activa. Si RevenueCat no responde, no entrega el enlace y permite reintentar.
4. El enlace dura una hora. Ni el enlace ni `customerId` se escriben en el registro.

**Límites conocidos:** no impide grabar la pantalla; un enlace se puede compartir hasta que caduca; alguien que conozca el `customerId` de un suscriptor y use la app auténtica podría hacerse pasar por él (la app no tiene cuentas). Los audios siguen siendo públicos.

## Opciones
- A. Enlaces públicos: más sencillo, pero cualquiera con el enlace ve el vídeo.
- **B. Enlaces temporales (elegida).**
- C. DRM: más caro y complejo de lo necesario.

## Fuera de alcance
Descargas, estadísticas, subtítulos, recordar la posición o la velocidad, cambiar la protección de los audios y activar App Check en otros servicios.

## Antes de publicar
Juan debe aprobar por separado: el permiso para firmar enlaces, App Check, la clave de RevenueCat, el despliegue de `getVideoUrl`, la subida de vídeos y su coste, la política de privacidad revisada (App Check y RevenueCat) y cada envío a las tiendas.
