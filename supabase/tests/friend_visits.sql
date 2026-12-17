-- Pruebas de visitas y regalos (20261216090000_friend_visits.sql).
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
    v_json := public.get_friend_home(b) -> 'visit';
    perform pg_temp.chk('visita nueva con premio',
        (v_json ->> 'can_reward')::boolean and not (v_json ->> 'gifted')::boolean
        and jsonb_array_length(v_json -> 'collected') = 0, v_json::text);
    perform pg_temp.chk('mirar no gasta visitas',
        (select count(*) from private.friend_visits where visitor_id = a) = 0);

    perform public.collect_visit_material(b, 'p1');
    v_msg := pg_temp.fails(format('select public.collect_visit_material(%L, ''p1'')', b));
    perform pg_temp.chk('el mismo globito no se repite', v_msg = 'friend_visit_collected', v_msg);
    perform public.collect_visit_material(b, 'p2');
    perform public.collect_visit_material(b, 'p3');
    v_msg := pg_temp.fails(format('select public.collect_visit_material(%L, ''p4'')', b));
    perform pg_temp.chk('máximo 3 globitos', v_msg = 'friend_visit_full', v_msg);

    perform public.leave_friend_gift(b);
    v_msg := pg_temp.fails(format('select public.leave_friend_gift(%L)', b));
    perform pg_temp.chk('un regalo por visita', v_msg = 'friend_gift_done', v_msg);
    v_json := public.get_friend_home(b) -> 'visit';
    perform pg_temp.chk('el estado recuerda lo hecho',
        (v_json ->> 'gifted')::boolean and jsonb_array_length(v_json -> 'collected') = 3, v_json::text);
    perform pg_temp.chk('todo cuenta como una sola visita',
        (select count(*) from private.friend_visits where visitor_id = a) = 1);

    v_msg := pg_temp.fails(format('select public.leave_friend_gift(%L)', x));
    perform pg_temp.chk('sin amistad no hay regalo', v_msg = 'friend_not_friends', v_msg);

    perform pg_temp.as_user(b);
    v_json := public.get_friends() -> 'gifts';
    perform pg_temp.chk('le llega el regalo',
        jsonb_array_length(v_json) = 1 and v_json -> 0 ->> 'username' = 'Ana'
        and (v_json -> 0 ->> 'amount')::int = 50
        and v_json -> 0 ->> 'material' in ('ramas', 'hojas', 'piedra', 'madera', 'mineral'), v_json::text);
    v_json := public.claim_friend_gifts();
    perform pg_temp.chk('lo recoge', jsonb_array_length(v_json) = 1 and (v_json -> 0 ->> 'amount')::int = 50, v_json::text);
    perform pg_temp.chk('solo una vez',
        public.claim_friend_gifts() = '[]'::jsonb
        and jsonb_array_length(public.get_friends() -> 'gifts') = 0);

    perform pg_temp.as_user(a);
    for i in 1..4 loop
        v_friend := pg_temp.mkuser('amigo' || i);
        perform pg_temp.befriend(a, v_friend);
        perform public.leave_friend_gift(v_friend);
    end loop;
    v_friend := pg_temp.mkuser('sexto');
    perform pg_temp.befriend(a, v_friend);
    v_json := public.get_friend_home(v_friend) -> 'visit';
    perform pg_temp.chk('sexta visita sin premio', not (v_json ->> 'can_reward')::boolean, v_json::text);
    v_msg := pg_temp.fails(format('select public.leave_friend_gift(%L)', v_friend));
    perform pg_temp.chk('máximo 5 al día', v_msg = 'friend_visit_limit', v_msg);
    perform pg_temp.chk('las 5 de hoy siguen abiertas',
        (public.get_friend_home(b) -> 'visit' ->> 'can_reward')::boolean);

    update private.friend_visits set created_at = created_at - interval '25 hours' where visitor_id = a;
    v_json := public.get_friend_home(b) -> 'visit';
    perform pg_temp.chk('a las 24 horas se renueva',
        (v_json ->> 'can_reward')::boolean and not (v_json ->> 'gifted')::boolean
        and jsonb_array_length(v_json -> 'collected') = 0, v_json::text);
    perform public.collect_visit_material(b, 'p1');

    perform pg_temp.chk('permisos', not has_function_privilege('anon', 'public.claim_friend_gifts()', 'execute')
        and not has_table_privilege('authenticated', 'private.friend_visits', 'select'));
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
