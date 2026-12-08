# BounceBall

Juego incremental bilingüe para Android con Flutter y Flame. La frutería reúne seis frutas, desde la cereza de 24 × 24 hasta la piña de 84 × 84. Desde el menú lateral puedes cambiar el balance, consultar el álbum y reiniciar la partida.

El primer piso es una frutería con seis parcelas. Los hitos de 5, 10, 15, 25, 50, 75 y 100 bolas equivalentes dan multiplicadores de pigmento de ×2 a ×8. El 20 % del bono extra se aplica al oro por defecto. El multiplicador de venta empieza en ×20 y gana cinco puntos por hito, un valor editable en Ajustes. Al llegar a 100 equivalentes quedan diez bolas dobles de fuerza 10. Las compras siguientes agregan una bola de fuerza 10. A 1,000 equivalentes quedan diez de fuerza 100. La velocidad sigue las mejoras de la parcela.

Cada fruta da una bola especial del mismo color a los 100, 1,000 y siguientes saltos por diez. En la mitad inferior de Mejoras, las bolas especiales y las blancas avanzan el fondo del piso en una parcela vertical. Completar el fondo y los dibujos del piso abre el siguiente. El piso 2 incluye una verdulería inicial con zanahoria. Los dibujos y el fondo conservan su progreso al guardar.

Los clientes, camiones y barcos aparecen en una sola fila ordenada por llegada. Se atiende el pedido completado más antiguo. Los clientes usan los lugares comprados y piden de 1 a 20 frutas. Hay hasta cinco camiones y cinco barcos por piso. Los camiones piden de 21 a 100 frutas y su intervalo mínimo es de 30 segundos. Al acumular el máximo de un pedido de camión de un producto se desbloquean sus barcos, con pedidos de 101 a 500 frutas. Los barcos llegan cada 180 segundos y su mejora resta 15 segundos hasta un mínimo de 60.

## Ejecutar y verificar

```sh
flutter pub get
flutter run
flutter analyze
flutter test
```

## Agregar imágenes

1. Guarda el PNG dentro de `artwork/` con píxeles opacos y fondo transparente.
2. Agrega una ficha a `artwork/catalog.json`, siguiendo el ejemplo del limón. Usa un ID único para la imagen y otro por pigmento. La lista `campaign` ordena los productos de la frutería.
3. Ejecuta `./tool/generate_artwork_catalog.ps1` en Windows con Dart en el PATH. El generador valida los colores del PNG y actualiza el catálogo que consume el juego.

Conserva los IDs al reordenar las obras o editar sus nombres visibles. El guardado usa los IDs para reconocer la obra activa, las completadas y el avance de cada pigmento.

## Agregar pisos

Registra una `FloorDefinition` al final de `defaultFloorCatalog` en `lib/floor_catalog.dart`. Define un ID, los nombres localizados, los productos en orden con `artworkById`, el número de columnas y, opcionalmente, un fondo registrado en `pubspec.yaml`. La cantidad de filas se calcula según los productos. La última obra de un piso abre el siguiente y los puestos anteriores continúan produciendo.

Por defecto, cada producto continúa el tramo de precios del anterior, también al cruzar de piso. Puedes fijar otro punto de partida con `economyStartTier` al balancear un piso nuevo. La curva de catálogo parte de 4 monedas en la cereza y se multiplica por 1.6 por producto. El precio de entrada de cada parcela toma como referencia la próxima bola de la parcela anterior con un mínimo igual al precio de catálogo y un techo de doce veces ese precio. La referencia se guarda con la partida. Desde el menú lateral, en **Ajustes del juego → Precios en monedas**, puedes editar el multiplicador de compra, que empieza en 1.20 para todas las frutas. Desde la undécima compra, la curva sube con el 45 % del exponente por compra. El valor por rebote escala por producto y por el precio de entrada guardado.

## Ajustar ganancias

En **Ajustes del juego → Oro por rebote** puedes ajustar el valor base, los aumentos por compra y por producto, y cuánto del bono de hitos y del sobreprecio de apertura llega al oro. Los valores iniciales son 1 moneda por rebote inicial, 0.0005 monedas extra por compra, ×1.10 de recompensa por producto y 0 % del bono de hitos y 50 % del sobreprecio de apertura aplicados al oro. El porcentaje del bono de hitos conserva el multiplicador de pigmentos.

En **Venta de frutas**, el precio por unidad es el oro por rebote de una bola sin fusionar de la parcela multiplicado por el multiplicador de venta (×20 por defecto) y redondeado hacia arriba a monedas enteras. La venta total es ese precio por la cantidad del pedido.

## Simular precios de bolas de color

Con las dependencias instaladas, ejecuta `dart tool/simulate_ball_prices.dart 16`. El argumento es el número de semillas por combinación de precios y hábitos de compra. El simulador usa las mismas colisiones y economía que el juego, con pasos de 50 ms. Devuelve la mediana y el percentil 90 de la primera compra y de los tiempos para completar la cereza, el limón y la manzana verde. El CSV compara multiplicadores de compra de 1.30, 1.40 y 1.60.


