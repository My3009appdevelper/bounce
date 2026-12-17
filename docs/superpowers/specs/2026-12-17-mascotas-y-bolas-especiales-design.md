# Mascotas y bolas especiales

## Para qué
Que las mascotas y las bolas coleccionables sean parte importante del edificio, sin mecánicas nuevas y sin miles de dibujos.

## Acordado
- **Mascota:** da un bono pequeño a todo el edificio. Mejora con su nivel y sus estrellas. Sigue pintando en Hogar y Comunidad como hoy.
- **Bola especial de piso:** una por piso. Da un bono más fuerte, solo en su piso. Es la única bola que va a Mascotas.
- **Bola especial de producto** (ya existe): deja Mascotas y pasa a rebotar en la parcela de su producto. Hoy no aporta nada ahí.
- **Un solo boleto, una sola máquina:** cada lanzada da piezas de rompecabezas de una mascota **y** una bola especial de piso, las dos a la vez.
- Si el orbe sale repetido, sube de nivel. Colores por código.
- Los bonos son de cosas que ya existen: oro, pigmento o velocidad. No cambian cómo rebota la bola.
- Los porcentajes y el equilibrio se hacen al final (incluido cuánto suben las mascotas ahora que solo les llegan bolas de piso).

## Nombres (aprobados)
| Cosa | Español | Inglés | Código |
|---|---|---|---|
| 10 pisos | Etapa | Stage | stage |
| Bola de siempre | Bola | Ball | ball |
| Especial de producto | Súper bola | Super Ball | superBall |
| Especial de piso | Orbe | Orb | floorOrb |

## Etapa 1: Agricultura (la temática se afina poco a poco)
1. Frutería
2. Verdulería (hoy se llama "Granja"; el id interno `farm` se queda para no romper partidas)
3. Granja: huevos, leche, animales
4. Cereales: trigo, maíz, arroz
5. Florería
6. Apicultura
7. Hongos
8. Vivero
9. Invernadero
10. Agricultura fantástica

Detalle de los 10 pisos, productos y arte: [etapa-1-agricultura.md](../../etapa-1-agricultura.md).

Por ahora, los 10 pisos tienen 15 productos cada uno.

## Arte de los orbes
Esfera de cristal con una pequeña representación del negocio dentro. Sin canastas.

## También aprobado
- Trigo y maíz pasan del piso 2 al 4; en el 2 entran dos verduras nuevas.
- Niveles del orbe: cristal (base), dorado, arcoíris, cósmico.
- Publicar con los pisos 1 a 6; del 7 al 10 como actualizaciones.

## Descartado
Bolas con habilidades (magnética, gemela, explosiva, eléctrica): son mecánicas nuevas, cambian el rebote y cuestan mucho de equilibrar.

## Efectos de los orbes (aprobados y programados el 2026-12-17)
Sustituyen al "bono de oro, pigmento o velocidad" de arriba: eso hacía que un piso produjera más que otro. Cada etapa tendrá su estilo; la 1 es la del campo. Todos producen lo mismo de más en promedio (10, 15, 20 y 25% según el nivel) y en el juego no se enseñan números.

| Efecto | Qué pasa | Pisos | Cómo da lo mismo |
|---|---|---|---|
| Lluvia | cada 2 minutos de juego llueve un rato y las cosechas salen dobles | 1, 4, 8 | llueve una fracción p del tiempo; fuera de la app cuenta el promedio |
| Riego | cada cosecha adelanta a las parcelas vecinas, en cadena | 2, 5, 9 | adelanta q = p/(1+p) de lo que costó; 1/(1−q) = 1+p |
| Brote | el siguiente dibujo nace empezado | 3, 7 | igual que el riego, sobre sí misma |
| Milagro | rara vez cosechan todas las parcelas del piso | 6, 10 | probabilidad p × tamaño de la parcela / tamaño del piso |

Cosecha = una parcela termina un dibujo y deja una unidad para vender.

## Súper bolas (decidido el 2026-12-17)
Rebotan en Mascotas, no en las parcelas. En la fila de emblemas bajo el corral van las de producto y, un poco más grande, el orbe del piso. La máquina de boletos no enseña los orbes aparte.

## Falta decidir
- Qué bono da cada una de las mascotas.
