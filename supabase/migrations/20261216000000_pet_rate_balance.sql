-- La fórmula de px/s de las mascotas es balance del juego y vive en la app
-- (`PetBalance` en lib/features/pets/domain/pet_balance.dart). Esta migración
-- fija en `community_settings` los mismos números para que el servidor cuente
-- el trabajo en Comunidad (con la app cerrada) igual que la app.
--
-- Para cambiar el balance: editar `PetBalance` y esta fila a la vez, en una
-- migración nueva. Un test (`pet_rate_balance_test.dart`) lee la migración más
-- reciente que toca estos valores y comprueba que coincidan con la app.
update public.community_settings
set pet_base_pixels_per_second = 0.50,
    pet_max_level_bonus = 10,
    pet_levels_for_half_bonus = 39
where game_mode = 'idle';
