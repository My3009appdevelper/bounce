-- Pruebas de "¿Qué hay nuevo?" (20261216120000_social_summary.sql).
--
-- Todo va dentro de una transacción que NUNCA se confirma: termina con una
-- excepción que deshace todo y cuyo mensaje es el reporte.
--
-- Uso:
--   begin;
--   -- (si la migración no está aplicada) la migración
--   <este archivo>

create temp table t_res (name text, ok boolean, detail text) on commit drop;

create function pg_temp.chk(p_name text, p_ok boolean, p_detail text default '')
returns void language plpgsql as $$
begin
    insert into pg_temp.t_res(name, ok, detail) values (p_name, coalesce(p_ok, false), p_detail);
end;
$$;

create function pg_temp.mkuser(p_name text)
returns uuid language plpgsql as $$
declare v_id uuid := gen_random_uuid();
begin
    insert into auth.users (id, aud, role, is_anonymous)
    values (v_id, 'authenticated', 'authenticated', false);
    insert into auth.sessions (id, user_id) values (v_id, v_id);
    insert into public.profiles (id, username) values (v_id, p_name)
    on conflict (id) do update set username = excluded.username;
    return v_id;
end;
$$;

create function pg_temp.as_user(p_user uuid)
returns void language plpgsql as $$
begin
    perform set_config('request.jwt.claims',
        json_build_object('sub', p_user, 'role', 'authenticated', 'session_id', p_user,
                          'is_anonymous', false)::text, true);
end;
$$;

do $test$
declare
    a uuid := pg_temp.mkuser('Ana');
    b uuid := pg_temp.mkuser('Beto');
    c uuid := pg_temp.mkuser('Caro');
    v_room uuid := gen_random_uuid();
    v_json jsonb;
begin
    perform pg_temp.as_user(b);
    v_json := public.get_social_summary();
    perform pg_temp.chk('sin nada nuevo todo está en cero',
        not exists (select 1 from jsonb_each_text(v_json) e where e.value <> '0'), v_json::text);

    insert into private.friend_links (requester_id, addressee_id, status) values (c, b, 'pending');
    v_json := public.get_social_summary();
    perform pg_temp.chk('cuenta las solicitudes', (v_json ->> 'friend_requests')::int = 1, v_json::text);

    insert into private.friend_links (requester_id, addressee_id, status) values (a, b, 'accepted');
    perform pg_temp.as_user(a);
    perform public.get_friend_home(b);
    perform public.leave_friend_gift(b);
    perform pg_temp.as_user(b);
    v_json := public.get_social_summary();
    perform pg_temp.chk('cuenta amigos, regalos y visitantes nuevos',
        (v_json ->> 'friends')::int = 1 and (v_json ->> 'gifts')::int = 1
        and (v_json ->> 'visitors')::int = 1 and (v_json ->> 'boosted_visitors')::int = 0, v_json::text);

    perform public.claim_home_visitors();
    perform public.claim_friend_gifts();
    v_json := public.get_social_summary();
    perform pg_temp.chk('lo ya visto y recogido deja de avisar',
        (v_json ->> 'visitors')::int = 0 and (v_json ->> 'gifts')::int = 0
        and (v_json ->> 'boosted_visitors')::int = 1, v_json::text);

    insert into public.community_rooms
        (id, artwork_id, game_mode, status, max_players, target_pixels, accumulated_pixels,
         pixels_per_second, last_calculated_at, starts_at, ends_at)
    values (v_room, 'sakura', 'idle', 'completed', 50, 10000000, 0, 0,
            clock_timestamp(), clock_timestamp() - interval '3 hours', clock_timestamp() + interval '1 day');
    insert into public.community_members (room_id, user_id, lease_until, last_seen_at)
    values (v_room, b, clock_timestamp() + interval '1 hour', clock_timestamp());
    insert into private.community_pet_assignments
        (room_id, user_id, pet_id, request_id, level, pixels_per_second, contributed_pixels, assigned_at, return_at)
    values
        (v_room, b, 'cat_black', gen_random_uuid(), 1, 1, 0,
         clock_timestamp() - interval '3 hours', clock_timestamp() - interval '1 minute'),
        (v_room, b, 'hamster_white', gen_random_uuid(), 1, 1, 0,
         clock_timestamp() - interval '3 hours', clock_timestamp() + interval '1 day');
    v_json := public.get_social_summary();
    perform pg_temp.chk('cuenta la mascota que ya volvió, no la que sigue fuera',
        (v_json ->> 'returned_pets')::int = 1, v_json::text);
    perform public.mark_community_seen();
    v_json := public.get_social_summary();
    perform pg_temp.chk('al abrir Comunidad se apaga el aviso',
        (v_json ->> 'returned_pets')::int = 0, v_json::text);

    perform pg_temp.chk('permisos',
        not has_function_privilege('anon', 'public.get_social_summary()', 'execute')
        and not has_function_privilege('anon', 'public.mark_community_seen()', 'execute')
        and not has_table_privilege('authenticated', 'private.community_seen', 'select'));
end;
$test$;

do $report$
declare v text;
begin
    select string_agg(case when ok then 'OK    ' else 'FALLA ' end || name
                      || case when ok then '' else ' → ' || coalesce(detail, '') end, E'\n')
    into v from pg_temp.t_res;
    raise exception E'REPORTE\n%', v;
end;
$report$;
