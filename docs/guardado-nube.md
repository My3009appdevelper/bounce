# Guardado de progreso en la nube

## Fuentes y sincronización

`SaveStore` conserva el guardado local y permite jugar sin conexión. Escribe
una copia nueva cada 15 segundos mientras el juego está activo, además de
guardar después de las acciones que modifican progreso. El guardado remoto es
un respaldo sincronizado, no reemplaza el almacenamiento local.

Una cuenta anónima no sube partidas. Al vincular Google por primera vez, la
partida local se crea en `public.game_saves`. Al ingresar desde un dispositivo
sin progreso local real se restaura la fila de esa cuenta, aunque el archivo
local contenga el estado inicial vacío. Si ambos lados cambiaron
desde la última sincronización, el juego pregunta cuál conservar antes de
reemplazar el otro guardado.

Flutter busca cambios al vincular o cambiar de cuenta, al volver a la app, al
pasar a segundo plano, al pulsar **Sincronizar ahora** en Perfil y cada minuto
mientras el juego está activo. El autosync normal se limita a una revisión por
minuto. Una vinculación, reanudación de la app o sincronización manual puede
comprobar cambios antes. Un error de red no impide jugar y no borra el archivo
local.

El perfil `BOUNCE_PROFILE=laboratory` queda excluido de esta sincronización.
Las vinculaciones deben probarse con el perfil normal.

## Cuentas, vínculos y nombre

- Un jugador es una cuenta de Supabase (`auth.users`). Su `id` identifica su
  perfil, su partida y sus contribuciones de Comunidad.
- Vincular Google a un invitado usa `linkIdentity`. El `id` no cambia, así que
  nunca se crea un jugador nuevo al vincular.
- Entrar con Google a una cuenta que ya existe cambia de jugador. Las cuentas
  no se combinan, ni automática ni manualmente. Si esa cuenta tiene partida y
  este dispositivo también tiene progreso, el jugador elige entre conservar el
  progreso de este dispositivo o usar la partida de la nube. Si elige la nube,
  el progreso de invitado de este dispositivo se reemplaza. Si la cuenta no
  tiene partida, el progreso de este dispositivo se sube a ella.
- La invitación a vincular aparece una vez por sesión, cinco minutos después
  del primer arte completado. Si el arte ya estaba completado al abrir la app,
  aparece cinco minutos después de abrirla. No aparece en el perfil de
  laboratorio ni cuando la cuenta ya tiene Google. Si el jugador pulsa
  **Más tarde**, no vuelve a aparecer durante esa sesión.
- El nombre público es `profiles.username`. Solo cambia con
  `update_my_profile`, cuando el jugador pulsa **Guardar nombre**. Al vincular
  Google, el campo se rellena con el primer nombre de Google como sugerencia,
  nunca con el nombre completo. No se guarda hasta que el jugador lo confirme.
  Tiene un máximo de 24 caracteres.
- Una cuenta de invitado también puede renombrarse y acumular contribuciones.
  Esas contribuciones quedan en su `id`, así que se conservan al vincular Google.

Pendiente de probar en un dispositivo real: que la sesión devuelta por el
navegador después de `linkIdentity` traiga `is_anonymous = false`, para que
las reglas de `game_saves` permitan la primera subida.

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
    "cargo_pricing_version": 4,
    "home_pet_construction_pixels": {},
    "home_object_construction_pixels": {},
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
expansión del terreno de Home.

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
- Los boosts activos son temporales y el guardado local actual tampoco los
  persiste.

## Límites que requieren una versión futura

El lector valida estrictamente la versión 1. Si una futura versión del juego
no reconoce una versión de snapshot, no debe restaurarla ni sobrescribirla. La
migración de datos entre versiones deberá implementarse y probarse antes de
cambiar `schema_version`.

No se han hecho pruebas de extremo a extremo desde un teléfono con una partida
normal vinculada. Las pruebas automatizadas verifican las decisiones de
sincronización y los conflictos sin escribir progreso de laboratorio en la
nube.
