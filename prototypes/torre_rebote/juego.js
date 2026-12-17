// PRUEBA DESECHABLE de la defensa tipo rogue. No es parte del juego.
// Aquí están las reglas; index.html solo dibuja y recibe los toques.

const ANCHO = 360, ALTO = 520;

// El camino de las mascotas, de la entrada a tu edificio.
const CAMINO = [
  [50, -20], [50, 100], [310, 100], [310, 245],
  [50, 245], [50, 390], [290, 390], [290, 478],
];
const ZONA_ANCHO = 96, ZONA_ALTO = 86;
const ZONAS = [[50, 100], [180, 100], [310, 172], [180, 245], [50, 318], [170, 390]]
  .map(([x, y]) => ({ x: x - ZONA_ANCHO / 2, y: y - ZONA_ALTO / 2 }));
const BOLAS_POR_ZONA = 2;

const FRUTAS = [
  { nombre: 'Cereza', color: '#e43d50' },
  { nombre: 'Limón', color: '#f2cc43' },
  { nombre: 'Arándano', color: '#5269b9' },
  { nombre: 'Uva', color: '#8a54b0' },
  { nombre: 'Mango', color: '#ffa53e' },
  { nombre: 'Manzana', color: '#76af3c' },
  { nombre: 'Sandía', color: '#e85e70' },
  { nombre: 'Pitahaya', color: '#d94c94' },
];

// vida y paso son multiplicadores sobre lo normal de la oleada.
const ENEMIGOS = {
  hamster: { nombre: 'Hámster', vida: .7, paso: 1.25, desde: 1 },
  conejo:  { nombre: 'Conejo',  vida: .9, paso: .95,  desde: 3 }, // da saltos
  huron:   { nombre: 'Hurón',   vida: 1.1, paso: 1.1, desde: 5 }, // no se congela
  gato:    { nombre: 'Gato',    vida: 1.9, paso: .8,  desde: 7 },
};

const COMPANERAS = {
  hamster: { nombre: 'Hámster', ventaja: 'Tus bolas van 15% más rápido' },
  conejo:  { nombre: 'Conejo',  ventaja: 'Eliges entre 4 mejoras en vez de 3' },
  huron:   { nombre: 'Hurón',   ventaja: '+30% de chispas al terminar' },
  gato:    { nombre: 'Gato',    ventaja: 'A veces golpeas el doble' },
};

const PERMANENTES = {
  parcelas: { nombre: 'Bolas de tus parcelas +1 nivel', costo: 25, sube: 1.6, tope: 30 },
  fuerza:   { nombre: 'Daño +10%',                      costo: 20, sube: 1.5, tope: 30 },
  vida:     { nombre: 'Una vida más',                   costo: 60, sube: 2,   tope: 3 },
  bola:     { nombre: 'Empiezas con otra bola',         costo: 90, sube: 2.2, tope: 3 },
};

const costoDe = (id, nivel) => Math.round(PERMANENTES[id].costo * PERMANENTES[id].sube ** nivel);

function crearCorrida({ permanentes = {}, companera = 'hamster', azar = Math.random } = {}) {
  const p = { parcelas: 0, fuerza: 0, vida: 0, bola: 0, ...permanentes };
  const corrida = {
    azar, companera, permanentes: p,
    vidas: 3 + p.vida, oleada: 0, vencidas: 0, jefes: 0,
    fase: 'preparar', // preparar | oleada | elegir | fin
    bolas: [], enemigos: [], porSalir: [], cartas: [], golpes: [],
    turbo: 1, tamano: 1, poder: 1, reloj: 0, siguienteId: 1,
  };
  for (let i = 0; i < 3 + p.bola; i++) nuevaBola(corrida, i, 1 + p.parcelas);
  return corrida;
}

function enZona(corrida, zona) {
  return corrida.bolas.filter(b => b.zona === zona);
}

function nuevaBola(corrida, fruta, nivel) {
  // Cae en la primera zona con lugar; el jugador la puede mover.
  const orden = [1, 3, 0, 2, 4, 5];
  const zona = orden.find(z => !enZona(corrida, z).length)
    ?? orden.find(z => enZona(corrida, z).length < BOLAS_POR_ZONA);
  if (zona === undefined) return null;
  const bola = {
    id: corrida.siguienteId++, fruta: fruta % FRUTAS.length, nivel,
    gemela: false, hielo: false, fuego: false, zona: null,
    x: 0, y: 0, dx: 0, dy: 0, tocados: new Map(),
  };
  corrida.bolas.push(bola);
  mover(corrida, bola.id, zona);
  return bola;
}

function mover(corrida, id, zona) {
  const bola = corrida.bolas.find(b => b.id === id);
  if (!bola || corrida.fase === 'oleada' || corrida.fase === 'fin') return false;
  if (bola.zona === zona) return true;
  if (enZona(corrida, zona).length >= BOLAS_POR_ZONA) return false;
  bola.zona = zona;
  const z = ZONAS[zona], a = corrida.azar() * Math.PI * 2;
  bola.x = z.x + 20 + corrida.azar() * (ZONA_ANCHO - 40);
  bola.y = z.y + 20 + corrida.azar() * (ZONA_ALTO - 40);
  bola.dx = Math.cos(a);
  bola.dy = Math.sin(a);
  return true;
}

const radioBola = (corrida, b) => Math.min(18, 9 + b.nivel * .5) * corrida.tamano;
const danoBola = (corrida, b) =>
  7 * (1 + .55 * (b.nivel - 1)) * (1 + .1 * corrida.permanentes.fuerza) * corrida.poder;
const pasoBola = corrida =>
  150 * corrida.turbo * (corrida.companera === 'hamster' ? 1.15 : 1);

const vidaDeOleada = n => 19 * 1.21 ** (n - 1);

function iniciarOleada(corrida) {
  if (corrida.fase !== 'preparar') return;
  const n = ++corrida.oleada;
  const especies = Object.keys(ENEMIGOS).filter(e => ENEMIGOS[e].desde <= n);
  const lista = [];
  const cuantos = Math.min(22, 5 + Math.floor(n * .8));
  for (let i = 0; i < cuantos; i++) {
    lista.push({ especie: especies[Math.floor(corrida.azar() * especies.length)], jefe: false });
  }
  if (n % 10 === 0) {
    lista.push({ especie: ['gato', 'conejo', 'huron', 'hamster'][(n / 10 - 1) % 4], jefe: true });
  }
  corrida.porSalir = lista.map((e, i) => ({ ...e, espera: i === 0 ? 0 : .75 }));
  corrida.fase = 'oleada';
}

function posicion(recorrido) {
  let resto = recorrido;
  for (let i = 1; i < CAMINO.length; i++) {
    const [ax, ay] = CAMINO[i - 1], [bx, by] = CAMINO[i];
    const largo = Math.abs(bx - ax) + Math.abs(by - ay); // tramos rectos
    if (resto <= largo) {
      const t = resto / largo;
      return { x: ax + (bx - ax) * t, y: ay + (by - ay) * t, izquierda: bx < ax };
    }
    resto -= largo;
  }
  return null; // llegó al edificio
}

function sacar(corrida, { especie, jefe }) {
  const datos = ENEMIGOS[especie];
  const vida = vidaDeOleada(corrida.oleada) * datos.vida * (jefe ? 7 : 1);
  corrida.enemigos.push({
    id: corrida.siguienteId++, especie, jefe, vida, vidaMax: vida,
    paso: 34 * datos.paso * (jefe ? .55 : 1), radio: jefe ? 25 : 13,
    recorrido: 0, lento: 0, quemado: 0, quemadura: 0, salto: 2.5, herido: 0,
    ...posicion(0),
  });
}

function herir(corrida, e, dano, color) {
  e.vida -= dano;
  e.herido = .12;
  corrida.golpes.push({ x: e.x, y: e.y - e.radio, texto: Math.round(dano), color, t: .5 });
}

function avanzar(corrida, dt) {
  if (corrida.fase !== 'oleada') return;
  corrida.reloj += dt;
  for (const g of corrida.golpes) g.t -= dt;
  corrida.golpes = corrida.golpes.filter(g => g.t > 0).slice(-30);

  if (corrida.porSalir.length) {
    corrida.porSalir[0].espera -= dt;
    if (corrida.porSalir[0].espera <= 0) sacar(corrida, corrida.porSalir.shift());
  }

  for (const e of corrida.enemigos) {
    e.lento = Math.max(0, e.lento - dt);
    e.herido = Math.max(0, e.herido - dt);
    if (e.quemado > 0) { e.quemado -= dt; e.vida -= e.quemadura * dt; }
    let avance = e.paso * (e.lento > 0 ? .55 : 1) * dt;
    if (e.especie === 'conejo' && (e.salto -= dt) <= 0) { e.salto = 3; avance += 34; }
    e.recorrido += avance;
    const p = posicion(e.recorrido);
    if (p) Object.assign(e, p);
    else { e.llego = true; corrida.vidas -= e.jefe ? 2 : 1; }
  }

  const PASOS = 3, paso = dt / PASOS;
  for (let s = 0; s < PASOS; s++) {
    for (const b of corrida.bolas) {
      const z = ZONAS[b.zona], r = radioBola(corrida, b), v = pasoBola(corrida);
      b.x += b.dx * v * paso;
      b.y += b.dy * v * paso;
      if (b.x < z.x + r) { b.x = z.x + r; b.dx = Math.abs(b.dx); }
      if (b.x > z.x + ZONA_ANCHO - r) { b.x = z.x + ZONA_ANCHO - r; b.dx = -Math.abs(b.dx); }
      if (b.y < z.y + r) { b.y = z.y + r; b.dy = Math.abs(b.dy); }
      if (b.y > z.y + ZONA_ALTO - r) { b.y = z.y + ZONA_ALTO - r; b.dy = -Math.abs(b.dy); }

      for (const e of corrida.enemigos) {
        if (e.llego || e.vida <= 0) continue;
        const dx = b.x - e.x, dy = b.y - e.y, d = Math.hypot(dx, dy) || 1;
        if (d >= r + e.radio) continue;
        // Rebota en la mascota.
        const nx = dx / d, ny = dy / d, hacia = b.dx * nx + b.dy * ny;
        if (hacia < 0) { b.dx -= 2 * hacia * nx; b.dy -= 2 * hacia * ny; }
        if ((b.tocados.get(e.id) ?? -1) > corrida.reloj) continue;
        b.tocados.set(e.id, corrida.reloj + .35);
        let dano = danoBola(corrida, b) * (b.gemela ? 1.6 : 1);
        if (corrida.companera === 'gato' && corrida.azar() < .18) dano *= 2;
        herir(corrida, e, dano, FRUTAS[b.fruta].color);
        if (b.hielo && e.especie !== 'huron') e.lento = 1.6;
        if (b.fuego) { e.quemado = 2; e.quemadura = Math.max(e.quemadura, dano * .35); }
      }
    }
  }

  for (const e of corrida.enemigos) {
    if (e.vida <= 0 && !e.llego) { corrida.vencidas++; if (e.jefe) corrida.jefes++; }
  }
  corrida.enemigos = corrida.enemigos.filter(e => e.vida > 0 && !e.llego);

  if (corrida.vidas <= 0) {
    corrida.vidas = 0;
    corrida.fase = 'fin';
  } else if (!corrida.porSalir.length && !corrida.enemigos.length) {
    corrida.golpes = [];
    corrida.cartas = repartir(corrida);
    corrida.fase = 'elegir';
  }
}

function repartir(corrida) {
  const alAzar = lista => lista[Math.floor(corrida.azar() * lista.length)];
  const posibles = [];
  const lugar = corrida.bolas.length < ZONAS.length * BOLAS_POR_ZONA;
  if (lugar) {
    const nivel = 1 + corrida.permanentes.parcelas + Math.floor(corrida.oleada / 6);
    const fruta = Math.floor(corrida.azar() * FRUTAS.length);
    posibles.push({ tipo: 'nueva', fruta, nivel,
      titulo: `Nueva bola: ${FRUTAS[fruta].nombre}`, texto: `Entra en nivel ${nivel}.` });
  }
  const paraSubir = alAzar(corrida.bolas);
  posibles.push({ tipo: 'nivel', bola: paraSubir.id, fruta: paraSubir.fruta,
    titulo: `${FRUTAS[paraSubir.fruta].nombre} +2 niveles`,
    texto: `De nivel ${paraSubir.nivel} a ${paraSubir.nivel + 2}: más grande y fuerte.` });
  const efecto = (tipo, titulo, texto) => {
    const libres = corrida.bolas.filter(b => !b[tipo]);
    if (!libres.length) return;
    const b = alAzar(libres);
    posibles.push({ tipo, bola: b.id, fruta: b.fruta,
      titulo: `${titulo}: ${FRUTAS[b.fruta].nombre}`, texto });
  };
  efecto('gemela', 'Gemela', 'Le sale una hermanita: pega 60% más.');
  efecto('hielo', 'Hielo', 'Frena a las que golpea.');
  efecto('fuego', 'Fuego', 'Las deja quemándose.');
  // Se acumula: quien la junta llega mucho más lejos.
  posibles.push({ tipo: 'poder', titulo: 'Furia', texto: 'Todo tu daño +25% (se acumula).' });
  if (corrida.turbo < 1.8) {
    posibles.push({ tipo: 'turbo', titulo: 'Turbo', texto: 'Todas tus bolas 20% más rápidas.' });
  }
  if (corrida.tamano < 1.5) {
    posibles.push({ tipo: 'tamano', titulo: 'Bolotas', texto: 'Todas tus bolas 15% más grandes.' });
  }
  if (corrida.vidas < 5) posibles.push({ tipo: 'vida', titulo: 'Corazón', texto: 'Recuperas una vida.' });

  const cuantas = corrida.companera === 'conejo' ? 4 : 3;
  const cartas = [];
  while (cartas.length < cuantas && posibles.length) {
    cartas.push(posibles.splice(Math.floor(corrida.azar() * posibles.length), 1)[0]);
  }
  return cartas;
}

function elegir(corrida, indice) {
  const carta = corrida.cartas[indice];
  if (corrida.fase !== 'elegir' || !carta) return;
  corrida.fase = 'preparar';
  const bola = corrida.bolas.find(b => b.id === carta.bola);
  if (carta.tipo === 'nueva') nuevaBola(corrida, carta.fruta, carta.nivel);
  else if (carta.tipo === 'nivel') bola.nivel += 2;
  else if (carta.tipo === 'poder') corrida.poder *= 1.25;
  else if (carta.tipo === 'turbo') corrida.turbo *= 1.2;
  else if (carta.tipo === 'tamano') corrida.tamano *= 1.15;
  else if (carta.tipo === 'vida') corrida.vidas++;
  else bola[carta.tipo] = true;
  corrida.cartas = [];
}

function premio(corrida) {
  const pasadas = corrida.fase === 'fin' ? corrida.oleada - 1 : corrida.oleada;
  const base = pasadas * 6 + Math.floor(corrida.vencidas / 3) + corrida.jefes * 30;
  return Math.round(base * (corrida.companera === 'huron' ? 1.3 : 1));
}

if (typeof module !== 'undefined') {
  module.exports = {
    FRUTAS, CAMINO, radioBola,
    ZONAS, BOLAS_POR_ZONA, ENEMIGOS, COMPANERAS, PERMANENTES, costoDe,
    crearCorrida, iniciarOleada, avanzar, elegir, mover, premio,
  };
}
