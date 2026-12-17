# BounceBall

Juego incremental bilingüe para Android con Flutter y Flame. La frutería reúne seis frutas, desde la cereza de 24 × 24 hasta la piña de 84 × 84. Desde el menú lateral puedes cambiar el balance, consultar el álbum y reiniciar la partida.

El primer piso es una frutería con seis parcelas. Los hitos de 5, 10, 15, 25, 50, 75 y 100 bolas equivalentes dan multiplicadores de pigmento de ×2 a ×8. El 20 % del bono extra se aplica al oro por defecto. El multiplicador de venta empieza en ×20 y gana cinco puntos por hito, un valor editable en Ajustes. Al llegar a 100 equivalentes quedan diez bolas dobles de fuerza 10. Las compras siguientes agregan una bola de fuerza 10. A 1,000 equivalentes quedan diez de fuerza 100. La velocidad sigue las mejoras de la parcela.

## Organización del proyecto

- `lib/main.dart` inicializa Flutter y arranca la aplicación. `lib/app/` configura el `MaterialApp` raíz; la pantalla de fábrica vive en `lib/features/factory/presentation/`.
- `lib/core/` agrupa configuración, servicios, almacenamiento local, formato y tema.
- `lib/features/` organiza fábrica, hogar, mercado, mascotas, ajustes, boosts, comunidad y escenarios por funcionalidad.
- `lib/shared/` contiene arte, renderizado y widgets reutilizados entre funcionalidades.
- `lib/shared/widgets/` reúne la interfaz reutilizable: carteles, botones de madera, emblemas, indicadores circulares y barras de progreso. `BounceDialog` y `BounceAlertDialog` comparten el fondo de césped sombreado; los diálogos de alerta usan títulos de madera y `WoodPlaqueDialogButton` para sus acciones.
- `test/` refleja la organización de `features/` y `shared/`.
- `assets/images/` separa fondos, frutas, mascotas, parcelas, árboles, interfaz, vehículos y marcos. `assets/source/` conserva imágenes fuente y archivos heredados fuera del paquete de la app. `assets/scenarios/` contiene los datos de escenarios.
- `tool/` contiene generadores, simuladores, auditorías y reportes. `.local/` guarda respaldos e insumos locales y está excluida de Git.

Cada fruta da una bola especial del mismo color a los 100, 1,000 y siguientes saltos por diez. En la mitad inferior de Mejoras, las bolas especiales y las blancas avanzan el fondo del piso en una parcela vertical. Completar el fondo y los dibujos del piso abre el siguiente. El piso 2 incluye una verdulería inicial con zanahoria. Los dibujos y el fondo conservan su progreso al guardar.

Los clientes, camiones y barcos aparecen en una sola fila ordenada por llegada. Se atiende el pedido completado más antiguo. Los clientes usan los lugares comprados y piden de 1 a 20 frutas. Hay hasta cinco camiones y cinco barcos por piso. Los camiones piden de 21 a 100 frutas y su intervalo mínimo es de 30 segundos. Al acumular el máximo de un pedido de camión de un producto se desbloquean sus barcos, con pedidos de 101 a 500 frutas. Los barcos llegan cada 180 segundos y su mejora resta 15 segundos hasta un mínimo de 60.

## Ejecutar y verificar

```sh
flutter pub get
flutter run
flutter analyze
flutter test
```

### Perfil laboratorio (solo desarrollo)

Para probar rápidamente la economía, las bolas especiales y las mascotas sin
alterar la partida normal, ejecuta el juego con un guardado local separado:

```powershell
flutter run -d <id-del-MuMu> `
  --dart-define-from-file=env/development.json `
  --dart-define=BOUNCE_PROFILE=laboratory
```

El perfil laboratorio se guarda en su propio directorio y la partida normal
conserva el suyo. Una partida nueva de laboratorio comienza con el progreso
normal desde cero. El perfil solo funciona en builds `debug`; los builds de
producción siempre usan la partida normal.

En el laboratorio, la compra automática revisa cada 100 ms las bolas de las
frutas disponibles y las mejoras de mercado. Compra la opción asequible más
barata; si elige una bola, intenta comprar hasta 10 seguidas en esa fruta,
deteniéndose cuando el saldo ya no alcance. El botón de pausa en la barra
superior detiene y reanuda las compras. El botón de rayo activa o desactiva la
reclamación automática de las ofertas de boosts; los boosts ya activos conservan
su duración cuando se desactiva. Esta opción inicia apagada.
Desde el menú lateral se puede reiniciar el laboratorio desde cero o cargar un
perfil con todas las frutas desbloqueadas, 10 millones de oro y niveles de
mascotas descendentes según el orden del catálogo. Ambos perfiles activan la
automatización. La partida normal y los registros locales de reservas
comunitarias se conservan.

### Construcciones comunitarias

En **Gestionar mascotas**, elige las mascotas desbloqueadas en Hogar que
quieres enviar a la obra. Una mascota puede trabajar en una sola obra a la vez.
Puedes retirarla antes del plazo. También regresa cuando vence su asignación
o se completa la obra.

Las diez mascotas usan el mismo balance y el mismo lienzo de 128 × 128 píxeles.
El nivel de Hogar sube con los rebotes de las bolas especiales mientras la
mascota está seleccionada: el nivel 1 requiere 16,384 píxeles acumulados y cada
nivel siguiente requiere 16,384 píxeles adicionales por cada nivel alcanzado.
La tarifa comunitaria actual es `0.50 + 10 × (nivel − 1) / (nivel + 38)` px/s:
0.50 en nivel 1, 0.75 en nivel 2, 2.375 en nivel 10 y 5.50 en nivel 40; se
acerca a 10.50 px/s en niveles muy altos. La especie no agrega un multiplicador
propio. Supabase deriva el nivel desde el progreso enviado, calcula la tarifa y
acumula la producción. Cada asignación dura como máximo 24 horas, termina antes
si concluye la obra y actualiza la tarifa cuando se sincroniza un nuevo nivel.
Flutter conserva una copia local de las asignaciones por usuario para ocultar
las mascotas en Hogar sin conexión y la reconcilia con Supabase al recuperar la
conexión y periódicamente mientras haya mascotas trabajando.

### Cuenta y perfil social

El juego inicia con una cuenta anónima de Supabase. Desde **Perfil**, el jugador
puede vincular Google con `linkIdentity`, conservando el mismo identificador y
la partida asociada. El nombre público se guarda en `public.profiles.username`
y es el que consulta la clasificación de Comunidad; cambiar el nombre no publica
el correo electrónico.

Para habilitar Google, configura el proveedor en **Supabase → Authentication →
Sign In / Providers**, activa el enlace manual de identidades y agrega
`bouncefactory://auth-callback/` a las URL de redirección permitidas de Auth.
En Google Cloud, registra como URI de redirección autorizada la callback de
Supabase `https://<project-ref>.supabase.co/auth/v1/callback`. El cliente y el
secreto OAuth de Google se guardan en Supabase; no deben agregarse a Flutter.
Android declara el esquema `bouncefactory` en su manifiesto. Si se cambia la
callback, define `AUTH_REDIRECT_URL` al compilar y registra esa misma URL en
Supabase. El repositorio actual no contiene un target iOS.

### Home y distribuciones

La navegación principal incluye **Edificio**, **Mascotas**, **Home** y
**Comunidad**. Home reutiliza el editor de escenarios con un lienzo fijo de
2560 × 2560 y tres distribuciones guardadas por perfil. Cada distribución
conserva su terreno, objetos y posiciones; el selector recuerda cuál quedó
activa. La cámara inicia en zoom 1 y permite de 0.5 a 1.5. La configuración
solo cambia el fondo. El constructor ofrece las construcciones comunitarias
que el jugador ya desbloqueó; los diseños se guardan localmente junto al perfil
de partida, con almacenamiento independiente para el laboratorio.
El contrato versionado del respaldo de progreso está en
[`docs/guardado-nube.md`](docs/guardado-nube.md); la sincronización remota aún
espera permisos de escritura por jugador en Supabase.

## Agregar imágenes

1. Conserva las fuentes editables dentro de `artwork/` y coloca la imagen WebP final en `assets/images/fruits/`.
2. Agrega una ficha a `artwork/catalog.json`, siguiendo el ejemplo del limón. Usa un ID único para la imagen y otro por pigmento. La lista `campaign` ordena los productos de la frutería.
3. Ejecuta `./tool/generate_artwork_catalog.ps1` en Windows con Dart en el PATH. En la ficha, `size` es la cuadrícula del juego (un `size` de 12 se completa en 12×12), sin importar la resolución de la imagen, que solo debe ser cuadrada. El generador lo comprueba y actualiza `lib/shared/artwork/catalog_data.dart`.

Conserva los IDs al reordenar las obras o editar sus nombres visibles. El guardado usa los IDs para reconocer la obra activa, las completadas y el avance de cada pigmento.

## Agregar pisos

Registra una `FloorDefinition` al final de `defaultFloorCatalog` en `lib/features/factory/catalog/floor_catalog.dart`. Define un ID, los nombres localizados, los productos en orden con `artworkById`, el número de columnas y, opcionalmente, un fondo registrado en `pubspec.yaml`. La cantidad de filas se calcula según los productos. La última obra de un piso abre el siguiente y los puestos anteriores continúan produciendo.

Por defecto, cada producto continúa el tramo de precios del anterior, también al cruzar de piso. Puedes fijar otro punto de partida con `economyStartTier` al balancear un piso nuevo. La curva de catálogo parte de 4 monedas en la cereza y se multiplica por 1.6 por producto. El precio de entrada de cada parcela toma como referencia la próxima bola de la parcela anterior con un mínimo igual al precio de catálogo y un techo de doce veces ese precio. La referencia se guarda con la partida. Desde el menú lateral, en **Ajustes del juego → Precios en monedas**, puedes editar el multiplicador de compra, que empieza en 1.20 para todas las frutas. Desde la undécima compra, la curva sube con el 45 % del exponente por compra. El valor por rebote escala por producto y por el precio de entrada guardado.

## Ajustar ganancias

En **Ajustes del juego → Oro por rebote** puedes ajustar el valor base, los aumentos por compra y por producto, y cuánto del bono de hitos y del sobreprecio de apertura llega al oro. Los valores iniciales son 1 moneda por rebote inicial, 0.0005 monedas extra por compra, ×1.10 de recompensa por producto y 0 % del bono de hitos y 50 % del sobreprecio de apertura aplicados al oro. El porcentaje del bono de hitos conserva el multiplicador de pigmentos.

En **Venta de frutas**, el precio por unidad es el oro por rebote de una bola sin fusionar de la parcela multiplicado por el multiplicador de venta (×20 por defecto) y redondeado hacia arriba a monedas enteras. La venta total es ese precio por la cantidad del pedido.

## Pedidos mayoristas

Los pedidos de auto usan por defecto un rango de 50 a 500 frutas. Los pedidos
de camión llegan después del máximo del auto y pueden alcanzar 12,000 frutas.
Los vehículos avanzados desbloquean el prefijo del catálogo según su nivel: en
el nivel 1 solo pueden pedir la primera fruta, en el nivel 2 las dos primeras
y así sucesivamente. La cantidad de líneas crece respetando la capacidad de la
línea completa: con cuatro pedidos abiertos, el nivel 2 permite como máximo
tres pedidos de la primera fruta y uno de la siguiente; desde el nivel 3 una
fruta no puede ocupar más de dos pedidos abiertos. Un reparto ponderado da
prioridad a las primeras frutas sin bloquear las posteriores. Actualmente hay
nueve niveles, por lo que se desbloquean las primeras nueve frutas y hasta
cuatro líneas por pedido; la misma fórmula queda preparada para quince niveles
y quince frutas. Su capacidad por fruta parte de la base mínima y escala hasta
la base máxima de cada vehículo. La nave espacial crece hasta un máximo
configurable de 1,000 millones de frutas en su último nivel. El pedido puede
superar el inventario actual y queda esperando la producción necesaria.

Las mejoras de llegada, desbloqueo de vehículos, cola y vehículos avanzados
usan una curva inicial más accesible y un crecimiento más suave. Estos cambios
no modifican el precio de las bolas, el oro por rebote ni el multiplicador de
venta.

En **Ajustes del juego**, los parámetros están agrupados como **Resumen del mercado**,
  **Características**, **Economía y oro**, **Venta de frutas** y **Precios de bolas**.
  Clientes, autos, camiones y vehículos avanzados comparten una tabla visual y
  sus celdas abren un diálogo para editar los parámetros reales de cada familia.
  Las bolas blancas se conservan en el modelo para compatibilidad con partidas
  existentes, pero ya no se muestran como ajuste. Los vehículos avanzados parten de
  260, 305, 350, 395 y 440 segundos para tren, avión, crucero, cohete y nave
  espacial. Sus reducciones por mejora son de 30, 35, 40, 45 y 50 segundos y
  alcanzan mínimos independientes de 20, 25, 30, 35 y 40 segundos,
  respectivamente, al completar nueve niveles. Las bases de precio son 1m, 100m,
  10b, 100b y 1t, respectivamente; la nave usa el máximo de pedido configurado
  en **Vehículos avanzados**.

## Simular precios de bolas de color

Con las dependencias instaladas, ejecuta `dart tool/simulate_ball_prices.dart 16`. El argumento es el número de semillas por combinación de precios y hábitos de compra. El simulador usa las mismas colisiones y economía que el juego, con pasos de 50 ms. Devuelve la mediana y el percentil 90 de la primera compra y de los tiempos para completar la cereza, el limón y la manzana verde. El CSV compara multiplicadores de compra de 1.30, 1.40 y 1.60.


