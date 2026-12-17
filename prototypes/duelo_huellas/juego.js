// PRUEBA DESECHABLE de "Duelo de Huellas". No es parte del juego.
// Aquí están las reglas; index.html solo dibuja y recibe los toques.

const ANCHO = 360, ALTO = 520, CELDA = 8;
const COLUMNAS = ANCHO / CELDA, FILAS = Math.floor(ALTO / CELDA);
const DURACION = 40;      // segundos por partida
const VELOCIDAD = 200;    // de la pelota
const HUELLA = 11;        // radio que pinta
const RADIO_PELOTA = 9;
const RADIO_MASCOTA = 17;
const VENTAJA = 1.14;     // velocidad y huella de un rival fuerte: ~30% más pintura

const ESPECIES = {
  hamster: { nombre: 'Hámster', grito: 'Acelera y pinta más ancho' },
  conejo:  { nombre: 'Conejo',  grito: 'Salta a donde menos has pintado' },
  huron:   { nombre: 'Hurón',   grito: 'Túnel: sale del otro lado' },
  gato:    { nombre: 'Gato',    grito: 'Zarpazo a las pelotas rivales' },
};

const CANONES = [
  { x: 24, y: ALTO - 24 },          // tú
  { x: ANCHO - 24, y: ALTO - 24 },
  { x: 24, y: 24 },
  { x: ANCHO - 24, y: 24 },
];

const FRUTAS = {
  manzana: (x, y) =>
    Math.hypot(x - 138, y - 265) < 112 || Math.hypot(x - 222, y - 265) < 112,
  sandia: (x, y) => ((x - 180) / 152) ** 2 + ((y - 260) / 196) ** 2 < 1,
  fresa: (x, y) =>
    y < 215
      ? ((x - 180) / 150) ** 2 + ((y - 215) / 105) ** 2 < 1
      : Math.abs(x - 180) < 150 * (1 - ((y - 215) / 230) ** 1.6) && y < 445,
};

function crearPartida({ rivalesFuertes = false, azar = Math.random } = {}) {
  const nombres = Object.keys(FRUTAS);
  const fruta = nombres[Math.floor(azar() * nombres.length)];
  const celdas = new Int8Array(COLUMNAS * FILAS).fill(-2); // -2: fuera de la fruta
  let pintables = 0;
  for (let f = 0; f < FILAS; f++) {
    for (let c = 0; c < COLUMNAS; c++) {
      if (FRUTAS[fruta]((c + .5) * CELDA, (f + .5) * CELDA)) {
        celdas[f * COLUMNAS + c] = -1; // sin dueño
        pintables++;
      }
    }
  }
  const rocas = [];
  while (rocas.length < 4) {
    const roca = { x: 60 + azar() * 240, y: 90 + azar() * 340, r: 12 + azar() * 6 };
    if (rocas.every(o => Math.hypot(o.x - roca.x, o.y - roca.y) > 80)) rocas.push(roca);
  }
  const partida = {
    fruta, celdas, pintables, rocas, azar, tiempo: 0, corriendo: false, avisos: [],
    jugadores: CANONES.map((canon, i) => ({
      canon,
      fuerza: i > 0 && rivalesFuertes ? VENTAJA : 1,
      mascotas: [],
      angulo: Math.atan2(ALTO / 2 - canon.y, ANCHO / 2 - canon.x),
      pelota: null,
      grito: false,
      gritaEn: i === 0 ? null : 6 + azar() * 28,
    })),
  };
  // Los rivales preparan en secreto.
  for (let i = 1; i < 4; i++) {
    const especies = Object.keys(ESPECIES);
    while (partida.jugadores[i].mascotas.length < 3) {
      ponerMascota(partida, i, especies[Math.floor(azar() * 4)],
        40 + azar() * 280, 60 + azar() * 400);
    }
    partida.jugadores[i].angulo += (azar() - .5) * .9;
  }
  return partida;
}

function ponerMascota(partida, jugador, especie, x, y) {
  const libre =
    x > 20 && x < ANCHO - 20 && y > 20 && y < ALTO - 20 &&
    CANONES.every(c => Math.hypot(c.x - x, c.y - y) > 55) &&
    partida.rocas.every(r => Math.hypot(r.x - x, r.y - y) > r.r + RADIO_MASCOTA) &&
    // Las mías no se enciman entre sí; los rivales además esquivan las de todos
    // (yo no puedo, porque las suyas son secretas hasta disparar).
    (jugador === 0 ? partida.jugadores[0].mascotas : partida.jugadores.flatMap(j => j.mascotas))
      .every(m => Math.hypot(m.x - x, m.y - y) > RADIO_MASCOTA * 2);
  if (!libre || partida.jugadores[jugador].mascotas.length >= 3) return false;
  partida.jugadores[jugador].mascotas.push({ especie, x, y, pausa: 0, feliz: 0 });
  return true;
}

function disparar(partida) {
  partida.corriendo = true;
  for (const j of partida.jugadores) {
    j.pelota = {
      x: j.canon.x, y: j.canon.y,
      dx: Math.cos(j.angulo), dy: Math.sin(j.angulo),
      turbo: 0, seca: 0,
    };
  }
}

function pintar(partida, dueno, x, y, radio) {
  const c0 = Math.max(0, Math.floor((x - radio) / CELDA));
  const c1 = Math.min(COLUMNAS - 1, Math.floor((x + radio) / CELDA));
  const f0 = Math.max(0, Math.floor((y - radio) / CELDA));
  const f1 = Math.min(FILAS - 1, Math.floor((y + radio) / CELDA));
  for (let f = f0; f <= f1; f++) {
    for (let c = c0; c <= c1; c++) {
      const i = f * COLUMNAS + c;
      if (partida.celdas[i] !== -2 &&
          Math.hypot((c + .5) * CELDA - x, (f + .5) * CELDA - y) <= radio) {
        partida.celdas[i] = dueno;
      }
    }
  }
}

function puntos(partida) {
  const cuenta = [0, 0, 0, 0];
  for (const dueno of partida.celdas) if (dueno >= 0) cuenta[dueno]++;
  return cuenta.map(n => n / partida.pintables);
}

// Rebota contra un círculo fijo; devuelve si hubo choque.
function rebotar(p, x, y, radio) {
  const dx = p.x - x, dy = p.y - y, d = Math.hypot(dx, dy) || 1;
  if (d >= radio + RADIO_PELOTA) return false;
  const nx = dx / d, ny = dy / d;
  const hacia = p.dx * nx + p.dy * ny;
  if (hacia < 0) { p.dx -= 2 * hacia * nx; p.dy -= 2 * hacia * ny; }
  p.x = x + nx * (radio + RADIO_PELOTA);
  p.y = y + ny * (radio + RADIO_PELOTA);
  return true;
}

function girar(p, angulo) {
  const a = Math.atan2(p.dy, p.dx) + angulo;
  p.dx = Math.cos(a);
  p.dy = Math.sin(a);
}

function gritar(partida, jugador, indice) {
  const j = partida.jugadores[jugador];
  const m = j.mascotas[indice];
  if (!partida.corriendo || j.grito || !m) return false;
  j.grito = true;
  m.feliz = 1.2;
  const p = j.pelota;
  p.seca = 0;
  if (m.especie === 'hamster') {
    p.turbo = 6;
  } else if (m.especie === 'conejo') {
    let mejor = null, menos = Infinity;
    for (let n = 0; n < 60; n++) {
      const x = 40 + partida.azar() * 280, y = 60 + partida.azar() * 400;
      let mias = 0, total = 0;
      for (let ox = -32; ox <= 32; ox += CELDA) {
        for (let oy = -32; oy <= 32; oy += CELDA) {
          const i = Math.floor((y + oy) / CELDA) * COLUMNAS + Math.floor((x + ox) / CELDA);
          if (partida.celdas[i] === -2) continue;
          total++;
          if (partida.celdas[i] === jugador) mias++;
        }
      }
      if (total > 40 && mias / total < menos) { menos = mias / total; mejor = { x, y }; }
    }
    if (mejor) { p.x = mejor.x; p.y = mejor.y; }
    pintar(partida, jugador, p.x, p.y, 30);
    p.turbo = 3;
  } else if (m.especie === 'huron') {
    pintar(partida, jugador, p.x, p.y, 34);
    p.x = ANCHO - p.x;
    p.y = ALTO - p.y;
    pintar(partida, jugador, p.x, p.y, 34);
    p.turbo = 3;
  } else {
    partida.jugadores.forEach((otro, i) => {
      if (i === jugador) return;
      otro.pelota.seca = 3.8;
      girar(otro.pelota, 1.5 + partida.azar() * 3);
    });
  }
  partida.avisos.push({ x: m.x, y: m.y, jugador, texto: ESPECIES[m.especie].nombre + '!', t: 1.2 });
  return true;
}

function avanzar(partida, dt) {
  if (!partida.corriendo) return;
  partida.tiempo += dt;
  if (partida.tiempo >= DURACION) { partida.corriendo = false; return; }
  for (const a of partida.avisos) a.t -= dt;
  partida.avisos = partida.avisos.filter(a => a.t > 0);

  partida.jugadores.forEach((j, i) => {
    if (i > 0 && !j.grito && partida.tiempo >= j.gritaEn) {
      gritar(partida, i, Math.floor(partida.azar() * j.mascotas.length));
    }
    for (const m of j.mascotas) {
      m.pausa = Math.max(0, m.pausa - dt);
      m.feliz = Math.max(0, m.feliz - dt);
    }
  });

  const PASOS = 4, paso = dt / PASOS;
  for (let s = 0; s < PASOS; s++) {
    partida.jugadores.forEach((j, i) => {
      const p = j.pelota;
      const v = VELOCIDAD * j.fuerza * (p.turbo > 0 ? 1.55 : 1);
      p.x += p.dx * v * paso;
      p.y += p.dy * v * paso;
      p.turbo = Math.max(0, p.turbo - paso);
      p.seca = Math.max(0, p.seca - paso);

      let pared = false;
      if (p.x < RADIO_PELOTA) { p.x = RADIO_PELOTA; p.dx = Math.abs(p.dx); pared = true; }
      if (p.x > ANCHO - RADIO_PELOTA) { p.x = ANCHO - RADIO_PELOTA; p.dx = -Math.abs(p.dx); pared = true; }
      if (p.y < RADIO_PELOTA) { p.y = RADIO_PELOTA; p.dy = Math.abs(p.dy); pared = true; }
      if (p.y > ALTO - RADIO_PELOTA) { p.y = ALTO - RADIO_PELOTA; p.dy = -Math.abs(p.dy); pared = true; }
      // Un poco de azar para que no se quede dando la misma vuelta.
      if (pared) girar(p, (partida.azar() - .5) * .25);

      for (const r of partida.rocas) rebotar(p, r.x, r.y, r.r);

      partida.jugadores.forEach((duenoMascota, d) => {
        for (const m of duenoMascota.mascotas) {
          if (!rebotar(p, m.x, m.y, RADIO_MASCOTA) || m.pausa > 0) continue;
          m.pausa = .8;
          if (d === i) p.turbo = Math.max(p.turbo, 1.5);
          else p.seca = Math.max(p.seca, m.especie === 'gato' ? 1.6 : 1);
        }
      });

      for (let k = i + 1; k < 4; k++) {
        const q = partida.jugadores[k].pelota;
        const dx = q.x - p.x, dy = q.y - p.y, dist = Math.hypot(dx, dy);
        if (dist === 0 || dist >= RADIO_PELOTA * 2) continue;
        const nx = dx / dist, ny = dy / dist;
        const cambio = (p.dx - q.dx) * nx + (p.dy - q.dy) * ny;
        if (cambio <= 0) continue;
        p.dx -= cambio * nx; p.dy -= cambio * ny;
        q.dx += cambio * nx; q.dy += cambio * ny;
        for (const b of [p, q]) {
          const largo = Math.hypot(b.dx, b.dy) || 1;
          b.dx /= largo; b.dy /= largo;
        }
      }

      if (p.seca <= 0) {
        pintar(partida, i, p.x, p.y, HUELLA * j.fuerza + (p.turbo > 0 ? 6 : 0));
      }
    });
  }
}

if (typeof module !== 'undefined') {
  module.exports = { crearPartida, ponerMascota, disparar, avanzar, gritar, puntos, ESPECIES, DURACION };
}
