-- Boosts comunitarios.
--
-- Un jugador activo de una sala puede activar un boost que sube la producción
-- de TODA la sala durante unos minutos. Los boosts se apilan, pero cada uno
-- aporta menos que el anterior para que no se disparen (curva en
-- community_settings.boost_bonus_curve).
--
-- Reglas:
--   * La producción extra se acredita a los dueños de las mascotas, igual que
--     la producción normal. Quien activa el boost suma una "ayuda" aparte.
--   * Cada jugador tiene un enfriamiento por sala y un tope por 24 horas.
--   * Se calcula en el servidor: el cliente solo pide activar y lee el estado.
--   * boost_requires_receipt queda apagado. Cuando exista el SDK de anuncios se
--     enciende y se valida el recibo (verificación del lado del servidor).
--
-- Requiere 20261216030000_active_session_checks.sql (usa
-- private.require_active_session()).
--
-- Estado: preparada, NO aplicada. Aplicar solo con aprobación.

-- 1. Parámetros editables por modo de juego.
alter table public.community_settings
    add column boost_duration_minutes integer not null default 30
        check (boost_duration_minutes between 1 and 240),
    add column boost_user_cooldown_minutes integer not null default 20
        check (boost_user_cooldown_minutes between 0 and 1440),
    add column boost_user_daily_limit integer not null default 12
        check (boost_user_daily_limit between 1 and 200),
    add column boost_requires_receipt boolean not null default false,
    -- Índice = cantidad de boosts activos a la vez. El multiplicador de la sala
    -- es 1 + curva[n]. Con n = 1 da x2.0, con 10 da x2.9 y con 20 da x4.9.
    -- El largo menos uno es el máximo de boosts simultáneos por sala.
    add column boost_bonus_curve jsonb not null default
        '[0,1.0,1.1,1.2,1.3,1.4,1.5,1.6,1.7,1.8,1.9,2.1,2.3,2.5,2.7,2.9,3.1,3.3,3.5,3.7,3.9]'::jsonb
        check (jsonb_typeof(boost_bonus_curve) = 'array'
               and jsonb_array_length(boost_bonus_curve) between 2 and 101);

-- 2. Boosts activados.
create table public.community_room_boosts (
    id uuid primary key default gen_random_uuid(),
    room_id uuid not null references public.community_rooms(id) on delete cascade,
    user_id uuid not null references public.profiles(id),
    kind text not null default 'room_rate' check (kind in ('room_rate')),
    request_id uuid not null,
    starts_at timestamptz not null,
    ends_at timestamptz not null,
    created_at timestamptz not null default clock_timestamp(),
    check (ends_at > starts_at),
    unique (user_id, request_id)
);

create index community_room_boosts_room_idx on public.community_room_boosts (room_id, ends_at);
create index community_room_boosts_user_idx on public.community_room_boosts (user_id, created_at);

alter table public.community_room_boosts enable row level security;

create policy "Read own boosts" on public.community_room_boosts
    for select to authenticated
    using (user_id = (select auth.uid()));

revoke all on public.community_room_boosts from public, anon, authenticated;
grant select on public.community_room_boosts to authenticated;

-- 3. Multiplicador de la sala en un instante.
create function private.community_boost_multiplier(p_room_id uuid, p_at timestamptz)
returns numeric
language sql stable
set search_path = ''
as $$
    select coalesce((
        select 1 + coalesce(
            (s.boost_bonus_curve ->> least(c.n, jsonb_array_length(s.boost_bonus_curve) - 1)::integer)::numeric,
            0
        )
        from public.community_rooms r
        join public.community_settings s on s.game_mode = r.game_mode
        cross join lateral (
            select count(*)::integer as n
            from public.community_room_boosts b
            where b.room_id = r.id and b.starts_at <= p_at and b.ends_at > p_at
        ) c
        where r.id = p_room_id
    ), 1);
$$;

-- Segundos "equivalentes" entre dos instantes: integra el multiplicador.
-- Sin boosts vale lo mismo que los segundos reales.
create function private.community_boost_seconds(p_room_id uuid, p_from timestamptz, p_to timestamptz)
returns numeric
language sql stable
set search_path = ''
as $$
    with points as (
        select p_from as t where p_to > p_from
        union
        select p_to where p_to > p_from
        union
        select b.starts_at from public.community_room_boosts b
        where b.room_id = p_room_id and b.starts_at > p_from and b.starts_at < p_to
        union
        select b.ends_at from public.community_room_boosts b
        where b.room_id = p_room_id and b.ends_at > p_from and b.ends_at < p_to
    ), segments as (
        select t as s, lead(t) over (order by t) as e from points
    )
    select coalesce(sum(
        extract(epoch from segments.e - segments.s) * private.community_boost_multiplier(p_room_id, segments.s)
    ), 0)
    from segments
    where segments.e is not null;
$$;

-- Estado del jugador respecto a los boosts: cuándo puede volver a activar uno
-- y cuántas ayudas lleva. blocked_by dice por qué no puede (o null si puede).
create function private.community_boost_user_state(p_room_id uuid, p_user_id uuid, p_now timestamptz)
returns jsonb
language plpgsql stable
set search_path = ''
as $$
declare
    v_settings public.community_settings%rowtype;
    v_last timestamptz;
    v_used integer;
    v_cooldown_end timestamptz;
    v_daily_end timestamptz;
    v_available timestamptz;
    v_blocked text;
begin
    select s.* into v_settings
    from public.community_rooms r
    join public.community_settings s on s.game_mode = r.game_mode
    where r.id = p_room_id;
    if not found then
        return null;
    end if;

    select max(b.created_at) into v_last
    from public.community_room_boosts b
    where b.room_id = p_room_id and b.user_id = p_user_id;
    v_cooldown_end := v_last + make_interval(mins => v_settings.boost_user_cooldown_minutes);

    select count(*) into v_used
    from public.community_room_boosts b
    where b.user_id = p_user_id and b.created_at > p_now - interval '24 hours';

    if v_used >= v_settings.boost_user_daily_limit then
        -- Queda libre cuando salga de la ventana la ayuda que deja el conteo bajo el tope.
        select b.created_at + interval '24 hours' into v_daily_end
        from public.community_room_boosts b
        where b.user_id = p_user_id and b.created_at > p_now - interval '24 hours'
        order by b.created_at
        offset v_used - v_settings.boost_user_daily_limit
        limit 1;
    end if;

    if v_daily_end is not null and v_daily_end > p_now then
        v_blocked := 'daily_limit';
    elsif v_cooldown_end is not null and v_cooldown_end > p_now then
        v_blocked := 'cooldown';
    end if;
    v_available := case when v_blocked is null then null else greatest(v_cooldown_end, v_daily_end) end;

    return jsonb_build_object(
        'available_at', v_available,
        'blocked_by', v_blocked,
        'used_last_24h', v_used,
        'daily_limit', v_settings.boost_user_daily_limit,
        'my_total', (
            select count(*) from public.community_room_boosts b
            where b.room_id = p_room_id and b.user_id = p_user_id
        )
    );
end;
$$;

-- 4. La tasa de la sala ya incluye el boost vigente en ese instante.
create or replace function private.community_pet_room_rate(p_room_id uuid, p_now timestamptz)
returns numeric
language sql stable
set search_path = ''
as $$
    select coalesce(sum(p.pixels_per_second), 0) * private.community_boost_multiplier(p_room_id, p_now)
    from private.community_pet_assignments p
    where p.room_id = p_room_id and p.returned_at is null
      and p.assigned_at <= p_now and p.return_at > p_now;
$$;

-- 5. Liquidación: corta también donde empieza o termina un boost y acredita la
--    producción extra a los dueños de las mascotas.
create or replace function private.settle_community_progress(p_room_id uuid)
returns void
language plpgsql
set search_path = ''
as $function$
declare
    v_room public.community_rooms%rowtype;
    v_now timestamptz;
    v_until timestamptz;
    v_cursor timestamptz;
    v_boundary timestamptz;
    v_rate numeric;
    v_multiplier numeric;
    v_seconds numeric;
    v_used_seconds numeric;
    v_remaining numeric;
    v_generated numeric;
    v_completed boolean := false;
    v_expired boolean;
begin
    select * into v_room from public.community_rooms where id = p_room_id for update;
    if not found then
        raise exception 'Room not found';
    end if;
    if v_room.status <> 'active' then
        return;
    end if;

    v_now := clock_timestamp();
    v_until := least(v_now, v_room.ends_at);
    v_cursor := greatest(v_room.last_calculated_at, v_room.starts_at);
    v_remaining := v_room.target_pixels - v_room.accumulated_pixels;
    v_completed := v_remaining <= 0;

    -- Separar los tramos por vencimiento de mascotas y por inicio/fin de boosts
    -- para atribuir exactamente el tiempo trabajado.
    while v_cursor < v_until and not v_completed loop
        select least(
            v_until,
            coalesce((
                select min(a.return_at)
                from private.community_pet_assignments a
                where a.room_id = p_room_id and a.returned_at is null and a.return_at > v_cursor
            ), v_until),
            coalesce((
                select min(e.t)
                from (
                    select b.starts_at as t from public.community_room_boosts b
                    where b.room_id = p_room_id and b.starts_at > v_cursor
                    union all
                    select b.ends_at from public.community_room_boosts b
                    where b.room_id = p_room_id and b.ends_at > v_cursor
                ) e
            ), v_until)
        )
        into v_boundary;

        v_multiplier := private.community_boost_multiplier(p_room_id, v_cursor);
        v_rate := private.community_pet_room_rate(p_room_id, v_cursor);
        if v_rate > 0 then
            v_seconds := extract(epoch from v_boundary - v_cursor);
            v_generated := least(v_rate * v_seconds, v_remaining);
            v_used_seconds := least(v_seconds, v_remaining / v_rate);

            with pet_totals as (
                update private.community_pet_assignments
                set contributed_pixels = contributed_pixels + pixels_per_second * v_used_seconds * v_multiplier
                where room_id = p_room_id and returned_at is null
                  and assigned_at <= v_cursor and return_at > v_cursor
                returning user_id, pixels_per_second
            ), player_totals as (
                select user_id, sum(pixels_per_second * v_used_seconds * v_multiplier) as generated
                from pet_totals group by user_id
            )
            update public.community_members m
            set contributed_pixels = m.contributed_pixels + p.generated
            from player_totals p
            where m.room_id = p_room_id and m.user_id = p.user_id;

            v_remaining := v_remaining - v_generated;
            if v_remaining <= 0 then
                v_completed := true;
                v_cursor := least(v_boundary, v_cursor + make_interval(secs => v_used_seconds::double precision));
                exit;
            end if;
        end if;
        v_cursor := v_boundary;
    end loop;

    v_expired := not v_completed and v_now >= v_room.ends_at;

    update private.community_pet_assignments
    set returned_at = greatest(assigned_at, least(return_at, v_cursor))
    where room_id = p_room_id and returned_at is null
      and (v_completed or v_expired or return_at <= v_cursor);

    update public.community_rooms
    set accumulated_pixels = case when v_expired then 0 else target_pixels - v_remaining end,
        last_calculated_at = greatest(last_calculated_at, v_cursor),
        status = case when v_completed then 'completed' when v_expired then 'expired' else status end,
        completed_at = case when v_completed then v_cursor else completed_at end,
        pixels_per_second = private.community_pet_room_rate(p_room_id, v_now)
    where id = p_room_id;
end;
$function$;

-- 6. Activar un boost.
create function private.activate_community_boost(p_room_id uuid, p_request_id uuid)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_room public.community_rooms%rowtype;
    v_settings public.community_settings%rowtype;
    v_existing public.community_room_boosts%rowtype;
    v_state jsonb;
    v_now timestamptz;
    v_active integer;
    v_ends timestamptz;
    v_id uuid;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;
    if p_request_id is null then
        raise exception 'Request id required';
    end if;

    -- Liquida primero y deja la sala bloqueada hasta el final de la transacción:
    -- dos activaciones a la vez se turnan y ven el conteo correcto.
    perform private.settle_community_progress(p_room_id);

    select * into v_existing
    from public.community_room_boosts b
    where b.user_id = v_user_id and b.request_id = p_request_id;
    if found then
        if v_existing.room_id <> p_room_id then
            raise exception 'boost_request_reused';
        end if;
        return v_existing.id;
    end if;

    select * into v_room from public.community_rooms where id = p_room_id;
    v_now := clock_timestamp();
    if v_room.status <> 'active' or v_room.starts_at > v_now or v_room.ends_at <= v_now then
        raise exception 'boost_room_inactive';
    end if;

    select * into v_settings from public.community_settings s where s.game_mode = v_room.game_mode;
    if not private.community_member_is_active(p_room_id, v_user_id, v_now) then
        raise exception 'boost_not_member';
    end if;
    if v_settings.boost_requires_receipt then
        -- Pendiente: validar aquí el recibo del anuncio cuando exista el SDK.
        raise exception 'boost_receipt_required';
    end if;

    v_state := private.community_boost_user_state(p_room_id, v_user_id, v_now);
    if v_state ->> 'blocked_by' = 'daily_limit' then
        raise exception 'boost_daily_limit' using detail = v_state ->> 'available_at';
    elsif v_state ->> 'blocked_by' = 'cooldown' then
        raise exception 'boost_cooldown' using detail = v_state ->> 'available_at';
    end if;

    select count(*) into v_active
    from public.community_room_boosts b
    where b.room_id = p_room_id and b.starts_at <= v_now and b.ends_at > v_now;
    if v_active >= jsonb_array_length(v_settings.boost_bonus_curve) - 1 then
        raise exception 'boost_room_full';
    end if;

    v_ends := least(v_now + make_interval(mins => v_settings.boost_duration_minutes), v_room.ends_at);

    insert into public.community_room_boosts (room_id, user_id, request_id, starts_at, ends_at, created_at)
    values (p_room_id, v_user_id, p_request_id, v_now, v_ends, v_now)
    returning id into v_id;

    update public.community_rooms
    set pixels_per_second = private.community_pet_room_rate(p_room_id, v_now)
    where id = p_room_id;

    return v_id;
end;
$$;

create function public.activate_community_boost(p_room_id uuid, p_request_id uuid)
returns jsonb
language plpgsql
set search_path = ''
as $$
begin
    perform private.require_active_session();
    perform private.activate_community_boost(p_room_id, p_request_id);
    return public.get_community_room(p_room_id);
end;
$$;

revoke all on function
    private.community_boost_multiplier(uuid, timestamptz),
    private.community_boost_seconds(uuid, timestamptz, timestamptz),
    private.community_boost_user_state(uuid, uuid, timestamptz),
    private.activate_community_boost(uuid, uuid),
    public.activate_community_boost(uuid, uuid)
from public, anon, authenticated;

grant execute on function
    private.activate_community_boost(uuid, uuid),
    public.activate_community_boost(uuid, uuid)
to authenticated;

-- 7. La sala devuelve el estado de los boosts.
create or replace function public.get_community_room(p_room_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_result jsonb;
    v_now timestamptz;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    perform private.settle_community_progress(p_room_id);
    v_now := clock_timestamp();

    select to_jsonb(r) || jsonb_build_object(
        'artwork', to_jsonb(a),
        'server_time', v_now,
        'arena', jsonb_build_object(
            'width', s.arena_width,
            'height', s.arena_height,
            'base_ball_diameter', s.base_ball_diameter,
            'production_multiplier', s.production_multiplier
        ),
        'loan_settings', jsonb_build_object(
            'max_loan_hours', s.max_loan_hours,
            'max_ball_level', s.max_ball_level,
            'max_balls_per_loan', s.max_balls_per_loan
        ),
        'ball_count', 0,
        'my_active_loans', '[]'::jsonb,
        'active_balls', '[]'::jsonb,
        'player_count', private.community_player_count(r.id, v_now),
        'pet_count', coalesce(p.pet_count, 0),
        'my_pet_count', coalesce(p.my_pet_count, 0),
        'next_return_at', p.next_return_at,
        'active_pets', coalesce(p.active_pets, '[]'::jsonb),
        'pet_settings', jsonb_build_object(
            'base_pixels_per_second', s.pet_base_pixels_per_second,
            'max_level_bonus', s.pet_max_level_bonus,
            'levels_for_half_bonus', s.pet_levels_for_half_bonus,
            'max_hours', s.max_loan_hours
        ),
        'my_contribution', coalesce(m.contributed_pixels, 0),
        'boost_multiplier', coalesce(bo.multiplier, 1),
        'boost_count', coalesce(bo.n, 0),
        'next_boost_end', bo.next_end,
        'active_boosts', coalesce(bo.items, '[]'::jsonb),
        'boost_settings', jsonb_build_object(
            'duration_minutes', s.boost_duration_minutes,
            'cooldown_minutes', s.boost_user_cooldown_minutes,
            'daily_limit', s.boost_user_daily_limit,
            'max_concurrent', jsonb_array_length(s.boost_bonus_curve) - 1,
            'bonus_curve', s.boost_bonus_curve
        ),
        'my_boosts', private.community_boost_user_state(r.id, v_user_id, v_now)
    )
    into v_result
    from public.community_rooms r
    join public.community_artworks a on a.id = r.artwork_id
    join public.community_settings s on s.game_mode = r.game_mode
    left join public.community_members m on m.room_id = r.id and m.user_id = v_user_id
    left join lateral (
        select sum(t.quantity) as pet_count, sum(t.mine) as my_pet_count,
            min(t.earliest_return) as next_return_at,
            jsonb_agg(jsonb_build_object('pet_id', t.pet_id, 'quantity', t.quantity) order by t.pet_id) as active_pets
        from (
            select pet_id, count(*) as quantity, count(*) filter (where user_id = v_user_id) as mine,
                min(return_at) as earliest_return
            from private.community_pet_assignments
            where room_id = r.id and returned_at is null and return_at > v_now and r.status = 'active'
            group by pet_id
        ) t
    ) p on true
    left join lateral (
        select count(*)::integer as n,
            min(b.ends_at) as next_end,
            jsonb_agg(jsonb_build_object('ends_at', b.ends_at, 'mine', b.user_id = v_user_id) order by b.ends_at) as items,
            private.community_boost_multiplier(r.id, v_now) as multiplier
        from public.community_room_boosts b
        where b.room_id = r.id and b.starts_at <= v_now and b.ends_at > v_now and r.status = 'active'
    ) bo on true
    where r.id = p_room_id;

    return v_result;
end;
$$;

-- 8. El catálogo proyecta el progreso sin liquidar: ahora también con boosts.
create or replace function public.get_community_artworks(p_limit integer default 20, p_offset integer default 0)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_now timestamptz := now();
    v_result jsonb;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    select coalesce(jsonb_agg(q.data order by q.created_at, q.artwork_id), '[]'::jsonb)
    into v_result
    from (
        select a.id as artwork_id, a.created_at, jsonb_build_object(
            'artwork_id', a.id,
            'artwork', to_jsonb(a),
            'room_id', r.id,
            'room', case when r.id is not null then to_jsonb(r) || jsonb_build_object(
                'accumulated_pixels', least(r.target_pixels, r.accumulated_pixels + p.generated),
                'last_calculated_at', v_now,
                'pixels_per_second', p.rate,
                'next_return_at', p.next_return_at,
                'boost_multiplier', p.multiplier
            ) else null end,
            'player_count', coalesce(r.player_count, 0),
            'ball_count', 0,
            'pet_count', p.pet_count,
            'max_players', coalesce(r.max_players, s.room_max_players),
            'available_slots', greatest(coalesce(r.max_players, s.room_max_players) - coalesce(r.player_count, 0), 0),
            'is_member', coalesce(r.is_member, false),
            'will_create_room', r.id is null,
            'is_joinable', true,
            'server_time', v_now
        ) as data
        from public.community_artworks a
        join public.community_settings s on s.game_mode = 'idle' and s.active
        left join lateral (
            select candidate.*, player_state.player_count, player_state.is_member
            from public.community_rooms candidate
            cross join lateral (
                select private.community_player_count(candidate.id, v_now) as player_count,
                    private.community_member_is_active(candidate.id, v_user_id, v_now) as is_member
            ) player_state
            where candidate.artwork_id = a.id and candidate.game_mode = 'idle'
              and candidate.status = 'active' and candidate.starts_at <= v_now and candidate.ends_at > v_now
              and (player_state.is_member or player_state.player_count < candidate.max_players)
            order by player_state.is_member desc, candidate.created_at, candidate.id
            limit 1
        ) r on true
        -- Proyección de lectura por mascota, exacta aun si alguna ya venció y la sala no se ha liquidado.
        -- Los segundos se ponderan por el multiplicador de boosts de cada tramo.
        cross join lateral (
            select count(*) filter (where g.return_at > v_now) as pet_count,
                private.community_boost_multiplier(r.id, v_now) as multiplier,
                coalesce(sum(g.pixels_per_second) filter (where g.return_at > v_now), 0)
                    * private.community_boost_multiplier(r.id, v_now) as rate,
                min(g.return_at) filter (where g.return_at > v_now) as next_return_at,
                coalesce(sum(g.pixels_per_second * private.community_boost_seconds(
                    r.id, greatest(r.last_calculated_at, g.assigned_at), least(v_now, g.return_at)
                )), 0) as generated
            from private.community_pet_assignments g
            where g.room_id = r.id and g.returned_at is null
        ) p
        where a.active
        order by a.created_at, a.id
        limit least(greatest(coalesce(p_limit, 20), 1), 50)
        offset greatest(coalesce(p_offset, 0), 0)
    ) q;
    return v_result;
end;
$$;
