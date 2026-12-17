-- Pruebas de visitantes en Home (20261216100000_home_visitors.sql y
-- 20261216110000_home_visitor_stays.sql).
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

create function pg_temp.befriend(p_first uuid, p_second uuid)
returns void language sql as $$
    insert into private.friend_links (requester_id, addressee_id, status)
    values (p_first, p_second, 'accepted');
$$;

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
    x uuid := pg_temp.mkuser('Extraño');
    v_friend uuid;
    v_json jsonb;
    v_msg text;
    i integer;
begin
    perform pg_temp.befriend(a, b);

    perform pg_temp.as_user(a);
    perform pg_temp.chk('personaje 1 por defecto',
        (select visitor_character from public.profiles where id = a) = 1);
    perform public.set_my_character(2);
    perform pg_temp.chk('elige su personaje',
        (select visitor_character from public.profiles where id = a) = 2);
    v_msg := pg_temp.fails('select public.set_my_character(3)');
    perform pg_temp.chk('solo hay dos personajes', v_msg = 'Invalid character', v_msg);
    perform public.get_friend_home(b);
    perform public.get_friend_home(b);

    perform pg_temp.as_user(b);
    perform pg_temp.chk('sin cupo no se gastan', public.claim_home_visitors(0) = '[]'::jsonb);
    v_json := public.claim_home_visitors();
    perform pg_temp.chk('aparece quien solo miró, con su personaje',
        jsonb_array_length(v_json) = 1 and v_json -> 0 ->> 'username' = 'Ana'
        and (v_json -> 0 ->> 'character')::int = 2, v_json::text);
    perform pg_temp.chk('trae sus mascotas',
        jsonb_typeof(v_json -> 0 -> 'pet_pixels') = 'object'
        and jsonb_typeof(v_json -> 0 -> 'working_pet_ids') = 'array', v_json::text);
    perform pg_temp.chk('quien solo miró se queda 5 minutos',
        (v_json -> 0 ->> 'seconds_left')::numeric between 290 and 300, v_json::text);
    perform pg_temp.chk('sigue ahí al volver a abrir',
        jsonb_array_length(public.claim_home_visitors()) = 1);

    update private.friend_home_views set seen_at = seen_at - interval '301 seconds' where host_id = b;
    perform pg_temp.chk('al pasar su tiempo se va', public.claim_home_visitors() = '[]'::jsonb);

    perform pg_temp.as_user(a);
    perform public.collect_visit_material(b, 'p1');
    perform pg_temp.as_user(b);
    v_json := public.claim_home_visitors();
    perform pg_temp.chk('recoger un globito lo deja 15 minutos',
        (v_json -> 0 ->> 'seconds_left')::numeric between 590 and 600, v_json::text);

    perform pg_temp.as_user(a);
    perform public.get_friend_home(b);
    perform pg_temp.as_user(b);
    v_json := public.claim_home_visitors();
    perform pg_temp.chk('una visita nueva empieza de cero',
        (v_json -> 0 ->> 'seconds_left')::numeric between 290 and 300, v_json::text);

    perform pg_temp.as_user(a);
    perform public.get_friend_home(b);
    perform public.leave_friend_gift(b);
    perform public.get_friend_home(b);
    perform pg_temp.as_user(b);
    v_json := public.claim_home_visitors();
    perform pg_temp.chk('el regalo sin ver no se pierde por volver a mirar',
        (v_json -> 0 ->> 'seconds_left')::numeric between 890 and 900, v_json::text);

    delete from private.friend_home_views where host_id = b;
    for i in 1..11 loop
        v_friend := pg_temp.mkuser('amigo' || i);
        perform pg_temp.befriend(b, v_friend);
        perform pg_temp.as_user(v_friend);
        perform public.get_friend_home(b);
    end loop;
    perform pg_temp.as_user(b);
    v_json := public.claim_home_visitors();
    perform pg_temp.chk('máximo 10 a la vez', jsonb_array_length(v_json) = 10, v_json::text);
    perform pg_temp.chk('el que faltó no saca a los que están',
        public.claim_home_visitors() -> 0 ->> 'user_id' = v_json -> 0 ->> 'user_id'
        and (select count(*) from private.friend_home_views where host_id = b and seen_at is null) = 1);
    update private.friend_home_views set seen_at = seen_at - interval '20 minutes' where host_id = b;
    perform pg_temp.chk('al liberarse lugar entra el que faltaba',
        jsonb_array_length(public.claim_home_visitors()) = 1);

    perform pg_temp.as_user(a);
    perform public.get_friend_home(b);
    delete from private.friend_links where requester_id = a and addressee_id = b;
    perform pg_temp.as_user(b);
    perform pg_temp.chk('quien ya no es amigo no aparece',
        not exists (select 1 from jsonb_array_elements(public.claim_home_visitors()) e
                    where e ->> 'user_id' = a::text));

    perform pg_temp.as_user(x);
    v_msg := pg_temp.fails(format('select public.get_friend_home(%L)', b));
    perform pg_temp.chk('un extraño no deja visita', v_msg = 'friend_not_friends'
        and not exists (select 1 from private.friend_home_views where visitor_id = x), v_msg);

    perform pg_temp.chk('permisos',
        not has_function_privilege('anon', 'public.claim_home_visitors(integer, integer, integer)', 'execute')
        and not has_function_privilege('anon', 'public.set_my_character(integer)', 'execute')
        and not has_table_privilege('authenticated', 'private.friend_home_views', 'select')
        and has_column_privilege('authenticated', 'public.profiles', 'visitor_character', 'select')
        and not has_column_privilege('authenticated', 'public.profiles', 'visitor_character', 'update'));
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
