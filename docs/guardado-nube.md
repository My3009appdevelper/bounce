# Guardado de progreso en la nube

## Fuentes y sincronización

`SaveStore` conserva el guardado local y permite jugar sin conexión. Escribe
una copia nueva cada 15 segundos mientras el juego está activo, además de
guardar después de las acciones que modifican progreso. El guardado remoto es
un respaldo sincronizado, no reemplaza el almacenamiento local.

Una cuenta anónima no sube partidas. Al vincular Google por primera vez, la
partida local se crea en `public.game_saves`. Al ingresar a una cuenta que ya
existe, el juego siempre pregunta cuál progreso conservar, aunque el progreso de
este dispositivo esté vacío. Solo restaura la nube sin preguntar cuando este
dispositivo ya había sincronizado esa misma cuenta. Si ambos lados cambiaron
desde la última sincronización, el juego también pregunta antes de reemplazar
el otro guardado.

Flutter busca cambios al vincular o cambiar de cuenta, al volver a la app, al
pasar a segundo plano, al pulsar **Sincronizar ahora** en Perfil y cada minuto
mientras el juego está activo. El autosync normal se limita a una revisión por
minuto. Una vinculación, reanudación de la app o sincronización manual puede
comprobar cambios antes. Un error de red no impide jugar y no borra el archivo
local.

El perfil `BOUNCE_PROFILE=laboratory` usa la misma sincronización que el normal.
Sus presets (oro, frutas y mascotas desbloqueadas) se suben a la cuenta a la que
esté vinculado, así que para el laboratorio conviene una cuenta de Google de
prueba y no la personal.

## Cuentas, vínculos y nombre

- Un jugador es una cuenta de Supabase (`auth.users`). Su `id` identifica su
  perfil, su partida y sus contribuciones de Comunidad.
- Vincular Google a un invitado usa `linkIdentity`. El `id` no cambia, así que
  nunca se crea un jugador nuevo al vincular.
- Un solo botón, **Continuar con Google** (en Perfil y en la invitación),
  decide solo: si la cuenta de Google
  es nueva, se vincula al jugador actual. Si ya pertenece a otro jugador,
  Supabase devuelve `identity_already_exists` al volver a la app y el juego
  entra con esa cuenta sin preguntar antes. Después aparece la elección de
  progreso.
- Entrar con Google a una cuenta que ya existe cambia de jugador. Las cuentas
  no se combinan, ni automática ni manualmente. Si esa cuenta tiene partida, el
  jugador elige entre **Guardado local** y **Progreso de la nube**, aunque el
  progreso de este dispositivo esté vacío. Cada cuadrado muestra sus monedas y
  obras, y el diálogo no se puede cerrar: hay que elegir una opción. Si elige la
  nube, el progreso de este dispositivo se reemplaza. Si la cuenta no tiene
  partida y este dispositivo tiene progreso, ese progreso se sube a ella. Al
  entrar, también se cierran las otras sesiones de esa cuenta (ver «Otra sesión
  abierta»). Si este dispositivo está vacío, «Guardado local» deja la nube en
  cero: es una elección válida, empezar de cero.
- Al entrar a una cuenta de Google que ya tiene jugador, el celular guarda una
  clave de salida mientras todavía es invitado. Las mascotas no cambian en ese
  momento.
  - Con «Progreso de la nube», el servidor marca al invitado como desactivado
    (tabla `guest_exits`, columna `deactivated_at`), regresa sus mascotas y
    guarda quién lo reemplazó (`replaced_by`).
  - Con «Guardado local» no se marca. Sus mascotas paran solas al terminar su
    plazo, como máximo 24 horas.
  - Si no hay red al elegir la nube, la marca queda pendiente y se reintenta en
    la siguiente sincronización.
  - Si se cancela el cambio de cuenta, la clave queda sin marcar y se reemplaza
    en el siguiente cambio.
  - Migración `supabase/migrations/20261215223000_guest_exit_marking.sql` aplicada
    al proyecto.
- La invitación a vincular aparece una sola vez por dispositivo, un minuto
  después del primer arte completado. Si el arte ya estaba completado al abrir
  la app, aparece un minuto después de abrirla. Solo aparece mientras la cuenta
  no esté vinculada. Se recuerda en `link-prompt.json`, así que aunque el
  jugador la cierre no vuelve a aparecer en este dispositivo.
- El nombre público es `profiles.username`. Solo cambia con
  `update_my_profile`, cuando el jugador pulsa **Guardar nombre**. Al vincular
  Google, el campo se rellena con el primer nombre de Google como sugerencia,
  nunca con el nombre completo. No se guarda hasta que el jugador lo confirme.
  Tiene un máximo de 24 caracteres.
- Una cuenta de invitado también puede renombrarse y acumular contribuciones.
  Esas contribuciones quedan en su `id`, así que se conservan al vincular Google.

Probado en dispositivo: después de vincular, la sesión ya no es anónima y las
reglas de `game_saves` permiten la primera subida.

## Cerrar sesión

**Cerrar sesión solo existe en el laboratorio** (`DevelopmentProfile.isLaboratory`):
es el último botón de Acciones en el menú lateral. Los jugadores no lo tienen:
para empezar de cero un invitado desinstala el juego, pero con una cuenta de
Google la partida vuelve de la nube al reinstalar (borrar la cuenta quedaría como
función aparte; Google Play la exige si la app permite crear cuentas). El botón
del laboratorio pide confirmación:

- Invitado: avisa que se perderá el progreso de este dispositivo.
- Google: avisa que la partida queda en la nube y que se puede volver a entrar
  con esa cuenta.

Las mascotas de Comunidad se tratan así:

- Invitado: regresan todas. Dejan de generar y el avance ya ganado queda en el
  servidor. Si no hay red, no se cierra la sesión.
- Google: no regresan. Siguen trabajando en el servidor hasta su hora de
  regreso.

Con una cuenta de Google, primero se guarda en la nube. Si no se puede guardar,
no se cierra la sesión. Después el juego:

1. Termina la sesión de Supabase en este dispositivo (`signOut` local).
2. Borra el progreso local, las distribuciones de Home (`home-layouts/`) y
   `player-save-sync.json`.
3. Empieza una partida nueva como invitado, igual que reiniciar.

La cuenta de Google del teléfono no cambia y la cuenta anterior conserva su
partida en la nube. El token anterior no se revoca en el servidor: el cierre es
solo de este dispositivo.

## Otra sesión abierta

Google Play Games no limita una cuenta a un solo dispositivo; la regla vive en
Supabase. Se separa la cuenta (vinculada en todos los celulares) de "quién juega
ahora": solo un celular es el **dispositivo activo**, el último que abrió el
juego. Es el mismo patrón que usan otros servicios de guardado en la nube.

- Cada instalación tiene un id aleatorio (`device-id.txt`, `DeviceIdentity`). Se
  manda en el header `x-device-id` de todas las peticiones a Supabase.
- Al abrir el juego ya vinculado, o al vincular/entrar a una cuenta con el juego
  abierto, el celular llama a `claim_active_device` en su primera sincronización
  y pasa a ser el activo. Sin red falla y se reintenta al volver la red.
- En cada sincronización posterior (cada 60 s, al volver de segundo plano) llama
  a `check_active_device`. Si otro celular tomó el lugar, el juego se pausa y sale
  una ventana sin salida con un solo botón, "Cerrar juego"
  (`SystemNavigator.pop()`). **No se cierra la sesión de Google**: al abrir otra
  vez, ese celular toma de nuevo el lugar, sincroniza y baja lo más nuevo de la
  nube sin preguntar (su progreso coincide con la última sincronización).
- El servidor también rechaza guardados de un celular que no es el activo
  (`private.active_user_session()` compara `x-device-id` con
  `private.active_devices`; error 42501). Cubre la partida en la nube y las
  funciones de Comunidad y perfil. Las lecturas y los invitados no cambian. Un
  celular con una versión vieja del juego (sin el header) no puede guardar en la
  nube de una cuenta que ya tiene dispositivo activo.
- Además, `active_user_session()` exige que el `session_id` del token exista en
  `auth.sessions` (migración `20261216030000_active_session_checks.sql`).
- Migración del dispositivo activo: `20261216050000_active_device_lock.sql`,
  aplicada al proyecto.

Cuando un celular abre el juego ya vinculado y `claim_active_device` responde
`true` (antes había otro celular activo), la nube manda: si el progreso cambió en
los dos lados y este celular ya había sincronizado esa cuenta, se baja lo de la
nube sin preguntar. Antes se guarda una copia de lo de este celular en
`player-save-backup-<fecha>.json` (se conservan las últimas 3; todavía no hay
pantalla para recuperarlas). Si solo cambió un lado, se sincroniza como siempre.
Migración: `20261216060000_claim_reports_takeover.sql`, aplicada al proyecto.

Si en "Elige tu progreso" se elige el progreso de este dispositivo, la partida de
la nube se reemplaza, pero las mascotas que la cuenta tenía trabajando en
Comunidad viven en el servidor (`private.community_pet_assignments`). Por eso,
tras guardar, se regresan las que esa partida no tiene desbloqueadas
(`CommunityInventory.recallUnownedPets`). Las que sí tiene se quedan como están.

Cuando el juego regresa mascotas por su cuenta (cerrar sesión, cambiar de cuenta,
eliminar al invitado), el lugar en la sala se libera al instante: el servidor lo
hace en `finish_guest_exit` y la app llama a `leave_community_room`. Un retiro
manual conserva el lugar el plazo habitual (`reservation_seconds`, 90 s). La sala
y su avance se quedan hasta completarse o vencer (7 días).

"Elige tu progreso" (nube o local) sale como siempre al entrar a una cuenta de
Google que ya existe, cuando el progreso del dispositivo y el de la nube son
distintos. Sin internet se juega local, y al volver la red se sincroniza con las
reglas de siempre (si solo cambió un lado, se actualiza el otro sin preguntar).
Ya no se cierran las sesiones de los otros celulares (`signOut(scope: others)`).
Si una versión vieja del juego lo hace, el celular afectado sale con la misma
ventana "Cerrar juego" (`SignOutReason.sessionExpired`).

## Reiniciar partida

- Invitado: borra oro, mejoras, bolas, pigmentos, álbum y las distribuciones de
  Home de este dispositivo. Las mascotas asignadas a Comunidad siguen
  vinculadas a la cuenta. Si hay mascotas trabajando, no hace nada y no avisa.
- Google: funciona igual que Cerrar sesión. La partida queda guardada en la nube
  y el dispositivo empieza como jugador nuevo. Si no se puede guardar en la nube,
  no reinicia.
- El reinicio de laboratorio no borra las distribuciones.

## Control de concurrencia y seguridad

`game_saves.revision` se compara al actualizar. El cliente solo actualiza la
fila propia si todavía conserva la revisión que leyó, y la revisión aumenta de
una en una. Una inserción inicial intenta crear la fila con revisión 1. Si otro
dispositivo la creó a la vez, Flutter vuelve a leer el estado y resuelve la
colisión sin sobrescribir silenciosamente.

La migración `20261215074302_game_save_owner_writes.sql` habilita `INSERT` y
`UPDATE` para el rol `authenticated` y agrega políticas RLS que requieren
`user_id = auth.uid()` y una sesión no anónima. No concede permisos para borrar
filas. El trigger valida el avance de revisión y actualiza `updated_at`.
Flutter usa la clave pública de Supabase y no contiene una `service_role`.
La migración ya está aplicada al proyecto remoto Bounce. La tabla permanecía
sin filas después del cambio, por lo que no se insertó ni modificó ninguna
partida durante la implementación.

## Estructura del snapshot

El snapshot usa `format: "bounce_factory_player_save"` y `schema_version: 1`,
independientes de la versión del archivo local. El JSON completo conserva las
tres distribuciones fijas de Home. El siguiente ejemplo omite sus escenas y
los puestos de fruta:

```json
{
  "format": "bounce_factory_player_save",
  "schema_version": 1,
  "progress": {
    "coins_tenths": "0",
    "lifetime_earned_tenths": "0",
    "fruit_stands": [],
    "floor_upgrades": {},
    "background_cells": {},
    "canvas_progress_pixels": 0,
    "completed_artwork_ids": [],
    "current_artwork_id": "",
    "game_balance": {},
    "cargo_pricing_version": 5,
    "home_pet_construction_pixels": {},
    "home_object_construction_pixels": {},
    "materials": {},
    "pending_materials": {},
    "material_timers": {},
    "bought_buildings": {},
    "last_seen_ms": 0,
    "mission_claims": {},
    "gacha_tickets": 0,
    "pet_shards": {},
    "fruit_tickets_used": 0,
    "home_land_expansion_level": 0,
    "community_unlocks": [],
    "legacy_progress": {},
    "settings": {}
  },
  "home": {
    "selected_id": "home_layout_1",
    "layouts": []
  }
}
```

El oro se serializa como texto en décimas exactas. `coins_tenths` es el saldo
actual y `lifetime_earned_tenths` es el total histórico obtenido. Cada puesto
incluye inventario, ventas, compras adicionales de bolas, niveles de velocidad
y valor, y avance de producción. La primera bola de cada puesto se reconstruye
al restaurar. Los niveles de mascotas derivan de
`home_pet_construction_pixels`; `home_object_construction_pixels` conserva el
avance de desbloqueo de sus objetos. `home_land_expansion_level` conserva la
expansión del terreno de Home. `materials` (opcional) guarda los diamantes
(`{"diamante": n}`); si falta, vale 0. Las partidas con ramas, hojas, piedra,
madera o mineral se convierten al cargarlas, un diamante por cada uno.
`pending_materials`
(opcional) guarda los diamantes que cada mascota tiene listos en su globito de Home,
todavía sin recoger (id de mascota u objeto colocado -> material y cantidad). No se acumula: cada
mascota u objeto guarda como máximo uno. `material_timers` (opcional) guarda
los segundos que le faltan a cada mascota u objeto para su siguiente globito
(id -> segundos), para que cerrar el juego no reinicie la cuenta.
`bought_buildings` (opcional) guarda cuántas copias de cada construcción de la
Tienda compró el jugador (id -> entero). `last_seen_ms` (opcional) es la última
hora en que se jugó, para las ganancias sin estar; no cuenta para detectar
cambios entre la partida local y la de la nube. `mission_claims` (opcional) es
cuántas misiones reclamó en cada piso (id de piso -> entero) y `gacha_tickets`
(opcional) los boletos de misiones guardados. `pet_shards` (opcional) guarda
los pedazos juntados de cada mascota (id -> entero) y `fruit_tickets_used`
(opcional) cuántos boletos de frutas ya se gastaron.

## Datos que se regeneran o tienen otra autoridad

- Pedidos, líneas de clientes y vehículos se regeneran al cargar la partida.
- Salas, producción y asignaciones activas de mascotas en Comunidad pertenecen
  al estado remoto de Comunidad y se reconcilian al entrar.
- El nombre y el proveedor de acceso pertenecen a Auth y `profiles`.
- El catálogo de construcciones comunitarias es local
  (`lib/features/community/community_artwork_catalog.dart`): nombres,
  descripciones, imágenes, tamaños, escenarios y construcciones del hogar. En
  Supabase solo queda `community_artworks(id text, required_pixels, active)`,
  el id estable y el número que decide cuándo se completa una obra. Las
  imágenes se leen de `assets/`; no hay Supabase Storage para Comunidad.
- Los boosts (activos, enfriamientos, oferta pendiente y la ventana de ingresos
  de la Lluvia de oro, y la oferta propia de Mascotas para el boost de
  Construcciones) se guardan solo en el guardado local, en la clave
  opcional `boosts` del progreso, como segundos restantes de juego: con la app
  cerrada no avanzan ni caducan. No forman parte del snapshot de la nube, así
  que restaurar desde la nube los reinicia. La clave es opcional y no cambió
  `SaveStore.currentVersion`.
- Los pedidos exprés guardan su marca `express` en `marketTimeline`.
- Las construcciones locales (hoy, camas) las levantan las mascotas con sus px/s
  según su nivel. Cada mascota construye solo sus propios objetos, de a uno y
  en el orden del catálogo (`home_object_catalog.dart`); tener más objetos no
  le da más producción. Cada objeto puede tener su propio total de píxeles. La fórmula y sus números son balance del juego y viven en la
  app (`PetBalance`), sin depender de internet. Supabase usa la misma fórmula
  (`private.community_pet_rate`, valores en `community_settings`) solo para
  contar el trabajo en Comunidad con la app cerrada. Al cambiar el balance hay
  que editar `PetBalance` y una migración a la vez; el test
  `pet_rate_balance_test.dart` comprueba que coincidan.
- Los boosts comunitarios (los de la sala compartida) los decide el servidor, no
  el guardado local: tabla `community_room_boosts` y reglas en
  `supabase/migrations/20261216040000_community_boosts.sql`. Un jugador activo
  de la sala puede activar uno (RPC `activate_community_boost`, con
  `request_id` para reintentar sin duplicar). Dura 30 minutos, hay 20 minutos
  de espera por jugador y sala, tope de 12 por jugador cada 24 horas y máximo
  20 a la vez por sala. El multiplicador de la sala es `1 + curva[n]` con `n`
  boosts activos (x2.0 con uno, x2.9 con diez, x4.9 con veinte); la curva, la
  duración y los límites se editan en `community_settings` (`boost_*`). La
  liquidación (`settle_community_progress`) corta los tramos donde un boost
  empieza o termina, y la producción extra se acredita a los dueños de las
  mascotas igual que la normal; quien activa el boost solo suma una "ayuda".
  El cliente solo muestra el estado que entrega `get_community_room`
  (`boost_multiplier`, `active_boosts`, `my_boosts`). `boost_requires_receipt`
  está apagado: cuando haya SDK de anuncios se enciende y se valida el recibo
  en el servidor. Pruebas SQL en `supabase/tests/community_boosts.sql`.

## Límites que requieren una versión futura

El lector valida estrictamente la versión 1. Si una futura versión del juego
no reconoce una versión de snapshot, no debe restaurarla ni sobrescribirla. La
migración de datos entre versiones deberá implementarse y probarse antes de
cambiar `schema_version`.

Probado en dispositivo: vincular una cuenta nueva y entrar a una cuenta
existente. Pendiente: elegir **Guardado local** al entrar, cerrar sesión, reiniciar con
una cuenta de Google, cerrar la otra sesión abierta y el selector de cuenta de Google (`prompt=select_account`). Las pruebas automatizadas
verifican las decisiones de sincronización y los conflictos.
