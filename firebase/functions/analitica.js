// Lee la analítica anónima de la app (colección `eventos`, escrita por
// lib/services/analytics_service.dart).
//
// Uso:  cd firebase/functions && node analitica.js [días=14]
// Credenciales: las de `gcloud auth application-default login` (ADC) o
// GOOGLE_APPLICATION_CREDENTIALS con una cuenta de servicio. Nada en el repo.
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, Timestamp } = require('firebase-admin/firestore');

initializeApp({ projectId: 'merakitales-5rltbl' });
const dias = Number(process.argv[2]) || 14;
const diaDe = (fecha) =>
  fecha.toLocaleDateString('sv-SE', { timeZone: 'Europe/Madrid' }); // AAAA-MM-DD
const restaDias = (dia, n) =>
  new Date(Date.parse(dia + 'T12:00:00Z') - n * 864e5).toISOString().slice(0, 10);
const pct = (a, b) => (b ? ((100 * a) / b).toFixed(1) + ' %' : '-');

async function main() {
  // ponytail: lee todos los documentos del periodo; con mucho volumen,
  // pasar a consultas count() por evento y día.
  const desde = Timestamp.fromMillis(Date.now() - dias * 864e5);
  const snap = await getFirestore().collection('eventos').where('t', '>=', desde).get();
  const ev = snap.docs.map((d) => d.data()).filter((e) => e.t);
  ev.forEach((e) => (e.dia = diaDe(e.t.toDate())));
  const cuenta = (filtro) => ev.filter(filtro).length;
  const de = (n) => cuenta((e) => e.n === n);
  console.log(`${ev.length} eventos en los últimos ${dias} días (hora de Madrid)\n`);

  console.log('Eventos por día');
  const nombres = [...new Set(ev.map((e) => e.n))].sort();
  const porDia = {};
  for (const e of ev) {
    porDia[e.dia] ??= Object.fromEntries(nombres.map((n) => [n, 0]));
    porDia[e.dia][e.n]++;
  }
  console.table(Object.fromEntries(Object.entries(porDia).sort()));

  console.log('Embudo (eventos, no personas; % sobre el paso anterior)');
  const pasos = ['app_open', 'tale_open', 'paywall_view', 'purchase_start', 'purchase_ok'];
  console.table(pasos.map((n, i) => ({
    paso: n, eventos: de(n), '% anterior': i ? pct(de(n), de(pasos[i - 1])) : '',
  })));

  console.log('Detalle');
  const reparto = (n, clave) => {
    const r = {};
    for (const e of ev.filter((e) => e.n === n)) r[clave(e)] = (r[clave(e)] || 0) + 1;
    return JSON.stringify(r);
  };
  const porCampo = (n, campo) => reparto(n, (e) => String(e.x?.[campo] ?? '-'));
  console.table({
    'paywall_view por origen': porCampo('paywall_view', 'src'),
    'purchase_ok por plan': porCampo('purchase_ok', 'plan'),
    'purchase_fail cancelada': porCampo('purchase_fail', 'cancel'),
    'tale_open premium (pt)': porCampo('tale_open', 'pt'),
    'tale_finish por medio': porCampo('tale_finish', 'media'),
    'limit_reached': String(de('limit_reached')),
    'video_play / audio_play': `${de('video_play')} / ${de('audio_play')}`,
    'plataforma (day_open)': reparto('day_open', (e) => e.p),
    'idioma (day_open)': reparto('day_open', (e) => e.l),
  });

  // day_open llega una vez por móvil y día activo. Día de instalación =
  // día del evento - d, así que cada fila es una cohorte de instalaciones.
  console.log('Retención por día de instalación (móviles activos el día N; % sobre el día 0)');
  const marcas = [0, 1, 2, 3, 7, 14, 30];
  const cohortes = {};
  for (const e of ev.filter((e) => e.n === 'day_open')) {
    const c = (cohortes[restaDias(e.dia, e.d)] ??= {});
    c[e.d] = (c[e.d] || 0) + 1;
  }
  const tabla = {};
  for (const [inst, c] of Object.entries(cohortes).sort()) {
    if (!c[0]) continue; // instalados antes del periodo
    tabla[inst] = Object.fromEntries(marcas.map((d) =>
      [`D${d}`, restaDias(diaDe(new Date()), d) < inst ? '' : d ? pct(c[d] || 0, c[0]) : c[0]]));
  }
  console.table(tabla);

  console.log('app_open por días desde la instalación (d)');
  const tramos = [[0, 0], [1, 1], [2, 3], [4, 7], [8, 14], [15, 30], [31, 1e9]];
  console.table(tramos.map(([a, b]) => ({
    d: b === a ? `${a}` : b > 1e6 ? `${a}+` : `${a}-${b}`,
    app_open: cuenta((e) => e.n === 'app_open' && e.d >= a && e.d <= b),
  })));
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
