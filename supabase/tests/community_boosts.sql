-- Pruebas de los boosts comunitarios (20261216040000_community_boosts.sql).
--
-- Se ejecutan dentro de una transacción que NUNCA se confirma: el bloque
-- termina siempre con una excepción que deshace todo (migración incluida si
-- se corrió en la misma transacción). El mensaje de la excepción es el
-- reporte: una línea por prueba, "OK" o "FALLA".
--
-- Uso:
--   begin;
--   -- (si la migración no está aplicada) stub de la sesión activa y migración
--   <este archivo>
--
-- Los datos de prueba se crean con identificadores nuevos; no toca salas reales.

create function pg_temp.chk(p_name text, p_ok boolean, p_detail text default '')
returns void language plpgsql as $$
begin
    insert into pg_temp.t_res(name, ok, detail) values (p_name, coalesce(p_ok, false), p_detail);
end;
$$;

create function pg_temp.mkroom(p_artwork text, p_status text, p_ends interval, p_last interval)
returns uuid language plpgsql as $$
declare v_id uuid := gen_random_uuid();
begin
    insert into public.community_rooms
        (id, artwork_id, game_mode, status, max_players, target_pixels, accumulated_pixels,
         pixels_per_second, last_calculated_at, starts_at, ends_at)
    values (v_id, p_artwork, 'idle', p_status, 50, 10000000, 0, 0,
            clock_timestamp() - p_last, clock_timestamp() - interval '3 hours', clock_timestamp() + p_ends);
    return v_id;
end;
$$;

create function pg_temp.mkmember(p_room uuid, p_user uuid)
returns void language plpgsql as $$
begin
    insert into public.community_members (room_id, user_id, lease_until, last_seen_at)
    values (p_room, p_user, clock_timestamp() + interval '1 hour', clock_timestamp());
end;
$$;

create function pg_temp.mkpet(p_room uuid, p_user uuid, p_pet text, p_pps numeric)
returns void language plpgsql as $$
begin
    insert into private.community_pet_assignments
        (room_id, user_id, pet_id, request_id, level, pixels_per_second, contributed_pixels, assigned_at, return_at)
    values (p_room, p_user, p_pet, gen_random_uuid(), 1, p_pps, 0,
            clock_timestamp() - interval '3 hours', clock_timestamp() + interval '1 day');
end;
$$;

create function pg_temp.mkboost(p_room uuid, p_user uuid, p_start timestamptz, p_end timestamptz, p_created timestamptz default null)
returns void language plpgsql as $$
begin
    insert into public.community_room_boosts (room_id, user_id, request_id, starts_at, ends_at, created_at)
    values (p_room, p_user, gen_random_uuid(), p_start, p_end, coalesce(p_created, p_start));
end;
$$;

-- Sesión de prueba: private.require_active_session() exige que el session_id
-- del token exista en auth.sessions. Se usa el id del usuario como id de sesión.
create function pg_temp.as_user(p_user uuid)
returns void language plpgsql as $$
begin
    perform set_config('request.jwt.claims',
        json_build_object('sub', p_user, 'role', 'authenticated', 'session_id', p_user)::text, true);
end;
$$;

create temp table t_res (name text, ok boolean, detail text) on commit drop;

do $test$
declare
    u1 uuid := gen_random_uuid();
    u2 uuid := gen_random_uuid();
    u3 uuid := gen_random_uuid();
    u4 uuid := gen_random_uuid();
    u5 uuid := gen_random_uuid();
    u6 uuid := gen_random_uuid();
    v_room uuid;
    v_room2 uuid;
    v_room3 uuid;
    v_room4 uuid;
    v_room5 uuid;
    v_lc timestamptz;
    v_num numeric;
    v_num2 numeric;
    v_num3 numeric;
    v_json jsonb;
    v_err text;
    v_detail text;
    v_count integer;
    v_ends timestamptz;
    v_report text;
    v_i integer;
begin
    insert into auth.users (id, aud, role, email)
    select x, 'authenticated', 'authenticated', x || '@test.invalid'
    from unnest(array[u1, u2, u3, u4, u5, u6]) as x;
    insert into auth.sessions (id, user_id)
    select x, x from unnest(array[u1, u2, u3, u4, u5, u6]) as x;

    -- A. Sin boosts la producción no cambia.
    v_room := pg_temp.mkroom('sakura', 'active', interval '1 day', interval '2000 seconds');
    perform pg_temp.mkmember(v_room, u1);
    perform pg_temp.mkmember(v_room, u2);
    perform pg_temp.mkmember(v_room, u3);
    perform pg_temp.mkpet(v_room, u1, 'cat_black', 2);
    perform pg_temp.mkpet(v_room, u2, 'hamster_white', 1);
    perform private.settle_community_progress(v_room);
    select accumulated_pixels into v_num from public.community_rooms where id = v_room;
    perform pg_temp.chk('A1 sin boost produce 3 px/s * 2000 s', abs(v_num - 6000) < 15, v_num::text);
    select contributed_pixels into v_num from public.community_members where room_id = v_room and user_id = u1;
    select contributed_pixels into v_num2 from public.community_members where room_id = v_room and user_id = u2;
    perform pg_temp.chk('A2 aporte por dueño sin boost', abs(v_num - 4000) < 10 and abs(v_num2 - 2000) < 5, v_num || ' / ' || v_num2);
    perform pg_temp.chk('A3 multiplicador sin boosts es 1', private.community_boost_multiplier(v_room, clock_timestamp()) = 1);

    -- B. Un boost de 300 s dentro de 1000 s: corte exacto al inicio y al fin.
    v_lc := clock_timestamp() - interval '1000 seconds';
    update public.community_rooms set accumulated_pixels = 0, last_calculated_at = v_lc where id = v_room;
    update public.community_members set contributed_pixels = 0 where room_id = v_room;
    update private.community_pet_assignments set contributed_pixels = 0 where room_id = v_room;
    perform pg_temp.mkboost(v_room, u3, v_lc + interval '200 seconds', v_lc + interval '500 seconds');
    perform pg_temp.chk('B0 segundos equivalentes = 1000 + 300', private.community_boost_seconds(v_room, v_lc, v_lc + interval '1000 seconds') = 1300,
        private.community_boost_seconds(v_room, v_lc, v_lc + interval '1000 seconds')::text);
    perform private.settle_community_progress(v_room);
    select accumulated_pixels into v_num from public.community_rooms where id = v_room;
    perform pg_temp.chk('B1 progreso con boost = 3 * 1300', abs(v_num - 3900) < 15, v_num::text);
    select contributed_pixels into v_num from public.community_members where room_id = v_room and user_id = u1;
    select contributed_pixels into v_num2 from public.community_members where room_id = v_room and user_id = u2;
    select contributed_pixels into v_num3 from public.community_members where room_id = v_room and user_id = u3;
    perform pg_temp.chk('B2 el extra va a los dueños de mascotas (u1 2600, u2 1300)', abs(v_num - 2600) < 10 and abs(v_num2 - 1300) < 5, v_num || ' / ' || v_num2);
    perform pg_temp.chk('B3 quien activa sin mascotas no recibe pixeles', v_num3 = 0, v_num3::text);
    select coalesce(sum(contributed_pixels), 0) into v_num from private.community_pet_assignments where room_id = v_room;
    select accumulated_pixels into v_num2 from public.community_rooms where id = v_room;
    perform pg_temp.chk('B4 suma de aportes por mascota = progreso de la sala', abs(v_num - v_num2) < 0.01, v_num || ' / ' || v_num2);

    -- C. Dos boosts que se traslapan: curva x2 (n=1), x2.1 (n=2).
    v_lc := clock_timestamp() - interval '1000 seconds';
    update public.community_rooms set accumulated_pixels = 0, last_calculated_at = v_lc where id = v_room;
    delete from public.community_room_boosts where room_id = v_room;
    perform pg_temp.mkboost(v_room, u1, v_lc, v_lc + interval '600 seconds');
    perform pg_temp.mkboost(v_room, u2, v_lc + interval '300 seconds', v_lc + interval '900 seconds');
    v_num := private.community_boost_seconds(v_room, v_lc, v_lc + interval '1000 seconds');
    perform pg_temp.chk('C1 segundos equivalentes = 300*2 + 300*2.1 + 300*2 + 100', v_num = 1930, v_num::text);
    perform private.settle_community_progress(v_room);
    select accumulated_pixels into v_num from public.community_rooms where id = v_room;
    perform pg_temp.chk('C2 progreso con boosts traslapados = 3 * 1930', abs(v_num - 5790) < 15, v_num::text);

    -- D. Curva y tope.
    v_room2 := pg_temp.mkroom('oak_tree', 'active', interval '1 day', interval '10 seconds');
    perform pg_temp.mkmember(v_room2, u1);
    for v_i in 1..20 loop
        perform pg_temp.mkboost(v_room2, u5, clock_timestamp() - interval '10 seconds', clock_timestamp() + interval '1000 seconds');
        if v_i in (1, 2, 10, 11, 20) then
            v_num := private.community_boost_multiplier(v_room2, clock_timestamp());
            perform pg_temp.chk('D' || v_i || ' multiplicador con ' || v_i || ' boosts',
                v_num = case v_i when 1 then 2.0 when 2 then 2.1 when 10 then 2.9 when 11 then 3.1 else 4.9 end, v_num::text);
        end if;
    end loop;
    perform pg_temp.as_user(u1);
    execute 'set local role authenticated';
    begin
        perform public.activate_community_boost(v_room2, gen_random_uuid());
        v_err := 'sin error';
    exception when others then
        get stacked diagnostics v_detail = pg_exception_detail;
        v_err := sqlerrm;
    end;
    execute 'reset role';
    perform pg_temp.chk('D6 el boost 21 se rechaza', v_err = 'boost_room_full', v_err);

    -- E. Activación real como jugador autenticado.
    v_room3 := pg_temp.mkroom('pine_tree', 'active', interval '1 day', interval '1 second');
    perform pg_temp.mkmember(v_room3, u1);
    perform pg_temp.mkmember(v_room3, u2);
    perform pg_temp.mkmember(v_room3, u4);
    perform pg_temp.mkpet(v_room3, u1, 'cat_black', 2);
    perform pg_temp.as_user(u1);
    execute 'set local role authenticated';
    v_json := public.activate_community_boost(v_room3, '00000000-0000-0000-0000-000000000001');
    execute 'reset role';
    perform pg_temp.chk('E1 la sala devuelve boost x2 y 1 boost activo',
        (v_json ->> 'boost_multiplier')::numeric = 2.0 and (v_json ->> 'boost_count')::integer = 1,
        (v_json ->> 'boost_multiplier') || ' / ' || (v_json ->> 'boost_count'));
    perform pg_temp.chk('E2 estado del jugador: 1 ayuda y mismo boost marcado como mío',
        (v_json #>> '{my_boosts,my_total}')::integer = 1 and (v_json #>> '{active_boosts,0,mine}')::boolean,
        (v_json -> 'my_boosts')::text);
    select extract(epoch from ends_at - starts_at) into v_num from public.community_room_boosts where room_id = v_room3;
    perform pg_temp.chk('E3 duración 30 minutos', v_num = 1800, v_num::text);
    select pixels_per_second into v_num from public.community_rooms where id = v_room3;
    perform pg_temp.chk('E4 pixels_per_second de la sala = 2 * 2', v_num = 4, v_num::text);

    -- Reintento con el mismo request_id: no duplica.
    perform pg_temp.as_user(u1);
    execute 'set local role authenticated';
    v_json := public.activate_community_boost(v_room3, '00000000-0000-0000-0000-000000000001');
    execute 'reset role';
    select count(*) into v_count from public.community_room_boosts where room_id = v_room3;
    perform pg_temp.chk('E5 idempotente por request_id', v_count = 1, v_count::text);

    -- Enfriamiento por jugador y sala.
    execute 'set local role authenticated';
    begin
        perform public.activate_community_boost(v_room3, gen_random_uuid());
        v_err := 'sin error';
    exception when others then
        get stacked diagnostics v_detail = pg_exception_detail;
        v_err := sqlerrm;
    end;
    execute 'reset role';
    perform pg_temp.chk('E6 enfriamiento de 20 min', v_err = 'boost_cooldown' and v_detail is not null, v_err || ' / ' || coalesce(v_detail, 'null'));

    -- Otro jugador activo sí puede y se apila (x2.1).
    perform pg_temp.as_user(u2);
    execute 'set local role authenticated';
    v_json := public.activate_community_boost(v_room3, gen_random_uuid());
    execute 'reset role';
    perform pg_temp.chk('E7 segundo jugador apila x2.1',
        (v_json ->> 'boost_multiplier')::numeric = 2.1 and (v_json ->> 'boost_count')::integer = 2, v_json ->> 'boost_multiplier');

    -- Quien no es miembro no puede.
    perform pg_temp.as_user(u3);
    execute 'set local role authenticated';
    begin
        perform public.activate_community_boost(v_room3, gen_random_uuid());
        v_err := 'sin error';
    exception when others then
        v_err := sqlerrm;
    end;
    execute 'reset role';
    perform pg_temp.chk('E8 no miembro rechazado', v_err = 'boost_not_member', v_err);

    -- Tope por 24 horas: 12 ayudas previas en otra sala, repartidas en 18 horas.
    for v_i in 1..12 loop
        perform pg_temp.mkboost(v_room2, u4, clock_timestamp() - make_interval(hours => v_i) * 1.5 - interval '2 hours',
            clock_timestamp() - make_interval(hours => v_i) * 1.5 - interval '1 hour',
            clock_timestamp() - make_interval(hours => v_i) * 1.5);
    end loop;
    perform pg_temp.as_user(u4);
    execute 'set local role authenticated';
    begin
        perform public.activate_community_boost(v_room3, gen_random_uuid());
        v_err := 'sin error';
    exception when others then
        get stacked diagnostics v_detail = pg_exception_detail;
        v_err := sqlerrm;
    end;
    execute 'reset role';
    perform pg_temp.chk('E9 tope diario de 12', v_err = 'boost_daily_limit' and v_detail is not null, v_err || ' / ' || coalesce(v_detail, 'null'));

    -- Sala terminada o vencida.
    v_room4 := pg_temp.mkroom('birch_tree', 'completed', interval '1 day', interval '1 second');
    perform pg_temp.mkmember(v_room4, u1);
    v_room5 := pg_temp.mkroom('weeping_willow', 'active', interval '-1 second', interval '100 seconds');
    perform pg_temp.mkmember(v_room5, u1);
    perform pg_temp.as_user(u1);
    execute 'set local role authenticated';
    begin
        perform public.activate_community_boost(v_room4, gen_random_uuid());
        v_err := 'sin error';
    exception when others then
        v_err := sqlerrm;
    end;
    begin
        perform public.activate_community_boost(v_room5, gen_random_uuid());
        v_detail := 'sin error';
    exception when others then
        v_detail := sqlerrm;
    end;
    execute 'reset role';
    perform pg_temp.chk('E10 sala completada rechazada', v_err = 'boost_room_inactive', v_err);
    perform pg_temp.chk('E11 sala vencida rechazada', v_detail = 'boost_room_inactive', v_detail);

    -- El boost no pasa del fin de la sala.
    v_room4 := pg_temp.mkroom('apple_tree', 'active', interval '5 minutes', interval '1 second');
    perform pg_temp.mkmember(v_room4, u3);
    perform pg_temp.as_user(u3);
    execute 'set local role authenticated';
    perform public.activate_community_boost(v_room4, gen_random_uuid());
    execute 'reset role';
    select b.ends_at = r.ends_at into v_err from public.community_room_boosts b join public.community_rooms r on r.id = b.room_id
    where b.room_id = v_room4;
    perform pg_temp.chk('E12 el boost se recorta al fin de la sala', v_err = 'true', v_err);

    -- Permisos.
    perform pg_temp.as_user(u1);
    execute 'set local role authenticated';
    begin
        insert into public.community_room_boosts (room_id, user_id, request_id, starts_at, ends_at)
        values (v_room3, u1, gen_random_uuid(), now(), now() + interval '1 hour');
        v_err := 'sin error';
    exception when others then
        v_err := sqlstate;
    end;
    select count(*) into v_count from public.community_room_boosts;
    execute 'reset role';
    perform pg_temp.chk('P1 un jugador no puede insertar boosts directo', v_err = '42501', v_err);
    perform pg_temp.chk('P2 un jugador solo lee sus propios boosts', v_count = (select count(*) from public.community_room_boosts where user_id = u1), v_count::text);

    execute 'set local role anon';
    begin
        perform public.activate_community_boost(v_room3, gen_random_uuid());
        v_err := 'sin error';
    exception when others then
        v_err := sqlstate;
    end;
    execute 'reset role';
    perform pg_temp.chk('P3 anónimo sin permiso para activar', v_err = '42501', v_err);

    -- F. El catálogo proyecta igual que la liquidación.
    v_room := pg_temp.mkroom('sakura', 'active', interval '1 day', interval '1000 seconds');
    v_lc := clock_timestamp() - interval '1000 seconds';
    perform pg_temp.mkmember(v_room, u6);
    perform pg_temp.mkpet(v_room, u6, 'cat_black', 3);
    perform pg_temp.mkboost(v_room, u2, v_lc + interval '200 seconds', v_lc + interval '500 seconds');
    perform pg_temp.as_user(u6);
    execute 'set local role authenticated';
    v_json := public.get_community_artworks(50, 0);
    execute 'reset role';
    select (e -> 'room' ->> 'accumulated_pixels')::numeric into v_num
    from jsonb_array_elements(v_json) e where e ->> 'room_id' = v_room::text;
    perform private.settle_community_progress(v_room);
    select accumulated_pixels into v_num2 from public.community_rooms where id = v_room;
    perform pg_temp.chk('F1 catalogo = liquidación (3 * 1300)', v_num is not null and abs(v_num - v_num2) < 20 and abs(v_num2 - 3900) < 20, v_num || ' / ' || v_num2);

    select string_agg(case when ok then 'OK    ' else 'FALLA ' end || name || ' [' || coalesce(detail, '') || ']', E'\n' order by name)
    into v_report from pg_temp.t_res;
    raise exception E'REPORTE (todo se deshace)\n%', v_report;
end;
$test$;
