# Equilibrio del juego incremental

Estado: **aprobado** (2026-12-16). Ya en el juego: el edificio y el bono de la
cosecha. Lo demás todavía no.

## Para qué


Que el jugador quiera subir de piso, porque arriba hay animales nuevos y bolas
especiales más fuertes, y que cada cosa que mejora empuje a la siguiente.

## El ciclo

```
Edificio (oro) → completar productos → bolas especiales → nivel de mascotas
      ↑                                                          ↓
      └──────── bono al edificio ← construcciones ←──────────────┘
      
                         Cosecha → piso nuevo (animales nuevos)
```

Cada capa tiene un solo trabajo:

| Capa | Produce | Sirve para |
|---|---|---|
| Edificio | oro y productos | comprar bolas, abrir el siguiente producto |
| Bolas especiales | experiencia | subir a las mascotas |
| Mascotas | trabajo y bono | construir y dar oro extra al edificio |
| Construcciones | Home y materiales | decorar, visitar, seguir construyendo |

| Cosecha | piso y bono | animales, bolas más fuertes, ir más rápido |

## Metas de tiempo (jugando)

| Momento | Qué consigue |
|---|---|
| 3 min | primera fruta y primera bola especial |
| 10 min | primera mascota |
| 15 min | mascota a nivel 2 |
| 25 min | primera construcción |
| 50 min | mascota a nivel 5 |
| 2.5 h | primera cosecha: Granja |
| 4.5 h | mascota a nivel 10 |
| Cada cosecha | una vuelta de 2.5 a 4 h, con algo nuevo |

## Qué pasa hoy

- Precio de bola x1.6 por producto y ganancia x1.4.
- Encima hay multiplicadores escondidos: heredar lo caro de la fruta anterior
  (hasta x12 en el precio), 30% de oro por hito, venta x20 (+10 por hito).
- Resultado: la Frutería da 88 millones de oro y la bola de la yaca llega a
  1.1 millones.
- Una mascota pide 5 h para nivel 2 y 36 h para nivel 5.
- Las bolas de la Granja no ayudan a ninguna mascota.

## Enfoques

1. **Solo mover misiones.** Barato, pero no arregla nada de fondo. Descartado.
2. **Mismas reglas, fórmulas más suaves y capas conectadas.** Recomendado.

3. **Una economía nueva por piso** (moneda propia). Mucho que rehacer y que
   explicar. Descartado.

## Fórmulas



`f` = piso, `j` = producto en el piso (1 a 15), `k = 15(f−1) + j − 1`,
`n` = bolas compradas de ese producto.

### Edificio

| Qué | Fórmula | Hoy |
|---|---|---|
| Precio de bola | `4 × 1.25^k × 1.15^n` (más lento tras 10 compras) | `4 × 1.6^k × 1.2^n` (1.09 tras 10) |
| Oro por rebote | `1.15^k`, +10% por hito | `1.4^k`, +30% por hito |
| Precio de venta | rebote × (5 + 2 por hito) | rebote × (20 + 10 por hito) |
| Herencia de la fruta anterior | el precio se hereda, el oro no | las dos |

| Lado del dibujo | `12 + 24(f−1) + 12(j−1)`: Frutería 12 a 180, Granja 36 a 204 | 12 a 180 y 72 a 240 |

Cada producto es 1.09 veces más difícil que el anterior (hoy 1.14), y cada piso
3.5 veces (hoy 7.4).

### Hitos

| Bolas | Píxeles por rebote hoy | Nuevo |
|---|---|---|
| 5 | x2 | x1 |
| 10 | x3 | x2 |
| 25 | x5 | x3 |
| 50 | x6 | x4 |
| 100 | x8 | x5 |
| 500 | x11 | x7 |
| 1000 | x12 | x8 |

Metas nuevas: 10, 25, 50, 100, 200, 500, 1000, 2500, 5000, 10000…
Cada hito sigue dando +1 píxel; en oro pasa de +30% a +10%.

### Simulado

Jugando sin parar y sin potenciadores. "Nuevo" incluye las fórmulas, los hitos
y la Granja de 24 a 80.

| | Hoy | Nuevo |
|---|---|---|
| Primera fruta | 2 min | 3 min |
| 6 frutas | 19 min | 32 min |
| Frutería completa | 1 h 35 | 2 h 35 |
| Vuelta 2 (Frutería + Granja) | 7 h 05 | 3 h 55 |
| Vuelta 3 | 4 h 50 | 2 h 45 |
| Oro total de la Frutería | 88 m | 2.1 m |
| Bola de la última fruta | 1.1 m | 18 k |

### Cosecha

- Cada piso abierto encima **triplica** el oro y los píxeles de un piso (x3,
  x9, x27…). El piso nuevo no tiene bono.
- Una cosecha que ya no abre piso suma +0.5 sobre lo que se tenga.
- Los boletos se quedan como están: habrá más formas de ganarlos (juego,
  amigos, eventos, anuncios) y harán falta muchos al haber más mascotas.

### Bolas especiales

| Qué | Fórmula | Hoy |
|---|---|---|
| Unidades | veces que se completó el producto | igual |
| Nivel | `1 + log2(unidades)`: 1, 2, 4, 8, 16 veces = nivel 1 a 5 | nivel = unidades |
| Golpe | `10 × nivel × 2^(f−1)` | nivel |
| Golpes por segundo | 0.1 por bola, igual en cualquier pantalla | depende de la pantalla |
| Velocidad en pantalla | 30 + 2 por nivel, máximo 80 | 40 + 5, máximo 250 |

- **Todas** las bolas especiales dan experiencia a **todas** las mascotas.
- Rebote hoy usa el nivel directo (tope 10); con la fórmula nueva entraría con
  el doble del nivel.

### Mascotas

- Experiencia para pasar del nivel `L` al siguiente: `1000 × 1.8^(L−1)`.
- Calculado con el ritmo de frutas simulado: nivel 2 en el minuto 16,
  nivel 5 en el 49 y nivel 10 cerca de las 4 h 30.
- El dibujo crece con el nivel: 64×64, luego 96×96, luego 128×128.
- Cada nivel de mascota da +1% de oro al edificio.


### Animales por piso

Cada animal pertenece a un piso y entra a los boletos cuando ese piso se abre.
Las 10 de hoy son de la Frutería; las de la Granja se añaden después. El primer
boleto tras cosechar tendrá mucha más probabilidad de ser del piso nuevo (se
programa cuando existan).

### Construcciones (se afinan después)

- Trabajo de una mascota: `4 + nivel` px/s.
- Primera construcción 64×64 (unos 14 min con una mascota a nivel 1); cada siguiente cuesta x3.
- La Tienda y los materiales se ven en la siguiente ronda.

## Orden para programar

1. Edificio: fórmulas, hitos y cuadrículas; simular.
2. Cosecha y boletos.
3. Bolas especiales y mascotas.
4. Construcciones y Tienda.
5. Vehículos por cosecha.

Cada paso se muestra con sus números del simulador antes de cambiar el juego.

## Cuidados

- Las partidas empezadas verán cambiar precios y niveles de mascota.
- La velocidad de las mascotas también se calcula en el servidor (Comunidad):
  cambiarla pide una migración, con permiso.
  
- Solo hay dibujos para 2 pisos; cada piso nuevo pide 15.
