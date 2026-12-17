# Bounce Factory: descripción del juego

Estado al 17 de diciembre de 2026. Juego para Android, en desarrollo.

## 1. Qué es

Un tycoon incremental en pixel art. Las bolas rebotan dentro de parcelas y van pintando figuras (frutas, verduras, etc.). Cada figura completa es un producto que se vende por oro. Con el oro se compran más bolas. Además hay mascotas coleccionables, pisos que se desbloquean y un reinicio con bono llamado **Florecer**.

Lo principal: edificio, rebote de bolas, economía incremental, mascotas y Florecer. Hogar, comunidad y amigos son secundarios.

## 2. Ciclo principal

1. Compras bolas en la parcela de un producto.
2. Cada rebote contra la pared da oro y pinta un cuadrito de la figura.
3. Al completar la figura tienes 1 unidad del producto y se desbloquea el siguiente.
4. Los compradores piden productos y los vendes por más oro.
5. Cumples misiones.
6. Al terminar las misiones del piso más alto puedes Florecer: reinicias con bono y se abre un piso nuevo.

## 3. Bolas

`k` = número de producto contando todo el edificio (0, 1, 2…). `n` = bolas compradas de ese producto. `h` = hitos alcanzados. `C` = bono de Florecer.

| Qué | Fórmula |
|---|---|
| Precio de la siguiente bola | 4 × 1.25^k × 1.15^n. Desde la compra 10 sube cerca de 6.5% por compra |
| Producto recién abierto | Arranca con el precio de bola del anterior (tope: 12 veces su precio normal) |
| Oro por rebote | (1 + 0.0005n) × 1.15^k × (1 + 0.10h) × C |
| Cuadritos por rebote | (1 + h) × C |
| Venta de 1 producto | oro por rebote × (5 + 2h) |
| Velocidad | 0.2 + 0.005n, con tope de 2 |

**Hitos (`h`):** se gana uno al llegar a 10, 25, 50, 100, 200, 500, 1,000, 2,500, 5,000, 10,000 bolas, y así sucesivamente.

**Fusión:** desde 100 compras las bolas se juntan de 10 en 10 (luego de 100 en 100…). Cada compra vale por muchas y nunca hay más de 99 en pantalla por parcela. No hay límite de compras.

## 4. Pisos y figuras

- **Etapa** = 10 pisos con un tema. Plan: 10 etapas (100 pisos). La Etapa 1 es agricultura: Frutería, Verdulería, Granja, Cereales, Florería, Apicultura, Hongos, Vivero, Invernadero y Agricultura fantástica.
- Cada piso tiene 15 productos.
- Cada figura es un cuadrado. Lado = 12 × (posición 1 a 15) + 24 × (piso − 1).

| Piso | Primera figura | Última figura |
|---|---|---|
| 1 | 12 × 12 | 180 × 180 |
| 2 | 36 × 36 | 204 × 204 |
| 10 | 228 × 228 | 396 × 396 |

Además hay un piso VIP especial que todavía no produce nada.

## 5. Florecer (prestigio)

- Requiere completar todas las misiones del piso más alto.
- **Reinicia:** oro, bolas, figuras, compradores, vehículos y misiones.
- **Se conserva:** mascotas, construcciones, diamantes, hogar, boletos, Súper bolas y orbes.
- **Abre** el siguiente piso. El piso N necesita N − 1 Florecer.
- **Bono:** cada piso abierto por encima multiplica ×3 el oro y los cuadritos del piso de abajo (×3, ×9, ×27…). El piso más nuevo no tiene bono. Si ya no quedan pisos, cada Florecer suma +0.5.

## 6. Compradores y vehículos

Cada vehículo se compra una vez para todo el edificio y pide productos de cualquier piso abierto. Máximo 4 de cada tipo por piso.

| Comprador | Productos por pedido | Llega cada | Paciencia | Precio | Se abre tras |
|---|---|---|---|---|---|
| Cliente | 1 a 20 | 22.5 s | 30 s | gratis | inicio |
| Auto | 21 a 500 | 60 s | 60 s | 2 mil | inicio |
| Camión | 501 a 12 mil | 3 min | 2 min | 1 millón | 1 Florecer |
| Tren | 12 a 48 mil | 4.3 min | 3 min | 500 millones | 3 |
| Avión | 48 a 192 mil | 5 min | 4 min | 10^10 | 4 |
| Crucero | 192 a 768 mil | 5.8 min | 5 min | 5 × 10^12 | 6 |
| Cohete | 768 mil a 3 millones | 6.6 min | 6 min | 10^14 | 7 |
| Nave | 3 a 1,000 millones | 7.3 min | 7 min | 10^15 | 8 |

A veces un vehículo llega con un **pedido exprés**: pide el doble de cada fruta y paga doble.

## 7. Misiones

- Se ven de una en una. Piden completar figuras, vender, comprar bolas o tener mascotas.
- Piso 1: 14 misiones. Pisos siguientes: 12. Un piso ya recorrido: 5 cortas que solo dan oro.
- Premios: boletos, oro, diamantes o construcciones.

## 8. Súper bolas (una familia por producto)

- Se consiguen al completar figuras y al comprar muchas bolas. No se pierden al Florecer.
- Se fusionan según cuántas juntes. Hay 42 niveles: 1 a 10 bolas (un nivel por bola), 15, 20, 25, 30, 35, 40, 45, 50, 60, 70, 80, 90, 100, 125, 150, 175, 200, 250, 300, 400, 500, 750, 1,000, 1,500, 2,000, 2,500, 5,000, 7,500, 10,000, 25,000, 50,000 y 100,000.
- Rebotan en la pantalla de mascotas. Cada golpe contra la pared da a las mascotas de ese piso tantos cuadritos como bolas contenga. Eso es lo que sube de nivel a las mascotas.

## 9. Mascotas

- Hoy hay 10 (hámsters, conejos, hurón y gatos) más 1 VIP. Todas son de la Frutería.
- Se consiguen con boletos.
- **Nivel:** subir al nivel `n` cuesta 16,384 × n cuadritos. No tiene tope.
- **Velocidad de trabajo:** [0.5 + 10 × (n − 1) / (n + 38)] × (1 + 0.25 × estrellas), en cuadritos por segundo.
- **Para qué trabajan:** construyen objetos para el hogar y obras compartidas en comunidad.
- **Diamantes:** cada cierto tiempo sueltan diamantes (a veces oro). De 1 a 2 por vez al nivel 1, hasta 13 a 15 al nivel 50. Las raras sueltan menos seguido.
- **Pendiente:** un bono de cada mascota para el edificio (acordado, sin definir).

| Rareza | Cuántas | Probabilidad | Piezas por estrella | Piezas para 5 estrellas |
|---|---|---|---|---|
| Común | 2 | 50% | 5 | 25 |
| Poco común | 3 | 28% | 4 | 20 |
| Rara | 3 | 14% | 3 | 15 |
| Épica | 1 | 6% | 2 | 10 |
| Mítica | 1 | 2% | 1 | 6 |

La primera pieza consigue la mascota. Llenar las 10 pide 171 piezas.

## 10. Orbes (una bola especial por piso)

Cada orbe mejora solo su piso. Su nivel se ve en la armadura que lo rodea.

| Nivel | Veces que hay que sacarlo | Producción extra |
|---|---|---|
| Cristal | 1 | +10% |
| Dorado | 3 | +15% |
| Arcoíris | 6 | +20% |
| Cósmico | 10 | +25% |

Cada piso tiene un efecto distinto, pero en promedio dan lo mismo:
- **Lluvia:** cada 2 minutos, un rato de cosechas dobles.
- **Riego:** cada cosecha adelanta a las parcelas vecinas, en cadena.
- **Brote:** la siguiente figura nace empezada.
- **Milagro:** rara vez cosecha todo el piso a la vez.

## 11. Boletos (gacha)

**Hoy:**
- Se gana 1 por cada 3 figuras completadas en un piso nuevo, más los de misiones.
- Salen unos 101 en los 10 pisos. Rehacer un piso no da boletos.
- Cada boleto da 1 pieza de mascota **y** 1 orbe.
- El primer boleto siempre da la primera mascota, y las 3 primeras son distintas.
- No hay boletos diarios.

**Propuesta en discusión (todavía no decidida):**
- Cada boleto da un solo premio: 70% mascota, 30% orbe.
- Máximo 3 orbes seguidos.
- Si pasan 20 boletos de mascota sin una nueva, sale una.
- Orbes con 5 estrellas (2 repetidos por estrella) y nivel que sube con las cosechas de su piso.
- 3 boletos diarios (regalo o anuncio opcional).
- 5 mascotas nuevas por etapa: 2 comunes, 1 poco común, 1 rara y 1 épica o mítica.

## 12. Lo demás

- **Potenciadores (3 minutos):** se ofrecen en pantalla. Hora punta (llegan el doble de compradores), Fiebre del oro (oro ×2), Superproducción (velocidad ×2), Lluvia de oro (unos 5 minutos de ingresos de golpe) y Construcción (mascotas ×2). Hoy son gratis; la idea es ligarlos a anuncios opcionales.
- **Sin estar en el juego:** se gana al 50%, hasta 8 horas.
- **Hogar:** se decora con construcciones que cuestan de 25 a 1,750 diamantes y que las mascotas levantan.
- **Comunidad:** varios jugadores construyen obras en pixel art con sus mascotas.
- **Amigos:** se agregan con un código, se visitan y se mandan regalos.

## 13. Ritmo medido hoy

Simulación de un jugador que juega sin parar, compra bien y no usa potenciadores. Son aproximados.

| Vuelta (entre cada Florecer) | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|
| Horas | 2.5 | 4.3 | 6.5 | 10 | 18 | 20 | 34 | 54 | 66 |

- Las vueltas 1 a 3 se midieron hoy; las 4 a 9, en una simulación anterior cercana.
- Llegar al piso 10 son unas 215 horas de juego.
- Meta deseada por vuelta: entre 2.5 y 4.5 horas.
- En la vuelta 3 hay esperas de hasta 80 minutos entre una misión y otra.

## 14. Reglas de diseño

- Juego incremental pensado para no terminar, creciendo con más pisos, productos y mascotas.
- Sin mecánicas nuevas: hay que mejorar con lo que ya existe.
- Anuncios siempre opcionales, nunca forzados.
- Un solo desarrollador; es su primer videojuego. Dibujar una etapa completa le toma alrededor de un día.
- Meta: que alguien se entretenga una hora solo mejorando bolas, completando figuras y desbloqueando pisos.

## 15. Problemas conocidos

1. **Figuras cada vez más grandes.** En el piso 100 la mayor mediría 2,556 × 2,556 (6.5 millones de cuadritos).
2. **Vueltas cada vez más largas.** Crecen cerca de 1.5 veces cada una; el piso 100 sería inalcanzable.
3. **El precio sube más rápido que la ganancia** (1.25 contra 1.15 por producto), y la diferencia se acumula piso tras piso.
4. **Los boletos se acaban.** Hay unos 101 y las mascotas piden 171 piezas.
5. **Florecer 99 veces** para ver el piso 100.

## 16. Preguntas para ti

1. ¿Cómo estructurarías el crecimiento para que sea infinito sin que las figuras ni las esperas se vuelvan imposibles? Por ejemplo, ¿cada etapa debería reiniciar el tamaño de las figuras?
2. ¿Qué fórmulas de precio, ganancia y bono de prestigio propones para que cada vuelta dure entre 2.5 y 4.5 horas?
3. ¿Cuándo debería desbloquearse un piso: con un Florecer por piso, varios pisos por Florecer o de otra forma?
4. ¿Qué capas de progreso (prestigio, estrellas, niveles) bastan para meses de juego sin agregar mecánicas nuevas?
5. ¿Cómo equilibrarías los boletos: cuántos al día, probabilidades, garantías y mascotas por etapa?
6. ¿Qué debe pasar cuando el jugador llega al final del contenido publicado?
7. ¿Qué metas pondrías para los primeros 10 minutos, la primera hora, el primer día, la primera semana y el primer mes?

Responde con fórmulas concretas, una tabla de ritmo esperado y los riesgos de tu propuesta.
