# Rotación semanal de cuentos gratuitos

**Estado:** aprobado por Juan el 2026-12-01.

## Por qué
Los cuentos gratuitos deben cambiar cada semana sin que nadie tenga que acordarse de hacerlo.

## Reglas
- Cada lunes a las 6:00, hora de España, sale un cuento gratuito (vuelve a premium) y entra uno premium.
- **Sale** el que lleva más tiempo gratis. Con la misma fecha, el de número más bajo.
- **Entra** el premium que más espera: desde que dejó de ser gratis o, si nunca lo fue, desde que se publicó. Un cuento recién publicado se pone al final.
- El cambio se hace en todos los idiomas a la vez o no se hace. El que entra debe existir, como mínimo, en los mismos idiomas que el que sale.
- Siempre hay cinco cuentos gratis. No se rota dos veces la misma semana.
- No envía notificaciones ni cambia el ID, la categoría, los textos, el audio o las fechas de publicación.

## Opciones
1. **Función programada (elegida):** se ocupa sola y los cuentos nuevos entran en el orden.
2. A mano cada lunes: depende de que alguien se acuerde.
3. Lista fija de cuentos: hay que actualizarla con cada cuento nuevo.

## Datos
Un campo nuevo en `tales`, `free_changed_at`: la fecha del último cambio entre gratis y premium. Si falta, se usa `created_at`. No hace falta preparar los datos: por fecha de publicación, los cinco gratuitos actuales ya salen en el orden aprobado (43, 47, 54, 65 y 70).

## Si algo no cuadra
Si no hay exactamente cinco gratis, un cuento tiene distinto estado según el idioma o ningún premium puede entrar, la función **no cambia nada y da un error**, que queda en el registro. No intenta adivinar la solución. La programación la reintenta hasta tres veces; el control semanal evita una segunda rotación.

## Fuera de alcance
App, panel, reglas de Firestore, notificaciones y el límite de 7 cuentos.

## Despliegue
Solo la función nueva. Antes, enseñar a Juan el orden de las primeras semanas y pedirle permiso.
