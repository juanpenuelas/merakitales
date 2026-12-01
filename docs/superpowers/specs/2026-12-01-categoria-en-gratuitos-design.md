# Categoría también en los cuentos gratuitos

**Estado:** aprobado por Juan el 2026-12-01. Sustituye la decisión del 2026-07-28 («solo los premium llevan categoría»).

## Por qué
La categoría dice de qué va un cuento, no si es de pago. Si los gratuitos rotan, un cuento debe conservar su categoría al pasar de gratis a premium y al revés.

## Objetivos
- El admin muestra siempre el selector de categoría, en borradores y en publicados.
- Cambiar «Premium» no borra la categoría (ya funciona así).
- En la app, un gratuito con categoría sale en «Cuentos gratis» **y** en su categoría, sin candado (ya funciona así).

## Fuera de alcance
- App móvil, Cloud Functions y reglas de Firestore: ya lo admiten, no se tocan.
- La rotación semanal, las notificaciones y los 30 gratuitos antiguos.
- La categoría sigue siendo opcional. «Sin categoría» sigue disponible.

## Opciones
1. **Mostrar siempre el selector (elegida):** se quitan dos condiciones de la interfaz.
2. Asignar categorías solo desde Firebase: Juan dependería de otra persona para cada cambio.
3. Sacar de «Cuentos gratis» los que tengan categoría: sería más difícil encontrar los gratuitos.

## Cambios
- `lib/admin/drafts/draft_workspace_page.dart`: quitar la condición `isPremiumTale` del selector.
- `lib/admin/published/published_list_page.dart`: lo mismo en la lista de publicados.
- Pruebas: un gratuito con categoría sale en las dos estanterías, para usuarios gratuitos y premium; y cambiar «Premium» conserva la categoría.

## Despliegue
Solo el admin (Hosting). Preguntar a Juan antes de desplegar.
