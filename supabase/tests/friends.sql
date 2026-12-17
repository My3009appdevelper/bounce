-- Pruebas de Amigos (20261216080000_friends.sql).
--
-- Se ejecutan dentro de una transacción que NUNCA se confirma: el bloque
-- termina siempre con una excepción que deshace todo (migración incluida si
-- se corrió en la misma transacción). El mensaje de la excepción es el
-- reporte: una línea por prueba, "OK" o "FALLA".
--
-- Uso:
--   begin;
--   -- (si la migración no está aplicada) la migración
--   <este archivo>
--
-- Los jugadores de prueba se crean con identificadores nuevos.

create temp table t_res (name text, ok boolean, detail text) on commit drop;

create function pg_temp.chk(p_name text, p_ok boolean, p_detail text default '')
returns void language plpgsql as $$
begin
    insert into pg_temp.t_res(name, ok, detail) values (p_name, coalesce(p_ok, false), p_detail);
end;
$$;

create function pg_temp.mkuser(p_name text, p_anonymous boolean default false)
returns uuid language plpgsql as $$
declare v_id uuid := gen_random_uuid();
begin
    insert into auth.users (id, aud, role, is_anonymous)
    values (v_id, 'authenticated', 'authenticated', p_anonymous);
    insert into auth.sessions (id, user_id) values (v_id, v_id);
    insert into public.profiles (id, username) values (v_id, p_name)
    on conflict (id) do update set username = excluded.username;
    return v_id;
end;
$$;

create function pg_temp.as_user(p_user uuid, p_anonymous boolean default false)
returns void language plpgsql as $$
begin
    perform set_config('request.jwt.claims',
        json_build_object('sub', p_user, 'role', 'authenticated', 'session_id', p_user,
                          'is_anonymous', p_anonymous)::text, true);
end;
$$;

-- Devuelve el mensaje del error que lanza la consulta, o 'sin error'.
create function pg_temp.fails(p_sql text)
returns text language plpgsql as $$
begin
    execute p_sql;
    return 'sin error';
exception when others then
    return sqlerrm;
end;
$$;

do $test$
declare
    a uuid := pg_temp.mkuser('Ana');
    b uuid := pg_temp.mkuser('Beto');
    c uuid := pg_temp.mkuser('Caro');
    g uuid := pg_temp.mkuser('Invitado', true);
    v_extra uuid;
    v_json jsonb;
    v_code_a text;
    v_code_b text;
    v_code_c text;
    v_msg text;
    i integer;
begin
    perform pg_temp.as_user(a);
    v_json := public.get_friends();
    v_code_a := v_json ->> 'code';
    perform pg_temp.chk('código de 8 caracteres claros', v_code_a ~ '^[A-HJ-NP-Z2-9]{8}$', v_code_a);
    perform pg_temp.chk('el código no cambia', public.get_friends() ->> 'code' = v_code_a);
    perform pg_temp.chk('empieza sin amigos', jsonb_array_length(v_json -> 'friends') = 0);

    perform pg_temp.as_user(b);
    v_code_b := public.get_friends() ->> 'code';
    perform pg_temp.as_user(c);
    v_code_c := public.get_friends() ->> 'code';

    perform pg_temp.as_user(g, true);
    v_msg := pg_temp.fails('select public.get_friends()');
    perform pg_temp.chk('invitado no usa Amigos', v_msg = 'friends_account_required', v_msg);

    perform pg_temp.as_user(a);
    v_msg := pg_temp.fails(format('select public.send_friend_request(%L)', v_code_a));
    perform pg_temp.chk('no a uno mismo', v_msg = 'friend_self', v_msg);
    v_msg := pg_temp.fails('select public.send_friend_request(''ZZZZ'')');
    perform pg_temp.chk('código inexistente', v_msg = 'friend_not_found', v_msg);

    v_json := public.send_friend_request(lower(substr(v_code_b, 1, 4) || '-' || substr(v_code_b, 5)));
    perform pg_temp.chk('manda solicitud con guion y minúsculas',
        v_json ->> 'status' = 'sent' and v_json ->> 'username' = 'Beto', v_json::text);
    v_msg := pg_temp.fails(format('select public.send_friend_request(%L)', v_code_b));
    perform pg_temp.chk('no se repite', v_msg = 'friend_pending', v_msg);
    v_msg := pg_temp.fails(format('select public.get_friend_home(%L)', b));
    perform pg_temp.chk('sin aceptar no hay visita', v_msg = 'friend_not_friends', v_msg);

    perform pg_temp.as_user(b);
    v_json := public.get_friends();
    perform pg_temp.chk('le llega a Beto', v_json -> 'incoming' -> 0 ->> 'username' = 'Ana', v_json::text);
    perform public.respond_friend_request(a, true);
    v_json := public.get_friends();
    perform pg_temp.chk('quedan amigos',
        jsonb_array_length(v_json -> 'friends') = 1 and jsonb_array_length(v_json -> 'incoming') = 0, v_json::text);
    v_msg := pg_temp.fails(format('select public.respond_friend_request(%L, true)', a));
    perform pg_temp.chk('responder dos veces', v_msg = 'friend_request_gone', v_msg);

    perform pg_temp.as_user(a);
    v_msg := pg_temp.fails(format('select public.send_friend_request(%L)', v_code_b));
    perform pg_temp.chk('ya son amigos', v_msg = 'friend_already', v_msg);
    v_json := public.get_friend_home(b);
    perform pg_temp.chk('visita sin guardado: sin Home',
        v_json ->> 'username' = 'Beto' and v_json ->> 'layout' is null, v_json::text);

    insert into public.game_saves (user_id, save_data, revision) values (b, jsonb_build_object(
        'home', jsonb_build_object('selected_id', 'home_layout_2', 'layouts', jsonb_build_array(
            jsonb_build_object('id', 'home_layout_1'), jsonb_build_object('id', 'home_layout_2'))),
        'progress', jsonb_build_object('home_land_expansion_level', 3, 'coins_tenths', '999',
            'home_pet_construction_pixels', jsonb_build_object('white_hamster', 5000))), 1);
    v_json := public.get_friend_home(b);
    perform pg_temp.chk('visita trae el Home activo',
        v_json #>> '{layout,id}' = 'home_layout_2' and (v_json ->> 'land_level')::int = 3
        and v_json #>> '{pet_pixels,white_hamster}' = '5000', v_json::text);
    perform pg_temp.chk('visita no filtra monedas', v_json::text not like '%999%');

    -- Si la otra persona ya había mandado, agregar su código acepta.
    perform public.send_friend_request(v_code_c);
    perform pg_temp.as_user(c);
    v_json := public.send_friend_request(v_code_a);
    perform pg_temp.chk('solicitudes cruzadas se aceptan', v_json ->> 'status' = 'accepted', v_json::text);
    perform public.remove_friend(a);
    perform pg_temp.chk('eliminar', jsonb_array_length(public.get_friends() -> 'friends') = 0);

    perform public.block_player(a);
    perform pg_temp.chk('bloqueado aparece en la lista',
        public.get_friends() -> 'blocked' -> 0 ->> 'username' = 'Ana');
    perform pg_temp.as_user(a);
    v_msg := pg_temp.fails(format('select public.send_friend_request(%L)', v_code_c));
    perform pg_temp.chk('bloqueado no puede mandar', v_msg = 'friend_not_found', v_msg);
    perform pg_temp.as_user(c);
    perform public.unblock_player(a);
    perform pg_temp.as_user(a);
    perform pg_temp.chk('al desbloquear sí puede',
        public.send_friend_request(v_code_c) ->> 'status' = 'sent');
    perform pg_temp.as_user(c);
    perform public.respond_friend_request(a, false);
    perform pg_temp.chk('rechazar borra',
        jsonb_array_length(public.get_friends() -> 'incoming') = 0);

    -- Topes. Beto recibe 30 solicitudes y la 31 no entra.
    for i in 1..30 loop
        v_extra := pg_temp.mkuser('pend' || i);
        insert into private.friend_links (requester_id, addressee_id) values (v_extra, c);
    end loop;
    perform pg_temp.as_user(a);
    v_msg := pg_temp.fails(format('select public.send_friend_request(%L)', v_code_c));
    perform pg_temp.chk('tope de 30 solicitudes recibidas', v_msg = 'friend_inbox_full', v_msg);

    -- Ana ya tiene 1 amigo; con 49 más llega a 50.
    for i in 1..49 loop
        v_extra := pg_temp.mkuser('amigo' || i);
        insert into private.friend_links (requester_id, addressee_id, status) values (v_extra, a, 'accepted');
    end loop;
    delete from private.friend_links where addressee_id = c and status = 'pending';
    v_msg := pg_temp.fails(format('select public.send_friend_request(%L)', v_code_c));
    perform pg_temp.chk('tope de 50 amigos', v_msg = 'friend_limit', v_msg);
    perform pg_temp.as_user(c);
    v_msg := pg_temp.fails(format('select public.send_friend_request(%L)', v_code_a));
    perform pg_temp.chk('la otra persona ya está llena', v_msg = 'friend_limit_other', v_msg);

    perform pg_temp.chk('permisos: anónimo sin acceso',
        not has_function_privilege('anon', 'public.get_friends()', 'execute')
        and not has_table_privilege('authenticated', 'private.friend_links', 'select'));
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
