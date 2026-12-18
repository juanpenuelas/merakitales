# Diseño: «¿Tienes un código?» y prueba gratis en la pantalla de pago

Aprobado por Juan el 2026-12-02 («sí al diseño, adelante»).

## Para qué
Una sola campaña en redes con un solo código, `ABUELA` (1 mes gratis, plan mensual), que funcione igual en iPhone y Android escribiéndolo en la propia app.

## Cómo
- En la pantalla de pago, debajo de «Obtener Premium», hay un botón **«¿Tienes un código?»** que pasa antes por la pregunta para adultos.
- **iPhone:** abre la ventana de Apple para canjear códigos (`presentCodeRedemptionSheet`). Apple comprueba el código, que es un código personalizado de la oferta «Un mes gratis».
- **Android:** la app pide el código y lo compara con el documento de Firestore `config/codigo_invitacion` (campos `codigo` y `oferta`). Si coincide, compra la oferta oculta de Google `oferta` del plan mensual. Esa oferta es «determinada por el desarrollador» y lleva la etiqueta `rc-ignore-offer`, para que RevenueCat no la elija por su cuenta. Si no coincide, muestra «Este código no es válido.».
- Para cambiar de código en Android no hace falta sacar otra versión: basta con editar el documento.
- **Prueba gratis:** si la tienda ofrece prueba a este usuario, se muestra «N días gratis, después PRECIO» y el texto legal la explica. En iPhone solo se muestra a quien es apto (`checkTrialOrIntroductoryPriceEligibility`); Google ya solo devuelve las ofertas para las que el usuario es apto.

## Límites conocidos
En Android, Google no cuenta los usos de la oferta oculta: quien conozca el código podrá usarlo, una vez por cuenta.
