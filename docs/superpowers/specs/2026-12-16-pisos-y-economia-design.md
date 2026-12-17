# Pisos y economía

Estado: **aprobado el 2026-12-16**. Programado el paso 1 (Granja, bono y precios
por piso); diamantes y juego de torres pendientes.

## Para qué

Que cada cosecha dé algo nuevo (un piso) y que mascotas, edificio y bolas tengan
un motivo para mejorarse. Se podrán seguir agregando pisos sin rehacer la
economía.

## Pisos

| Piso | Nombre | Productos | Se abre con |
|---|---|---|---|
| 1 | Frutería | 15 frutas | inicio |
| 2 | Granja (antes "Verdulería") | 15, de `assets/images/granja/` | cosecha 1 |
| 3 en adelante | por definir | 15 | cosecha 2, 3… |
| VIP | por definir | — | más adelante |

Orden propuesto de la Granja, de barato a caro, con las mismas cuadrículas que
las frutas (12, 24, 36 … 180): trigo, rábano, zanahoria, papa, cebolla, lechuga,
pepino, jitomate, chícharos, pimiento rojo, berenjena, brócoli, coliflor, maíz,
calabaza.

## La cosecha

- Se hace al reclamar las misiones del piso más alto.
- Reinicia la fábrica de todos los pisos (lo mismo que hoy).
- El nuevo piso se alcanza al completar otra vez los pisos anteriores, ahora con
  bono. Cada piso tiene sus propias 12 misiones y vehículos.

## Misiones y boletos

| | Piso nuevo | Piso ya recorrido |
|---|---|---|
| Misiones | las del piso, con sus premios | 5 cortas (3, 6, 9, 12 y 15 productos), solo oro |
| Candados de vehículos | sí | no |
| Boletos cada 3 productos | sí | no |

La misión de niveles de mascota solo existe antes de la primera cosecha.

## Bono por piso

Cada piso gana +0.5 por cada piso abierto por encima de él. El más nuevo no tiene.

| Cosechas | Piso 1 | Piso 2 | Piso 3 | Piso 4 |
|---|---|---|---|---|
| 0 | x1 | — | — | — |
| 1 | x1.5 | x1 | — | — |
| 2 | x2 | x1.5 | x1 | — |
| 3 | x2.5 | x2 | x1.5 | x1 |

Se aplica al oro y a los píxeles de los productos de ese piso.

Cuánto dura una vuelta, suponiendo que sin bono cada piso tarde lo mismo (1) y
que el tiempo se divida entre el bono. Es una estimación, no una medición:

| Pisos | 1 | 2 | 3 | 5 | 10 |
|---|---|---|---|---|---|
| Vuelta | 1.0 | 1.7 | 2.2 | 2.9 | 4.0 |

Las vueltas se alargan poco a poco aunque se agreguen muchos pisos.

## Precios y ganancias

Hoy, dentro de la Frutería, cada producto multiplica el precio de sus bolas por
1.6 y lo que ganan por 1.4: cada producto cuesta un poco más de alcanzar que el
anterior.

### Enfoques

1. **Una moneda por piso.** Los pisos no se estorban, pero hay varias monedas
   que explicar y los pisos viejos dejan de importar. Descartado.
2. **Seguir la misma escalera (productos 16 a 30).** No hay que cambiar nada,
   pero la dificultad se acumula: el producto 30 costaría unas 48 veces más de
   alcanzar que el primero, y el 45 unas 355. Un bono de x1.5 o x2 no lo
   compensa. Descartado.
3. **Un solo oro y cada piso vuelve a empezar la dificultad.** Recomendado.

### Regla recomendada

Precio y ganancia de cada piso = los de la Frutería × **150** por cada piso
debajo (150 ≈ 1.4^15, lo que ya subiría la ganancia en 15 productos).

| Piso | Escala | Primera bola comprada |
|---|---|---|
| 1 | ×1 | 4 |
| 2 | ×150 | 600 |
| 3 | ×22,500 | 90,000 |

- La ganancia sube sin saltos raros de un piso al siguiente.
- La dificultad dentro de cada piso es siempre la conocida.
- Los pisos viejos ayudan a arrancar el nuevo, sin regalarlo.

Las cifras son el punto de partida; se ajustan en el rebalanceo con partidas
reales.

## Diamantes

**Programados el 2026-12-17** con las cantidades y tiempos que tenían los
materiales (no con las tablas propuestas abajo): cada material viejo vale un
diamante, y son los mismos que se gastan en la defensa.

1 de cada 5 globitos de mascota trae oro (lo que vale la bola más barata).
**Pendiente:** equilibrar la economía de diamantes (mejoras de la defensa y
construcciones).

Ideas del usuario, sin decidir: que los globitos den a veces oro, diamante o un
boleto dorado según la mascota u objeto (las construcciones de Comunidad, un
boleto dorado al día; una mascota mítica o VIP, uno a la semana).

Sustituyen a los cuatro materiales y al mineral. Una sola moneda avanzada.

**De dónde salen**

| Fuente | Cantidad propuesta |
|---|---|
| Mascota común / poco común | 1 cada 10 / 8 min |
| Mascota rara / épica / mítica | 1 cada 6 / 4 / 3 min |
| Estrellas de la mascota | +25% por estrella (como hoy) |
| Misiones que hoy dan materiales | 10 diamantes |

Se recogen como hoy: un globito por mascota, que no se acumula.

**En qué se gastan**

| Gasto | Precio propuesto |
|---|---|
| Construcciones de la Tienda de Home | de 5 (cerca) a 150 (santuario) |
| Abrir el piso 3, 4, 5… (además de las misiones) | 100, 250, 500… |
| Juego de torres (más adelante) | por definir |

La primera cosecha (Granja) no pide diamantes. Los materiales ya guardados se
cambian a razón de 100 materiales = 1 diamante.

## Para qué sirve cada cosa

| | Sirve para |
|---|---|
| Oro | bolas, clientes, vehículos, terreno de Home |
| Bolas y bolas especiales | producir; en el juego de torres, atacar y ser jefes |
| Mascotas | dar diamantes y construir en Home; en el juego de torres, defender |
| Construcciones de mascotas y de Comunidad | Home y visitas (lo social) |
| Pisos | más productos y bono para los de abajo |

## Juego de torres (fase aparte)

Idea del usuario, sin decidir: las bolas del edificio atacan, las mascotas
defienden y las bolas especiales son los jefes; premia con diamantes. Se diseña
después de los pisos y los diamantes. El duelo que ya existe no se toca.

## Orden de trabajo

1. Granja, bono por piso y precios por piso.
2. Diamantes.
3. Juego de torres.

## Notas para programar

- `FloorCatalog` ya encadena pisos; falta `economyScale` por piso, con los
  niveles de producto empezando en 0 en cada piso.
- La Granja no lleva `backgroundCells`: el fondo pintado ya no existe en
  pantalla y bloquearía el siguiente piso.
- El bono pasa de global (`harvestMultiplier`) a depender del piso del puesto.
- El piso `vegetable-shop` cambia de nombre visible; el ID se puede conservar.
- Faltan mascotas propias de la Granja.

## Fuentes

- [The Math of Idle Games, parte I](https://gamedeveloper.com/design/the-math-of-idle-games-part-i)
- [Idle Miner Tycoon: cómo funciona el prestigio](https://kolibri-games.helpshift.com/hc/en/3-idle-miner-tycoon/faq/48-how-does-the-prestige-system-work)
- [Economía en juegos móviles gratuitos (Kolibri)](https://kolibrigames.com/blog/economy-in-free-to-play-mobile-games-part-2/)

## Cambios del 2026-12-16

- **Granja:** sus productos son el 16 al 30 de la escalera (precio y ganancia) y
  el primero hereda lo caro de la yaca. Ya no hay multiplicador x150 aparte.
  Cuadrícula de 72 a 240 (de 12 en 12), en `artwork/catalog.json`. Simulado:
  Frutería 1.0 h y Granja 5.7 h en la segunda vuelta. Cada piso nuevo sale
  varias veces más largo que el anterior: falta suavizarlo para muchos pisos.
- **Vehículos y clientes del piso:** suben x1.4^15 en la Granja.
- **Bolas especiales:** la cosecha ya no las borra. Cada vez que se completa un
  producto suma una; con ellas se arma el nivel (1 a 10 = 1 a 10 veces).
- **Rebote:** la bola entra con ese nivel, hasta 10. Oleadas simuladas: nivel 1,
  9; nivel 5, 20; nivel 10, 26.

