-- Finalización incremental del sistema de Comunidad.
-- No elimina datos existentes: agrega desbloqueos permanentes y corrige
-- préstamos simultáneos, expiración de salas y consistencia idempotente.

create table if not exists public.community_unlocks (
    user_id uuid not null references public.profiles(id) on delete cascade,
    artwork_id uuid not null references public.community_artworks(id) on delete cascade,
    unlocked_at timestamptz not null default now(),
    primary key (user_id, artwork_id)
);

alter table public.community_unlocks enable row level security;

create index if not exists community_unlocks_artwork_idx
    on public.community_unlocks (artwork_id, unlocked_at desc);

create index if not exists community_rewards_artwork_idx
    on public.community_rewards (artwork_id, claimed_at desc);

grant select on public.community_unlocks to authenticated;

do $$
begin
    if not exists (
        select 1
        from pg_policies
        where schemaname = 'public'
          and tablename = 'community_unlocks'
          and policyname = 'Read own community unlocks'
    ) then
        create policy "Read own community unlocks"
            on public.community_unlocks
            for select
            to authenticated
            using (user_id = (select auth.uid()));
    end if;
end
$$;

create or replace function private.loan_community_balls(
    p_room_id uuid,
    p_balls jsonb,
    p_duration_hours integer,
    p_request_id uuid
)
returns jsonb
language plpgsql
set search_path to ''
as $function$
declare
    v_user_id uuid := auth.uid();
    v_room public.community_rooms%rowtype;
    v_settings public.community_settings%rowtype;
    v_loan public.community_ball_loans%rowtype;
    v_now timestamptz;
    v_return_at timestamptz;
    v_rate numeric;
    v_count bigint;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    if p_request_id is null then
        raise exception 'Request ID required';
    end if;

    -- Todas las solicitudes del mismo jugador se serializan. Esto mantiene
    -- idempotencia sin bloquear a jugadores que trabajan en otras salas.
    perform pg_advisory_xact_lock(
        hashtextextended(v_user_id::text, 0)
    );

    select *
    into v_loan
    from public.community_ball_loans
    where user_id = v_user_id
      and request_id = p_request_id;

    if found then
        if v_loan.room_id <> p_room_id
           or v_loan.balls <> p_balls then
            raise exception 'Request ID already used';
        end if;

        return to_jsonb(v_loan);
    end if;

    perform private.join_community_room(p_room_id);

    select *
    into v_room
    from public.community_rooms
    where id = p_room_id
    for update;

    if not found then
        raise exception 'Room not found';
    end if;

    select *
    into v_settings
    from public.community_settings
    where game_mode = v_room.game_mode
      and active = true;

    if not found then
        raise exception 'Game mode unavailable';
    end if;

    if p_duration_hours is null
       or p_duration_hours < 1
       or p_duration_hours > v_settings.max_loan_hours then
        raise exception 'Invalid loan duration';
    end if;

    -- La función central valida el contrato de cada grupo y calcula la tasa
    -- únicamente con los valores oficiales del servidor.
    v_rate := private.calculate_ball_production(
        p_balls,
        v_room.game_mode
    );

    select sum((value->>'quantity')::bigint)
    into v_count
    from jsonb_array_elements(p_balls);

    if v_count is null or v_count < 1 then
        raise exception 'Invalid balls selection';
    end if;

    if v_count > v_settings.max_balls_per_loan then
        raise exception 'Too many balls';
    end if;

    -- Flutter envía identificadores locales de las unidades reservadas. Si
    -- una solicitud se reintenta o se duplica entre dos salas, la misma unidad
    -- no puede quedar activa en ambas. Los préstamos históricos sin IDs siguen
    -- siendo compatibles; la verificación definitiva del inventario quedará
    -- para el inventario verificable del servidor.
    if exists (
        select 1
        from jsonb_array_elements(p_balls) as incoming(data)
        cross join lateral jsonb_array_elements_text(
            case
                when jsonb_typeof(incoming.data->'ball_ids') = 'array'
                then incoming.data->'ball_ids'
                else '[]'::jsonb
            end
        ) as incoming_id(value)
        join public.community_ball_loans l
          on l.user_id = v_user_id
         and l.returned_at is null
         and l.return_at > clock_timestamp()
        cross join lateral jsonb_array_elements(l.balls) as existing(data)
        cross join lateral jsonb_array_elements_text(
            case
                when jsonb_typeof(existing.data->'ball_ids') = 'array'
                then existing.data->'ball_ids'
                else '[]'::jsonb
            end
        ) as existing_id(value)
        where incoming_id.value = existing_id.value
    ) then
        raise exception 'Ball already loaned to another construction';
    end if;

    -- settle_community_progress dejó la sala consolidada hasta este instante.
    v_now := v_room.last_calculated_at;

    v_return_at := least(
        v_now + make_interval(hours => p_duration_hours),
        v_room.ends_at
    );

    if v_return_at <= clock_timestamp() then
        raise exception 'Room has expired';
    end if;

    insert into public.community_ball_loans (
        room_id,
        user_id,
        request_id,
        balls,
        ball_count,
        pixels_per_second,
        loaned_at,
        return_at,
        last_calculated_at
    )
    values (
        p_room_id,
        v_user_id,
        p_request_id,
        p_balls,
        v_count,
        v_rate,
        v_now,
        v_return_at,
        v_now
    )
    returning * into v_loan;

    update public.community_rooms
    set pixels_per_second = pixels_per_second + v_rate,
        last_calculated_at = v_now
    where id = p_room_id;

    return to_jsonb(v_loan);
end;
$function$;

create or replace function private.settle_community_progress(p_room_id uuid)
returns void
language plpgsql
set search_path to ''
as $function$
declare
    v_room public.community_rooms%rowtype;
    v_now timestamptz;
    v_until timestamptz;
    v_cursor timestamptz;
    v_boundary timestamptz;
    v_rate numeric;
    v_seconds numeric;
    v_used_seconds numeric;
    v_remaining numeric;
    v_generated numeric;
    v_completed boolean := false;
    v_expired_incomplete boolean := false;
begin
    select *
    into v_room
    from public.community_rooms
    where id = p_room_id
    for update;

    if not found then
        raise exception 'Room not found';
    end if;

    v_now := clock_timestamp();

    if v_room.status <> 'active' then
        return;
    end if;

    v_until := least(v_now, v_room.ends_at);
    v_cursor := greatest(v_room.last_calculated_at, v_room.starts_at);
    v_remaining := v_room.target_pixels - v_room.accumulated_pixels;

    while v_cursor < v_until
          and v_remaining > 0
    loop
        select coalesce(sum(pixels_per_second), 0)
        into v_rate
        from public.community_ball_loans
        where room_id = p_room_id
          and returned_at is null
          and loaned_at <= v_cursor
          and return_at > v_cursor;

        select least(
            v_until,
            coalesce(min(return_at), v_until)
        )
        into v_boundary
        from public.community_ball_loans
        where room_id = p_room_id
          and returned_at is null
          and return_at > v_cursor;

        v_seconds := extract(epoch from (v_boundary - v_cursor));

        if v_rate > 0 then
            v_used_seconds := least(v_seconds, v_remaining / v_rate);
            v_generated := least(v_remaining, v_rate * v_used_seconds);

            with updated_loans as (
                update public.community_ball_loans
                set contributed_pixels = contributed_pixels
                    + pixels_per_second * v_used_seconds
                where room_id = p_room_id
                  and returned_at is null
                  and loaned_at <= v_cursor
                  and return_at > v_cursor
                returning user_id, pixels_per_second
            ), member_totals as (
                select user_id,
                       sum(pixels_per_second * v_used_seconds) as generated
                from updated_loans
                group by user_id
            )
            update public.community_members m
            set contributed_pixels = m.contributed_pixels + t.generated
            from member_totals t
            where m.room_id = p_room_id
              and m.user_id = t.user_id;

            v_remaining := v_remaining - v_generated;

            if v_remaining <= 0 then
                v_cursor := v_cursor + make_interval(
                    secs => v_used_seconds::double precision
                );
                v_completed := true;
                exit;
            end if;
        end if;

        v_cursor := v_boundary;

        update public.community_ball_loans
        set returned_at = return_at,
            last_calculated_at = return_at
        where room_id = p_room_id
          and returned_at is null
          and return_at <= v_cursor;
    end loop;

    v_expired_incomplete := not v_completed and v_now >= v_room.ends_at;

    update public.community_rooms
    set accumulated_pixels = case
        when v_expired_incomplete then 0
        else target_pixels - v_remaining
    end,
        last_calculated_at = greatest(last_calculated_at, v_cursor),
        status = case
            when v_completed then 'completed'
            when v_expired_incomplete then 'expired'
            else 'active'
        end,
        completed_at = case
            when v_completed then v_cursor
            else completed_at
        end
    where id = p_room_id;

    if v_completed or v_expired_incomplete then
        update public.community_ball_loans
        set returned_at = least(return_at, v_cursor),
            last_calculated_at = least(return_at, v_cursor)
        where room_id = p_room_id
          and returned_at is null;
    end if;

    update public.community_ball_loans
    set last_calculated_at = greatest(last_calculated_at, v_cursor)
    where room_id = p_room_id
      and returned_at is null;

    update public.community_rooms
    set pixels_per_second = coalesce((
        select sum(pixels_per_second)
        from public.community_ball_loans
        where room_id = p_room_id
          and returned_at is null
          and return_at > v_now
    ), 0)
    where id = p_room_id;
end;
$function$;

create or replace function private.claim_community_reward(p_room_id uuid)
returns jsonb
language plpgsql
set search_path to ''
as $function$
declare
    v_user_id uuid := auth.uid();
    v_room public.community_rooms%rowtype;
    v_reward public.community_rewards%rowtype;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    perform private.settle_community_progress(p_room_id);

    select *
    into v_room
    from public.community_rooms
    where id = p_room_id;

    if not found or v_room.status <> 'completed' then
        raise exception 'Artwork is not completed';
    end if;

    if not exists (
        select 1
        from public.community_members
        where room_id = p_room_id
          and user_id = v_user_id
          and contributed_pixels > 0
    ) then
        raise exception 'Player did not contribute';
    end if;

    insert into public.community_rewards (room_id, user_id, artwork_id)
    values (p_room_id, v_user_id, v_room.artwork_id)
    on conflict (room_id, user_id, reward_type) do nothing;

    insert into public.community_unlocks (user_id, artwork_id)
    values (v_user_id, v_room.artwork_id)
    on conflict (user_id, artwork_id) do nothing;

    select *
    into v_reward
    from public.community_rewards
    where room_id = p_room_id
      and user_id = v_user_id
      and reward_type = 'artwork';

    return to_jsonb(v_reward) || jsonb_build_object(
        'artwork_unlocked', true
    );
end;
$function$;

create or replace function private.get_player_community_state()
returns jsonb
language plpgsql
set search_path to ''
as $function$
declare
    v_user_id uuid := auth.uid();
    v_room_id uuid;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    for v_room_id in
        select distinct room_id
        from public.community_ball_loans
        where user_id = v_user_id
          and returned_at is null
        order by room_id
    loop
        perform private.settle_community_progress(v_room_id);
    end loop;

    return jsonb_build_object(
        'server_time', clock_timestamp(),
        'loans', (
            select coalesce(jsonb_agg(to_jsonb(l)), '[]'::jsonb)
            from public.community_ball_loans l
            where l.user_id = v_user_id
        ),
        'memberships', (
            select coalesce(jsonb_agg(to_jsonb(m)), '[]'::jsonb)
            from public.community_members m
            where m.user_id = v_user_id
        ),
        'unlocked_artworks', (
            select coalesce(
                jsonb_agg(
                    jsonb_build_object(
                        'artwork_id', u.artwork_id,
                        'unlocked_at', u.unlocked_at
                    ) order by u.unlocked_at, u.artwork_id
                ),
                '[]'::jsonb
            )
            from public.community_unlocks u
            where u.user_id = v_user_id
        )
    );
end;
$function$;
