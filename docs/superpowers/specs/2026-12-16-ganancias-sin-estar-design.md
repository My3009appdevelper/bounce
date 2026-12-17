# Ganancias sin estar (diseño)

Fecha: 2026-12-16. Primer paso del plan para que el juego dure mucho más.

## Para qué

Hoy, con la app cerrada, no avanza nada (salvo Comunidad). El jugador debe
tener motivo para volver: al regresar encuentra oro y avance.

## Qué entra

Al abrir la app, o al volver a ella, se calcula lo que pasó:

| Qué | Qué pasa |
|---|---|
| Oro | Se suma lo que habrían dado tus bolas por rebotar |
| Frutas | Las cosechadas entran al puesto |
| Clientes | Compran esas frutas y te pagan; al volver ya se fueron |
| Mascotas | Suben su avance (y de nivel) |
| Construcciones | Las mascotas siguen construyendo |
| Materiales | Queda un globito listo por fuente. No se acumulan |

- **Ritmo:** 50% de lo normal. Ejemplo: si ganas 1,000 de oro por minuto, una
  hora fuera da 30,000.
- **Tope:** 8 horas. Dormir 8 horas (o 24) da lo de 4 horas jugando.

## Qué no entra

- Los boosts no cuentan ni caducan, como hoy.
- Las mascotas que trabajan en Comunidad no avanzan en casa (lo lleva el servidor).
- Amigos, cosecha y gachas van aparte.

## Lo que hay que evitar

- Que cerrar la app convenga más que jugar.
- Que se cuente dos veces el mismo tiempo.
- Perder o duplicar avance al usar la partida en la nube.

## Formas consideradas

| Forma | A favor | En contra |
|---|---|---|
| A. Promedio de los últimos 5 minutos | Muy fácil | Cerrar con un boost activo lo infla |
| **B. Según tus bolas actuales (elegida)** | Justo y sin truco | Un poco más de trabajo |
| C. Repetir el juego en cámara rápida | Idéntico a jugar | Demasiado lento para varias horas |

## Cómo funciona

1. La partida guarda la última hora en que se jugó, en el teléfono y en la nube.
2. Al volver: tiempo fuera (máximo 8 h) × 50% = tiempo que cuenta.
3. **Fábrica:** por cada puesto, rebotes por segundo según sus bolas y su
   velocidad. Con eso salen el oro y las frutas.
4. **Clientes:** por cada vehículo abierto, cuántos habrían llegado (tiempo
   entre su frecuencia) por el tamaño normal de su pedido, hasta donde alcancen
   las frutas. Cuenta para desbloquear autos y camiones. Sin pedidos exprés.
   Al volver se vacía la fila y llegan clientes nuevos.
5. **Mascotas, construcciones y materiales:** se avanzan en tramos de 5 minutos,
   para que lo que se desbloquea a media ausencia empiece a avanzar.
6. Se guarda enseguida y se muestra el letrero **"Mientras no estabas"** con
   tres bloques con título: **Ganancias** (oro, clientes, productos vendidos y
   frutas nuevas), **Mascotas** (niveles ganados o "¡Nueva!" si se desbloqueó)
   y **Construcciones** terminadas. Cada cosa lleva su nombre arriba y su dibujo
   en un emblema de madera; las cantidades van abreviadas. Los materiales no
   salen. Solo tiene el tache de la esquina. Las felicitaciones salen después.

## La hora

Se usa el reloj del teléfono, con o sin internet. No hay protección contra
adelantarlo: decisión del usuario, para no complicarlo. El tope de 8 horas
sigue. Los eventos de más adelante sí tendrán que usar la hora del servidor.

## Decisiones mías (revísalas)

- **Si la fruta nueva se termina estando fuera,** se desbloquea la siguiente,
  pero esa no avanza hasta que vuelvas.
- **Ausencias de menos de 1 minuto** no cuentan. El letrero sale desde 5 minutos.
- **50% y 8 horas** quedan en un solo lugar, fáciles de cambiar.

## Cómo se comprueba

Pruebas automáticas (las corres tú) de: tope de 8 horas, reloj atrasado, oro por rebote igual a la mitad de jugar el mismo tiempo sin
boosts, ventas que nunca pasan de las frutas que hay, un solo globito por
fuente y que el tiempo no se cuente dos veces.

## Queda para quien lo construya

- Dónde viven las cuentas dentro del código.
- Las mascotas necesitan el tamaño de su corral, que se conoce al dibujar la
  pantalla: calcular después de eso.
- Que la hora guardada no provoque conflictos falsos en la sincronización.
