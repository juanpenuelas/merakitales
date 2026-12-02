# Diseño: reproducción continua (versión 1.4)

## Para qué
Que una familia o una consulta pueda poner los cuentos en vídeo uno detrás de otro, sin tocar nada, durante un tiempo fijado de antemano. Es una ventaja **solo para suscriptores** y uno de los motivos para pagar.

Juan decidió el 2026-12-02:
- **A + B:** un botón en la pantalla principal (todos los cuentos) y otro en cada sección (solo los de esa sección).
- **Duración:** 30 min, 1 h o 2 h. **No hay opción de no parar.**
- **No se guardan los vídeos en el móvil** por ahora. Los 37 cuentos de un idioma duran unas 2 horas.

## Objetivos, no objetivos y lo que lo haría fracasar
- **Sí:** empezar con dos toques; que no se repita un cuento hasta haber visto todos; que pare solo a la hora elegida; que un vídeo que falla no deje la pantalla en negro.
- **No (para más adelante):** listas creadas por los padres, «al terminar un cuento, empieza otro» (opción C), guardar vídeos en el móvil, televisores, cambiar la velocidad en este modo.
- **Fracaso aunque funcione:** que siga reproduciendo después del tiempo elegido; que un niño pueda saltarse el límite; que gaste datos con la app en segundo plano; que la pantalla se apague a mitad de un cuento.

## Cómo se usa

```text
┌─ Pantalla principal ───────────┐   ┌─ ¿Cuánto tiempo? ───────────┐
│ ☰ Abuela Meraki                │   │                             │
│ ┌────────────────────────────┐ │   │  ( 30 min ) (•1 hora) ( 2 h )│
│ │ ▶ Ver cuentos seguidos     │ │ → │                             │
│ │   Hasta 2 horas, sin tocar │ │   │        ▶ Empezar            │
│ └────────────────────────────┘ │   └─────────────────────────────┘
│ ✨ Novedades        Ver más     │
│ [portada] [portada] …          │   Sección (p. ej. Animales):
└────────────────────────────────┘   cabecera + «▶ Ver seguidos»
```

1. **Botón A**, en la pantalla principal, debajo de la barra verde: todos los cuentos **con vídeo** del idioma de la app.
2. **Botón B**, en la cabecera de cada sección (categorías, Novedades y Gratis, que usan la misma página): solo los cuentos con vídeo de esa sección. Se oculta si la sección tiene menos de 2 cuentos con vídeo.
3. Al pulsarlo se abre una hoja con **30 min, 1 h y 2 h**. Viene marcada la última opción usada; la primera vez, **1 h**. Se guarda en el móvil con `shared_preferences`, que ya está instalado.
4. **Quien no es suscriptor** ve los dos botones con una corona 👑. Al pulsarlos va a la misma página de suscripción que la tarjeta «Hazte Premium». No se abre la hoja de tiempo.

## El reproductor
- **Pantalla completa en horizontal**, porque los vídeos son 16:9. Al salir, la app vuelve a vertical, como ya hace la pantalla completa actual.
- **Pantalla siempre encendida** mientras suena, con el canal `keepOn` que ya existe.
- **Controles:** al tocar la pantalla aparecen el título del cuento y los botones de pausa, anterior, siguiente y salir. Se esconden solos a los 3 s, como en la pantalla completa actual.
- **Orden:** aleatorio, sin repetir ninguno hasta haberlos visto todos. Después se vuelve a barajar, sin que el primero de la nueva vuelta sea el último de la anterior. Si una sección tiene 2 cuentos, se alternan.
- **«Anterior»** vuelve al cuento anterior de la sesión. Si es el primero, empieza el actual desde el principio.
- **Sin esperas:** cuando al cuento actual le quedan 30 s, se prepara el siguiente. Solo hay 2 vídeos cargados a la vez.

## El tiempo
- **Solo cuenta el tiempo de reproducción.** Si se pausa o la app pasa a segundo plano, el reloj se para.
- **Al llegar al límite, termina el cuento que está sonando** y no empieza otro. Aparece una pantalla final: «¡Hasta la próxima!» con el botón **Salir**. Si alguien pulsa «siguiente» con el tiempo ya cumplido, también va a esa pantalla.
- **El límite no se puede alargar desde el reproductor.** Para otra sesión hay que salir y volver a pulsar el botón, lo que hace un adulto.

## Fallos y conexión
- Si un vídeo no carga o se queda parado 20 s (el mismo margen que ya usa la app), **pasa al siguiente**.
- **Si fallan 3 seguidos, se para** y aparece «No se pudieron cargar los cuentos» con **Reintentar** y **Salir**.
- **En segundo plano se pausa** y no se descarga nada. Al volver, queda en pausa hasta que alguien pulse ▶.
- Sin analítica.

## Cómo se construye (decisiones mías, que puedes corregir)
- **Una página nueva**, `ContinuousPlayerPage`, que recibe la lista de cuentos y el límite de tiempo. **No se toca `TaleVideoPlayer`**, que funciona y está probado. Se reutilizan su forma de crear el controlador, el canal `keepOn` y el bloqueo de orientación.
- **Dos piezas pequeñas sin pantalla**, fáciles de probar: el orden (`PlayQueue`) y el reloj de sesión (`PlaySession`).
- La lista sale de los cuentos que la pantalla principal ya tiene cargados, filtrando los que tienen `video_url`. **No hay consultas nuevas a Firestore.**
- **Sin dependencias nuevas.**

## Pruebas
- `PlayQueue`: no repite hasta agotar la lista; al volver a barajar, no repite el último; con 2 cuentos los alterna; «anterior» funciona.
- `PlaySession`: el tiempo solo avanza mientras suena; al llegar al límite, el cuento actual termina y no empieza otro.
- Reproductor, con un controlador falso como en `tale_video_player_test.dart`: un vídeo que falla pasa al siguiente; 3 fallos seguidos muestran **Reintentar**.
- Botones: quien no es suscriptor va a la página de suscripción; la sección con 1 cuento con vídeo no muestra el botón.
- A mano, en un móvil: una sesión de 30 min completa, con la app en segundo plano a mitad.

## Lo que queda al programador
Estilos, textos exactos en inglés, animaciones y el diseño concreto de la hoja de tiempo, siguiendo el estilo actual de la app (`useMaterial3: false`, verde `#2D5A3D`).
