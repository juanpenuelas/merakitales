# Diseño: pantalla de pago con plan anual (versión 1.4)

## Para qué
El plan anual (29,99 €) ya está creado en Google Play, App Store y RevenueCat, pero la app solo enseña el mensual (`offerings.current.monthly`). Hay que ofrecer los dos y empujar hacia el anual, que sale **un 37 % más barato** que 12 meses.

## Cómo se ve

```text
┌─ Hazte Premium ─────────────────────────┐
│  ✦ Acceso a todos los cuentos           │
│  ♥ Apoya a Abuela Meraki                │
│                                         │
│ ┌─ (•) Anual ─────────── AHORRA 37 % ─┐ │
│ │  29,99 € / año                      │ │
│ │  Solo 2,50 € al mes                 │ │
│ └─────────────────────────────────────┘ │
│ ┌─ ( ) Mensual ───────────────────────┐ │
│ │  3,99 € / mes                       │ │
│ └─────────────────────────────────────┘ │
│                                         │
│        [   Obtener Premium   ]          │
│           Restaurar compras             │
│  Suscripción anual de renovación…       │
│  Términos · Privacidad                  │
└─────────────────────────────────────────┘
```

## Comportamiento
- **Dos tarjetas que se pueden elegir.** El **anual viene marcado**. El botón **Obtener Premium** compra el plan marcado.
- **Precios siempre de la tienda:** `priceString` de cada paquete. «Solo X al mes» usa `pricePerMonthString`, que ya calcula RevenueCat. **Nunca se inventa un precio**, como ya decía el código.
- **Etiqueta de ahorro:** `1 − precio anual / (12 × precio mensual)`, redondeado hacia abajo. Solo se muestra si los dos precios llegan de la tienda y el ahorro es de al menos un 5 %. Así sale bien en cualquier país y moneda.
- **El texto legal cambia con la elección:** «Suscripción anual… se renueva cada año» o el texto mensual actual. Apple exige que esté en la propia pantalla de compra.
- **Si la tienda no devuelve el anual**, se ve solo el mensual, exactamente como hoy.
- **Quien ya es Premium** sigue viendo «¡Ya eres miembro Premium!», sin cambios.
- Se mantienen el estilo actual (fondo oscuro morado), la puerta parental y el botón de restaurar.

## No entra en esta versión
- **Pasar de mensual a anual dentro de la app.** En iPhone se puede hacer desde los ajustes de Apple, porque los dos planes están en el mismo grupo. En Android habría que programar el cambio de plan; lo dejaría para cuando haya suscriptores que lo pidan.
- Pruebas gratis, códigos de descuento y cambio de colores.

## Pruebas
- Con los dos paquetes: el anual viene marcado, se ve «AHORRA 37 %» con 29,99 y 3,99, y comprar usa el paquete anual.
- Al elegir el mensual, comprar usa el mensual y el texto legal dice «cada mes».
- Sin paquete anual: solo se ve el mensual, como hoy.
- Con un ahorro menor del 5 %: no aparece la etiqueta.

## Fuera de la app (con tu permiso)
1. **App Store:** enviar `meraki_premium_anual` a revisión **junto con la 1.4**, con una captura de esta pantalla.
2. **Web:** actualizar las condiciones y la privacidad, que solo hablan del plan mensual, antes de publicar la 1.4.
