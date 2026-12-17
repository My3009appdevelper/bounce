# Ganancias sin estar: plan de implementación

> Cambio posterior (2026-12-16): se quitó todo lo anti-trampas del reloj. La
> hora es la del teléfono (`Progress.lastSeenMs`). Lo que abajo hable de
> relojes, sello o hora del servidor ya no aplica; manda el diseño.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** al volver al juego, sumar oro, ventas, mascotas, construcciones y materiales del tiempo fuera.

**Architecture:** reglas puras en `lib/features/away/` (reloj y cálculo), que usan las simulaciones existentes. La pantalla principal solo decide cuándo liquidar y muestra el letrero.

**Tech Stack:** Flutter/Dart, Flame, Supabase (sin cambios en el servidor), canal nativo Android.

**Spec:** `docs/superpowers/specs/2026-12-16-ganancias-sin-estar-design.md`

## Global Constraints

- Ritmo 0.5; tope 8 h; menos de 60 s no cuenta; letrero desde 5 min.
- Sin boosts: ni oro x2, ni velocidad, ni construcción x2, ni exprés.
- Sin cambios en Supabase.
- El usuario compila y corre las pruebas: **no ejecutar `flutter test` ni `flutter build`**. Comprobar solo con `analyze_files`.
- **No hacer commits** si no los pide.
- Interfaz en español con inglés de respaldo. Diálogos solo con el tache.

## Review Focus

- Dos teléfonos con la misma cuenta: la hora guardada no provoca "Elige tu progreso" ni paga dos veces.
- La app se cierra antes de liquidar: se paga en la siguiente apertura.
- El corral aún sin medir: las mascotas no pierden su avance.
- Flotas enormes (millones de bolas): sin desbordes en píxeles ni oro.
- Partida nueva, reinicio o partida vieja sin hora guardada: no se paga nada.

## Desviación del diseño

El orden de relojes es: tiempo encendido (si es el mismo arranque), luego hora del servidor, luego reloj del teléfono. La confianza es la misma y es más exacto.

---

### Task 1: Reloj y reglas

**Files:**
- Create: `lib/features/away/domain/away_clock.dart`, `lib/features/away/data/device_clock.dart`
- Modify: `android/app/src/main/kotlin/com/example/bounce_ball/MainActivity.kt`
- Test: `test/features/away/away_clock_test.dart`

**Produces:**
- `AwayStamp({required int highWaterMs, int? uptimeMs, int? bootCount})`, `toJson()`, `static AwayStamp? fromJson(Object?)`
- `AwayReading({required int deviceMs, int? serverMs, int? uptimeMs, int? bootCount})`
- `abstract final class AwayBalance { rate = .5; cap = 8 h; minimum = 60 s; summaryFrom = 5 min }`
- `Duration awayElapsed(AwayStamp? previous, AwayReading now)`
- `double awayEffectiveSeconds(Duration away)`
- `AwayStamp nextAwayStamp(AwayStamp? previous, AwayReading now)`
- `DeviceClock.read()` → `Future<({int? uptimeMs, int? bootCount})>`; canal `bounce_ball/device_clock`, método `read`; fuera de Android devuelve nulos.

Reglas:
- Sin sello previo: cero.
- Mismo `bootCount` (≥0) y `uptimeMs` no menor: diferencia de uptime.
- Si no: `(serverMs ?? deviceMs) - highWaterMs`, nunca negativo.
- Sello nuevo: `highWaterMs = serverMs ?? max(previo, deviceMs)`.

- [ ] Pruebas: `sin sello no paga`, `reloj adelantado en el mismo arranque no paga de más`, `adelantar tras reiniciar paga una sola vez`, `reloj atrasado da cero`, `el servidor corrige un sello del futuro`, `tope de 8 h → 14400 s efectivos`, `59 s → 0`.
- [ ] Implementar y analizar.

### Task 2: Guardar la hora

**Files:**
- Modify: `lib/features/factory/domain/progress.dart`, `lib/features/profile/data/player_save_snapshot.dart`, `lib/features/profile/data/player_save_sync_coordinator.dart`, `docs/guardado-nube.md`
- Test: `test/features/away/away_save_test.dart`

**Produces:** `AwayStamp? Progress.awayStamp` (clave local `awayStamp`). En la nube solo `progress.last_seen_ms`; al restaurar da `AwayStamp(highWaterMs: v)`. `fingerprint` ignora `last_seen_ms`.

- [ ] Pruebas: `el sello sobrevive a guardar y cargar`, `la nube conserva solo last_seen_ms`, `cambiar solo la hora no cambia la huella`.
- [ ] Implementar y analizar.

### Task 3: Fábrica y clientes

**Files:**
- Create: `lib/features/away/domain/away_progress.dart`
- Modify: `progress.dart`, `lib/features/factory/game/arena_simulation.dart`, `lib/features/factory/game/factory_game.dart`, `lib/features/market/domain/customer_market.dart`
- Test: `test/features/away/away_progress_test.dart`

**Produces:**
- `double ArenaSimulation.bouncesPerSecond(FruitStand stand)`: Σ(|vx|/ancho + |vy|/alto) × peso.
- `({BigInt gold, int harvested, String? completedArtId}) Progress.creditAwayBounces(FruitStand stand, int bounces)`
- `BigInt Progress.sellFruitAway(FruitStand stand, int quantity)`
- `void CustomerMarket.clearQueues()`
- `AwayReport` (campos: `away`, `bounceGold`, `salesGold`, `customers`, `fruitSold`, `fruitHarvested`, `completedArtIds`, `petLevels`, `builtAssetIds`, `bubbles`)
- `AwayReport FactoryGame.settleAway(Duration away)`

Fábrica: solo los puestos que existían al empezar; el fondo del piso avanza con las bolas especiales.

Clientes, por piso y por tipo abierto: `llegadas = segundos ~/ frecuencia`; `pedido = ((mínimo + máximo) / 2).round()`; `vendidas = min(llegadas × pedido, existencias de los puestos elegibles)`, repartidas según existencias; `clientes = ceil(vendidas / pedido)`. Autos exigen `truckMarketUnlocked` y camiones `shipMarketUnlocked`.

- [ ] Pruebas: `oro por rebote es la mitad del ritmo sin boosts`, `un boost activo no cambia el resultado`, `no vende más fruta de la que hay`, `vender cuenta para totalSold`, `la fruta nueva se completa y la siguiente no avanza`, `vacía la fila`.
- [ ] Implementar y analizar.

### Task 4: Mascotas, construcciones y materiales

**Files:**
- Modify: `away_progress.dart`
- Test: `away_progress_test.dart`

**Consumes:** `HomeSimulation.advance(dt, workSeconds: dt)` en tramos de 300 s, con `constructionMultiplier = 1` mientras dura.

- [ ] Pruebas: `una mascota desbloqueada a media ausencia deja avanzar a la siguiente`, `un globito por fuente como máximo`, `reporta niveles y construcciones terminadas`.
- [ ] Implementar y analizar.

### Task 5: Pantalla

**Files:**
- Create: `lib/features/away/away_controller.dart`, `lib/features/away/presentation/away_summary_dialog.dart`
- Modify: `lib/features/factory/presentation/factory_screen.dart`, `lib/features/community/community_inventory.dart`

**Produces:**
- `DateTime? CommunityInventory.trustedServerNow`: reloj que solo se sincroniza con la hora del servidor.
- `AwayController`: `bool pending`, `void markPending()`, `Future<void> stamp(Progress, {DateTime? serverNow})` (no hace nada si `pending`), `Future<AwayReport?> settle(FactoryGame, {DateTime? serverNow})`.
- `Future<void> showAwaySummary(BuildContext, AwayReport)`

Cuándo:
- Al cargar y al volver: `markPending()` antes de cualquier guardado.
- Liquidar después del primer intento de sincronizar la nube (espera máxima 8 s) y la de mascotas, ya pintado el primer cuadro y con `home.area` medida.
- Tras restaurar la nube: liquidar sobre la partida restaurada.
- Si la app sale a segundo plano antes, sigue pendiente.
- Mientras el letrero está abierto, `_completionOpen = true`; al cerrar, se programan las felicitaciones.

- [ ] Implementar y analizar todo el proyecto.
- [ ] Revisar el cambio completo contra el diseño.
- [ ] Decir al usuario qué probar.
