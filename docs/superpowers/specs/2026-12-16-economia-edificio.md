# El edificio: cómo crece hoy y qué falta

Fecha: 2026-12-16. Números sacados del juego real. De las propuestas solo están
programadas la 1, la 3 y la 4.

## 1. Reglas

`k` = número de producto menos 1 (0 a 29), `n` = bolas compradas de ese producto.

| Qué | Regla |
|---|---|
| Precio de bola | `4 × 1.25^k × 1.15^n`; desde la compra 10 sube 6% |
| Herencia | un producto nuevo arranca con el precio de bola del anterior (tope 12 veces su precio) |
| Oro por rebote | `1.15^k`, +10% por hito |
| Venta de una fruta | rebote × (5 + 2 por hito) |
| Velocidad | `0.2 + 0.005 × n`, tope 2 |
| Hitos | a las 10, 25, 50, 100, 200, 500, 1000, 2500, 5000… bolas: +1 píxel por rebote |
| Lado del dibujo | Frutería 12 a 180; cada piso empieza 24 más grande (Granja 36 a 204) |
| Cosecha | cada piso abierto encima multiplica ×3 oro y píxeles; sin piso nuevo, +0.5 |
| Mejora de vehículo | precio base × crecimiento^nivel × 1.15^(primer producto del piso) |

## 2. Niveles de las bolas (un puesto, producto 1, sin cosechas)

| Compras | Bolas que cuentan | Bolas en pantalla | Hito | Siguiente bola | Velocidad | Píxeles/s | Oro/s |
|---|---|---|---|---|---|---|---|
| 1 | 1 | 1 | ×1 | 4 | 0.21 | <1 | <1 |
| 10 | 10 | 10 | ×2 | 15 | 0.25 | 4 | 2 |
| 25 | 25 | 25 | ×3 | 40 | 0.33 | 18 | 7 |
| 50 | 50 | 50 | ×4 | 189 | 0.45 | 67 | 22 |
| 75 | 75 | 75 | ×4 | 907 | 0.57 | 128 | 42 |
| 100 | 100 | 10 | ×5 | 4.3k | 0.70 | 259 | 78 |
| 150 | 600 | 60 | ×7 | 101k | 0.95 | 2,955 | 718 |
| 190 | 1,000 | 10 | ×8 | 1.2m | 1.15 | 6,814 | 1,618 |
| 280 | 10,000 | 10 | ×11 | 360m | 1.60 | 130,360 | 27,257 |

Desde 100, cada 90 compras las bolas se juntan de 10 en 10: **nunca hay más de
99 en pantalla por puesto**, sin poner límite de compras.

## 3. Productos

| # | Producto | Dibujo | Píxeles | 1ª bola | Oro por rebote | Venta de 1 fruta |
|---|---|---|---|---|---|---|
| 1 | Arándano | 12 | 144 | 4 | 1 | 5 |
| 2 | Cerezas | 24 | 576 | 5 | 1.2 | 6 |
| 3 | Limón | 36 | 1,296 | 7 | 1.3 | 7 |
| 4 | Manzana verde | 48 | 2,304 | 8 | 1.5 | 8 |
| 5 | Granada | 60 | 3,600 | 10 | 1.7 | 9 |
| 6 | Pitahaya | 72 | 5,184 | 13 | 2 | 10 |
| 7 | Mango | 84 | 7,056 | 16 | 2.3 | 12 |
| 8 | Melón | 96 | 9,216 | 20 | 2.7 | 14 |
| 9 | Uvas moradas | 108 | 11,664 | 24 | 3.1 | 16 |
| 10 | Plátanos | 120 | 14,400 | 30 | 3.5 | 18 |
| 11 | Pomelo | 132 | 17,424 | 38 | 4 | 20 |
| 12 | Piña | 144 | 20,736 | 47 | 4.7 | 24 |
| 13 | Papaya | 156 | 24,336 | 59 | 5.4 | 27 |
| 14 | Sandía | 168 | 28,224 | 73 | 6.2 | 31 |
| 15 | Yaca | 180 | 32,400 | 91 | 7.1 | 36 |
| 16 | Trigo | 36 | 1,296 | 114 | 8.1 | 41 |
| 17 | Rábano | 48 | 2,304 | 143 | 9.4 | 47 |
| 18 | Zanahoria | 60 | 3,600 | 178 | 10.8 | 54 |
| 19 | Papa | 72 | 5,184 | 223 | 12.4 | 62 |
| 20 | Cebolla | 84 | 7,056 | 278 | 14.2 | 71 |
| 21 | Lechuga | 96 | 9,216 | 347 | 16.4 | 82 |
| 22 | Pepino | 108 | 11,664 | 434 | 18.8 | 94 |
| 23 | Jitomate | 120 | 14,400 | 543 | 21.6 | 108 |
| 24 | Chícharos | 132 | 17,424 | 678 | 24.9 | 125 |
| 25 | Pimiento rojo | 144 | 20,736 | 848 | 28.6 | 143 |
| 26 | Berenjena | 156 | 24,336 | 1.1k | 32.9 | 165 |
| 27 | Brócoli | 168 | 28,224 | 1.3k | 37.9 | 190 |
| 28 | Coliflor | 180 | 32,400 | 1.7k | 43.5 | 218 |
| 29 | Maíz | 192 | 36,864 | 2.1k | 50.1 | 251 |
| 30 | Calabaza | 204 | 41,616 | 2.6k | 57.6 | 288 |

Precio, oro y venta son los de catálogo, sin hitos, herencia ni cosechas.

## 4. Tiempo jugado

Jugando sin parar, cosechando en cuanto las misiones lo permiten:

| Vuelta | Dura | Oro por rebotes | Oro por ventas | Bolas al final |
|---|---|---|---|---|
| 1 | 1 h 40 | 737k | 42k (5%) | 350 |
| 2 | 3 h | 22.5m | 1.6m (7%) | 930 |
| 3 | 3 h | 47.5m | 4.4m (9%) | 1,090 |

Frutas en la vuelta 1: 3 a los 10 min, 6 a los 32, 9 a los 58, 12 a los 99.

Una persona que juega 1 hora al día, con pisos suficientes (simulado; aquí la
cosecha pide todas las frutas, así que el juego real va algo más rápido):

| Día | 7 | 30 | 90 | 180 | 237 |
|---|---|---|---|---|---|
| Piso | 3 | 5 | 8 | 10 | 12 |

## 5. Compradores y vehículos

**Programado el 2026-12-17.**

- Cada vehículo se compra **una vez para todo el edificio**; sus mejoras valen en
  todos los pisos.
- Cada piso conserva su fila de compradores (mismas cantidades, tiempos y máximo
  4 de cada tipo), pero **piden de todos los pisos abiertos**. El nivel de un
  vehículo abre los primeros productos de cada piso.
- Los autos se abren con la misión 2 de la Frutería (solo antes de la primera
  cosecha). Los demás, por cosecha. Las misiones que abrían vehículos dan
  diamantes.

| Vehículo | Frutas por pedido | Llega cada | Paciencia | Precio | Se abre en la cosecha |
|---|---|---|---|---|---|
| Cliente | 1 a 20 | 22.5 s | 30 s | — | 0 |
| Auto | 21 a 500 | 60 s | 60 s | 2k | 0 |
| Camión | 501 a 12k | 180 s | 120 s | 1m | 1 |
| Tren | 12k a 48k | 260 s | 180 s | 500m | 3 |
| Avión | 48k a 192k | 305 s | 240 s | 10b | 4 |
| Crucero | 192k a 768k | 350 s | 300 s | 5t | 6 |
| Cohete | 768k a 3m | 395 s | 360 s | 100t | 7 |
| Nave | 3m a 1,000m | 440 s | 420 s | 1qa | 8 |

Simulado con un jugador que compra solo (horas para comparar, no exactas):

| Vuelta | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|
| Antes | 2.6 | 4.4 | 7.5 | 11 | 20 | 32 | 53 | 74 | 79 |
| Ahora | 2.5 | 4.3 | 7.0 | 10 | 18 | 20 | 34 | 54 | 66 |

## 6. Rendimiento

Ya está bien: las bolas se reutilizan (no se crean y destruyen), se juntan de 10
en 10, los dibujos se pintan como una imagen recortada y fuera del juego todo se
calcula sin bolas.

El problema: **se calculan las bolas de todos los pisos, aunque solo se vea
uno**. Medido en la compu (modo prueba), solo el cálculo:

| Pisos | Bolas | ms por cuadro |
|---|---|---|
| 1 | 1,485 | 0.3 |
| 2 | 2,970 | 0.55 |
| 4 | 5,940 | 1.2 |
| 10 | 14,850 | 5.5 |

Un teléfono es varias veces más lento y hay 16 ms por cuadro: con 2 pisos va
bien, hacia 8 a 10 pisos se sentiría y calentaría. No se midió el dibujo en el
teléfono (hasta 1,485 bolas y unas 4,500 figuras por cuadro en un piso).

**Ya programado:** las bolas de los pisos que no se ven ya no se calculan (ganan
lo mismo), las bolas se dibujan por capas y la velocidad tiene tope 2. Con 10
pisos el cálculo bajó de 5.5 a 1.1 ms por cuadro.

## 7. Propuestas

Ninguna cambia lo que gana el jugador, salvo donde se dice.

**Rendimiento**
1. Calcular con bolas solo el piso que se ve; los demás con la misma fórmula que
   se usa fuera del juego. Es lo que más ahorra.
2. Mostrar como mucho 30 bolas por puesto, cada una valiendo varias.
3. Dibujar todas las bolas de una sola pasada.
4. Velocidad máxima 2 en vez de 20 (se alcanza con 360 compras; hoy casi nadie
   pasa de 100, así que no se nota).

No hacen falta pools de bolas: ya se reutilizan.

**Vehículos** (sí cambia la economía)

5. Una sola flota para todos los pisos: se compra una vez por vuelta y pide de
   cualquier piso. Los de arriba del auto compran la fruta que se acumula abajo.
6. Abrirlos por cosecha: camión 1, tren 3, avión 4, crucero 6, cohete 7,
   nave 8.
7. Precio: unos 10 minutos de lo que se gana en la vuelta donde se abre.
8. Que el pedido sea "minutos de producción" (auto 1, camión 5, tren 15…) con
   el mínimo actual como piso, para que siempre se pueda surtir.
9. Venta de una fruta: la mitad del oro que costó producirla, para que vender
   pese alrededor de un tercio. Acelera el juego: hay que compensarlo.

**Misiones**

10. Generarlas por piso con una misma receta (frutas 1, 3, 6, 9, 12; ventas
    según la producción; vehículos por cosecha). Sin ellas no se puede cosechar
    desde el piso 3.

**Por revisar**

11. La herencia del precio, que deja casi sin bolas a la fruta nueva.

## Orden sugerido

1. Rendimiento (1 a 4).
2. Vehículos (5 a 9), con simulación antes de programar.
3. Misiones (10) y herencia (11).
