# Portadas ligeras y guardadas en el móvil

Estado: **pendiente de que Juan apruebe este documento**. Juan ya ha aprobado la idea (guardarlas en el móvil y hacerlas más ligeras).

## Por qué
Al cerrar la app del todo y volver a abrirla, las portadas se descargan otra vez. Pesan unos 988 KB cada una (PNG de 640 × 640). La app debe ir fluida y no pagar dos veces por la misma descarga. La primera carga puede tardar un poco más.

## Objetivos
- Al volver a abrir la app, las portadas ya vistas salen del móvil, también sin conexión si la lista de cuentos está disponible.
- Cada portada pesa unos 41 KB en WebP de 640 px y calidad 80 (media medida con las 37).
- Los cuentos nuevos se publican con portada ligera, incluidos los 70 borradores actuales.

## Fuera de este cambio
- No se guardan vídeos (irán con la reproducción continua), no se cambia el diseño visual y no se crean imágenes nuevas.
- El panel sigue usando los PNG en los borradores: solo lo usa Juan.

## Opciones
- **A. Guardarlas y hacerlas ligeras (elegida por Juan).** Arregla las descargas repetidas y la primera carga. Hay que cambiar la app, los datos y la publicación.
- **B. Solo guardarlas.** Es más sencillo, pero la primera carga seguiría ocupando hasta 35,7 MiB.
- **C. Incluirlas en la app.** Cada cuento nuevo obligaría a actualizar la app; descartada.

## Diseño (decisiones técnicas mías)
- **App:** `CachedNetworkImage`, que ya está instalado, sustituye a `Image.network` en `tale_cover_card.dart` y en las páginas de detalle de móvil y tableta, también en la imagen ampliada. Se mantiene el aspecto actual y el icono de error. No se añaden dependencias.
- **Publicar:** `publishDraft` crea el WebP a partir de `image_1024.png` y lo guarda como `tales/<id>/image_640_<hash>.webp`. El hash evita que se vea una portada antigua si se reutiliza un ID, y permite una caché de un año. Si la conversión falla, se publica con el PNG actual, como ahora. Sirve para la publicación manual y la programada. `publishScheduledTales` no indica memoria; pasa a 512 MiB, como `approveDraft`, porque también convertirá imágenes.
- **Retirar un cuento:** no cambia. El borrador conserva el enlace si no hay un PNG que mover. Al volver a publicar, se crea otra portada a partir de la grande. Si la grande no está en la carpeta del borrador, se conserva el enlace actual.
- **Las 37 actuales:** un programa local, que por defecto solo comprueba, crea los WebP. Con `--aplicar`, guarda antes una copia de los enlaces, sube los archivos con otro nombre y cambia `image_url_640px` en las 37 fichas y los 74 cuentos. Si algún documento ha cambiado, se detiene. **Los PNG no se borran.** ES y EN siguen usando la misma portada.
- **Antes de subir nada:** comparar PNG y WebP, enseñárselo a Juan y comprobar que los WebP se ven en la app de iOS y Android y en el panel. Si no convencen, se usa JPEG con calidad 82 (unos 64 KB).

## Pruebas
- Pruebas de la app: la tarjeta y el detalle usan la imagen guardada y muestran el icono si hay un error.
- Pruebas de Functions: se crea el WebP, y si falla se usa el PNG.
- Pruebas completas de Flutter y Functions. Se separan los 5 fallos anteriores de Functions.
- Simulador: cargar las portadas, cerrar la app y volver a abrirla sin que se descarguen otra vez.

## Permisos que hay que pedir a Juan
Subir las 37 portadas y cambiar los enlaces; desplegar `approveDraft` y `publishScheduledTales`; y crear o subir cualquier versión de prueba.
