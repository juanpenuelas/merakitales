# App con vídeos

**Estado:** aprobado por Juan el 2026-12-01. Ese mismo día cambió los enlaces temporales por enlaces públicos para esta versión.

## Por qué
La suscripción debe ofrecer los cuentos en vídeo, además del audio y el texto.

## Qué verá el usuario
- Si el cuento tiene vídeo, puede elegir **Vídeo** (por defecto) o **Audio**. El texto sigue debajo. Solo hay un reproductor en pantalla, así que al cambiar se para el otro y se empieza desde el principio.
- El vídeo tiene pausa, barra de avance y pantalla completa en horizontal. Empieza a cargarse al pulsar Reproducir, no al abrir el cuento.
- Vídeo y audio: 1×, 1,25×, 1,5×, 1,75× y 2×. Cada cuento empieza a 1×.
- Sin vídeo, el cuento queda como ahora, con velocidades en el audio.
- Si el vídeo falla, se muestra un mensaje con **Reintentar**. El audio sigue disponible.
- Un premium sin suscripción muestra lo mismo que ahora, sin vídeo ni audio.
- El límite de 7 se sigue contando al abrir el cuento: vídeo y audio cuentan como uno.

## Datos
Cada documento de `tales` guarda su `video_url`, igual que `audio_url`. Un idioma nuevo no necesita cambios en la app. Los vídeos son públicos y se guardan en `tales/<tale_id>/video_<idioma>_<versión>.mp4`; cada versión tiene una ruta nueva.

## Opciones
- **A. Enlaces públicos (elegida para esta versión):** textos y audios premium ya son públicos; proteger solo los vídeos complica la app y deja lo demás abierto.
- B. Enlaces temporales con App Check y comprobación en RevenueCat: aplazada.
- C. DRM: más caro y complejo de lo necesario.

**Riesgos aceptados:** quien tenga conocimientos técnicos puede encontrar y descargar los vídeos; cada descarga se paga; hacer privados los archivos más adelante dejaría sin vídeo a las versiones antiguas. Retomar B, para textos, audios y vídeos a la vez, si hay descargas o gastos raros, si copian los vídeos o si la app crece mucho.

## Fuera de alcance
Protección de los archivos, descargas, estadísticas, subtítulos y recordar la posición o la velocidad.

## Antes de publicar
Juan debe aprobar por separado la subida de los primeros vídeos (con los precios confirmados), la del resto, cada versión nueva, también las de prueba, y la política de privacidad. Se le recomienda crear antes una alerta de gasto, que avisa pero no lo detiene.
