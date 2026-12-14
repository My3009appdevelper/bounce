-- Sustituye las bolas por mascotas sin perder aportaciones ni préstamos históricos.
-- La migración se aplica como una sola transacción.
lock table public.community_rooms in exclusive mode;
lock table public.community_ball_loans in access exclusive mode;

-- Usar la liquidación de bolas original antes de cambiar el motor de producción.
do $$
declare
    v_room_id uuid;
begin
    for v_room_id in
        select r.id
        from public.community_rooms r
        where exists (
            select 1 from public.community_ball_loans l
            where l.room_id = r.id and l.returned_at is null
        )
        order by r.created_at, r.id
    loop
        perform private.settle_community_progress(v_room_id);
    end loop;
end;
$$;

update public.community_ball_loans
set returned_at = greatest(loaned_at, least(return_at, clock_timestamp())),
    last_calculated_at = greatest(loaned_at, least(return_at, clock_timestamp()))
where returned_at is null;

alter table public.community_ball_loans
    add constraint community_ball_loans_retired check (returned_at is not null);

update public.community_rooms
set pixels_per_second = 0
where pixels_per_second <> 0;

alter table public.community_settings
    add column pet_base_pixels_per_second numeric not null default 0.50
        check (pet_base_pixels_per_second > 0 and pet_base_pixels_per_second <= 100),
    add column pet_max_level_bonus numeric not null default 10
        check (pet_max_level_bonus > 0 and pet_max_level_bonus <= 100),
    add column pet_levels_for_half_bonus integer not null default 39
        check (pet_levels_for_half_bonus > 0);

create table private.community_pet_catalog (
    pet_id text primary key,
    base_pixels integer not null check (base_pixels > 0)
);

-- Los IDs y el umbral de nivel 1 corresponden a lib/pet_catalog.dart.
insert into private.community_pet_catalog (pet_id, base_pixels) values
    ('hamster_white', 16384),
    ('hamster_cappuccino', 16384),
    ('rabbit_white', 16384),
    ('rabbit_gray_lop', 16384),
    ('ferret_sable', 16384),
    ('cat_orange_tabby', 16384),
    ('cat_black', 16384),
    ('cat_siamese', 16384),
    ('cat_bengal', 16384),
    ('cat_oriental_shorthair', 16384);

create table private.community_pet_assignments (
    id uuid primary key default gen_random_uuid(),
    room_id uuid not null,
    user_id uuid not null,
    pet_id text not null references private.community_pet_catalog (pet_id),
    request_id uuid not null,
    level integer not null check (level > 0),
    pixels_per_second numeric not null check (pixels_per_second > 0),
    contributed_pixels numeric not null default 0 check (contributed_pixels >= 0),
    assigned_at timestamptz not null,
    return_at timestamptz not null check (return_at > assigned_at),
    returned_at timestamptz check (returned_at between assigned_at and return_at),
    foreign key (room_id, user_id) references public.community_members (room_id, user_id),
    unique (user_id, request_id, pet_id)
);

create index community_pet_assignments_open_room_idx
    on private.community_pet_assignments (room_id, return_at, user_id)
    where returned_at is null;
create index community_pet_assignments_open_owner_idx
    on private.community_pet_assignments (user_id, pet_id, return_at)
    where returned_at is null;

alter table private.community_pet_catalog enable row level security;
alter table private.community_pet_assignments enable row level security;
revoke all on private.community_pet_catalog, private.community_pet_assignments
    from public, anon, authenticated;

-- Un cliente anterior puede confirmar y liberar una reserva local de bolas.
-- Un intento nuevo obtiene un recibo finalizado y no crea un préstamo.
create or replace function private.loan_community_balls(
    p_room_id uuid,
    p_balls jsonb,
    p_duration_hours integer,
    p_request_id uuid
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_previous public.community_ball_loans%rowtype;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    select * into v_previous
    from public.community_ball_loans
    where user_id = v_user_id and request_id = p_request_id;

    if found then
        return to_jsonb(v_previous);
    end if;

    return jsonb_build_object(
        'request_id', p_request_id,
        'room_id', p_room_id,
        'returned_at', clock_timestamp(),
        'status', 'pets_required'
    );
end;
$$;

create or replace function private.return_community_balls(p_loan_id uuid)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
    v_loan public.community_ball_loans%rowtype;
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;

    select * into v_loan from public.community_ball_loans
    where id = p_loan_id and user_id = auth.uid();

    if not found then
        raise exception 'Loan not found';
    end if;

    return to_jsonb(v_loan);
end;
$$;

create function private.community_member_has_pets(
    p_room_id uuid, p_user_id uuid, p_now timestamptz
)
returns boolean
language sql stable
set search_path = ''
as $$
    select exists (
        select 1 from private.community_pet_assignments p
        where p.room_id = p_room_id
          and p.user_id = p_user_id
          and p.returned_at is null
          and p.return_at > p_now
    );
$$;

create or replace function private.community_member_is_active(
    p_room_id uuid, p_user_id uuid, p_now timestamptz
)
returns boolean
language sql stable
set search_path = ''
as $$
    select exists (
        select 1 from public.community_members m
        where m.room_id = p_room_id and m.user_id = p_user_id and m.left_at is null
          and (m.lease_until > p_now or private.community_member_has_pets(p_room_id, p_user_id, p_now))
    );
$$;

create or replace function private.community_player_count(p_room_id uuid, p_now timestamptz)
returns integer
language sql stable
set search_path = ''
as $$
    select count(*)::integer
    from public.community_members m
    where m.room_id = p_room_id and m.left_at is null
      and (m.lease_until > p_now or private.community_member_has_pets(p_room_id, m.user_id, p_now));
$$;

create or replace function private.expire_community_reservations(p_room_id uuid)
returns integer
language plpgsql
set search_path = ''
as $$
declare
    v_now timestamptz;
    v_count integer;
begin
    perform 1 from public.community_rooms where id = p_room_id for update;
    v_now := clock_timestamp();

    update public.community_members m
    set left_at = v_now
    where m.room_id = p_room_id and m.left_at is null
      and not private.community_member_is_active(m.room_id, m.user_id, v_now);

    get diagnostics v_count = row_count;
    return v_count;
end;
$$;

create function private.community_pet_room_rate(p_room_id uuid, p_now timestamptz)
returns numeric
language sql stable
set search_path = ''
as $$
    select coalesce(sum(p.pixels_per_second), 0)
    from private.community_pet_assignments p
    where p.room_id = p_room_id and p.returned_at is null
      and p.assigned_at <= p_now and p.return_at > p_now;
$$;

create or replace function private.settle_community_progress(p_room_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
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

    -- Separar los tramos por vencimiento para atribuir exactamente el tiempo trabajado.
    while v_cursor < v_until and not v_completed loop
        select least(v_until, coalesce(min(return_at), v_until))
        into v_boundary
        from private.community_pet_assignments
        where room_id = p_room_id and returned_at is null and return_at > v_cursor;

        v_rate := private.community_pet_room_rate(p_room_id, v_cursor);
        if v_rate > 0 then
            v_seconds := extract(epoch from v_boundary - v_cursor);
            v_generated := least(v_rate * v_seconds, v_remaining);
            v_used_seconds := least(v_seconds, v_remaining / v_rate);

            with pet_totals as (
                update private.community_pet_assignments
                set contributed_pixels = contributed_pixels + pixels_per_second * v_used_seconds
                where room_id = p_room_id and returned_at is null
                  and assigned_at <= v_cursor and return_at > v_cursor
                returning user_id, pixels_per_second
            ), player_totals as (
                select user_id, sum(pixels_per_second * v_used_seconds) as generated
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
$$;

create function private.community_pet_level_input(p_pet_pixels jsonb)
returns table (pet_id text, pet_level integer)
language plpgsql stable
set search_path = ''
as $$
declare
    v_item record;
    v_count integer;
    v_base_pixels integer;
    v_pixels numeric;
begin
    if p_pet_pixels is null or jsonb_typeof(p_pet_pixels) <> 'object' then
        raise exception 'Invalid pet selection';
    end if;

    select count(*) into v_count from jsonb_object_keys(p_pet_pixels);
    if v_count < 1 or v_count > (select count(*) from private.community_pet_catalog) then
        raise exception 'Invalid pet selection';
    end if;

    -- El progreso de Hogar se guarda localmente. El servidor valida el catálogo,
    -- deriva el nivel y limita el aporte; el cliente no envía una tasa.
    for v_item in select key, value from jsonb_each(p_pet_pixels) loop
        select c.base_pixels into v_base_pixels
        from private.community_pet_catalog c where c.pet_id = v_item.key;

        if not found or jsonb_typeof(v_item.value) <> 'number'
            or v_item.value::text !~ '^[0-9]{1,16}$' then
            raise exception 'Invalid pet progress';
        end if;

        v_pixels := v_item.value::text::numeric;
        if v_pixels < v_base_pixels or v_pixels > 9007199254740991 then
            raise exception 'Invalid pet progress';
        end if;

        pet_id := v_item.key;
        -- Mayor nivel L con base_pixels * L * (L + 1) / 2 <= píxeles.
        pet_level := floor((sqrt(1 + 8 * div(v_pixels, v_base_pixels)) - 1) / 2)::integer;
        return next;
    end loop;
end;
$$;

create function private.community_pet_rate(p_level integer, p_settings public.community_settings)
returns numeric
language sql immutable
set search_path = ''
as $$
    select p_settings.pet_base_pixels_per_second
        + p_settings.pet_max_level_bonus * (p_level - 1)::numeric
          / (p_level - 1 + p_settings.pet_levels_for_half_bonus::numeric);
$$;

create function private.community_pet_state(p_user_id uuid, p_now timestamptz)
returns jsonb
language sql stable
set search_path = ''
as $$
    select jsonb_build_object(
        'server_time', p_now,
        'pet_assignments', coalesce((
            select jsonb_agg(
                jsonb_build_object(
                    'id', p.id, 'pet_id', p.pet_id, 'room_id', p.room_id,
                    'level', p.level, 'pixels_per_second', p.pixels_per_second,
                    'return_at', p.return_at
                ) order by p.assigned_at, p.pet_id
            )
            from private.community_pet_assignments p
            join public.community_rooms r on r.id = p.room_id
            where p.user_id = p_user_id and p.returned_at is null and p.return_at > p_now
              and r.status = 'active' and r.ends_at > p_now
        ), '[]'::jsonb)
    );
$$;

create function private.assign_community_pets(
    p_room_id uuid, p_pet_pixels jsonb, p_request_id uuid
)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_room public.community_rooms%rowtype;
    v_settings public.community_settings%rowtype;
    v_previous_room uuid;
    v_levels jsonb;
    v_now timestamptz;
    v_return_at timestamptz;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;
    if p_room_id is null or p_request_id is null then
        raise exception 'Invalid pet assignment';
    end if;

    -- Todas las asignaciones y retiros del mismo jugador se serializan.
    perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

    select room_id into v_previous_room from private.community_pet_assignments
    where user_id = v_user_id and request_id = p_request_id limit 1;
    if found then
        if v_previous_room <> p_room_id then
            raise exception 'Assignment request belongs to another room';
        end if;
        return private.community_pet_state(v_user_id, clock_timestamp());
    end if;

    select jsonb_object_agg(pet_id, pet_level) into v_levels
    from private.community_pet_level_input(p_pet_pixels);

    -- Reutiliza las reglas de capacidad, vigencia y pertenencia al artwork.
    perform private.join_community_room(p_room_id);

    select * into strict v_room from public.community_rooms where id = p_room_id;
    select * into strict v_settings
    from public.community_settings where game_mode = v_room.game_mode and active;

    v_now := v_room.last_calculated_at;
    if exists (
        select 1 from private.community_pet_assignments p
        where p.user_id = v_user_id and p.returned_at is null and p.return_at > v_now
          and v_levels ? p.pet_id
    ) then
        raise exception 'A selected pet is already working';
    end if;

    v_return_at := least(v_now + make_interval(hours => v_settings.max_loan_hours), v_room.ends_at);
    insert into private.community_pet_assignments (
        room_id, user_id, pet_id, request_id, level, pixels_per_second, assigned_at, return_at
    )
    select p_room_id, v_user_id, e.key, p_request_id, e.value::integer,
        private.community_pet_rate(e.value::integer, v_settings), v_now, v_return_at
    from jsonb_each_text(v_levels) e;

    update public.community_rooms
    set pixels_per_second = private.community_pet_room_rate(p_room_id, v_now)
    where id = p_room_id;

    return private.community_pet_state(v_user_id, clock_timestamp());
end;
$$;

create function private.recall_community_pet(p_assignment_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_room_id uuid;
    v_room public.community_rooms%rowtype;
    v_now timestamptz;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

    select room_id into v_room_id from private.community_pet_assignments
    where id = p_assignment_id and user_id = v_user_id;

    if not found then
        raise exception 'Pet assignment not found';
    end if;

    perform private.settle_community_progress(v_room_id);
    select * into strict v_room from public.community_rooms where id = v_room_id;
    v_now := v_room.last_calculated_at;

    update private.community_pet_assignments
    set returned_at = greatest(assigned_at, least(return_at, v_now))
    where id = p_assignment_id and user_id = v_user_id and returned_at is null;

    if found and v_room.status = 'active' then
        update public.community_rooms
        set pixels_per_second = private.community_pet_room_rate(v_room_id, v_now)
        where id = v_room_id;

        -- Dejar el espacio reservado durante el plazo habitual tras retirar la última.
        update public.community_members m
        set last_seen_at = v_now,
            lease_until = v_now + make_interval(secs => s.reservation_seconds)
        from public.community_settings s
        where m.room_id = v_room_id and m.user_id = v_user_id and m.left_at is null
          and s.game_mode = v_room.game_mode;
    end if;

    return private.community_pet_state(v_user_id, clock_timestamp());
end;
$$;

create function private.sync_community_pet_levels(p_pet_pixels jsonb)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_levels jsonb;
    v_now timestamptz;
    v_room public.community_rooms%rowtype;
    v_room_id uuid;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

    select jsonb_object_agg(pet_id, pet_level) into v_levels
    from private.community_pet_level_input(p_pet_pixels);
    v_now := clock_timestamp();

    for v_room_id in
        select r.id from public.community_rooms r
        where r.status = 'active' and exists (
            select 1 from private.community_pet_assignments p
            where p.room_id = r.id and p.user_id = v_user_id
              and p.returned_at is null and p.return_at > v_now
              and (v_levels ->> p.pet_id)::integer > p.level
        )
        order by r.created_at, r.id
    loop
        perform private.settle_community_progress(v_room_id);

        select * into strict v_room from public.community_rooms where id = v_room_id;
        if v_room.status <> 'active' then
            continue;
        end if;

        update private.community_pet_assignments p
        set level = (v_levels ->> p.pet_id)::integer,
            pixels_per_second = private.community_pet_rate((v_levels ->> p.pet_id)::integer, s)
        from public.community_settings s
        where p.room_id = v_room_id and p.user_id = v_user_id and p.returned_at is null
          and p.return_at > v_room.last_calculated_at
          and (v_levels ->> p.pet_id)::integer > p.level
          and s.game_mode = v_room.game_mode;

        update public.community_rooms
        set pixels_per_second = private.community_pet_room_rate(v_room_id, v_room.last_calculated_at)
        where id = v_room_id;
    end loop;

    return private.community_pet_state(v_user_id, clock_timestamp());
end;
$$;

-- Los wrappers invocadores enlazan las funciones internas al crearse.
-- El esquema private no necesita exponerse ni otorgar USAGE a authenticated.
create function public.assign_community_pets(p_room_id uuid, p_pet_pixels jsonb, p_request_id uuid)
returns jsonb
language sql security invoker
set search_path = ''
begin atomic
    select private.assign_community_pets(p_room_id, p_pet_pixels, p_request_id);
end;

create function public.recall_community_pet(p_assignment_id uuid)
returns jsonb
language sql security invoker
set search_path = ''
begin atomic
    select private.recall_community_pet(p_assignment_id);
end;

create function public.sync_community_pet_levels(p_pet_pixels jsonb)
returns jsonb
language sql security invoker
set search_path = ''
begin atomic
    select private.sync_community_pet_levels(p_pet_pixels);
end;

revoke all on function
    private.community_member_has_pets(uuid, uuid, timestamptz),
    private.community_pet_room_rate(uuid, timestamptz),
    private.community_pet_level_input(jsonb),
    private.community_pet_rate(integer, public.community_settings),
    private.community_pet_state(uuid, timestamptz),
    private.assign_community_pets(uuid, jsonb, uuid),
    private.recall_community_pet(uuid),
    private.sync_community_pet_levels(jsonb),
    public.assign_community_pets(uuid, jsonb, uuid),
    public.recall_community_pet(uuid),
    public.sync_community_pet_levels(jsonb)
from public, anon, authenticated;

grant execute on function
    private.assign_community_pets(uuid, jsonb, uuid),
    private.recall_community_pet(uuid),
    private.sync_community_pet_levels(jsonb),
    public.assign_community_pets(uuid, jsonb, uuid),
    public.recall_community_pet(uuid),
    public.sync_community_pet_levels(jsonb)
to authenticated;

create or replace function private.get_player_community_state()
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_room_id uuid;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    for v_room_id in
        select r.id from public.community_rooms r
        where exists (
            select 1 from private.community_pet_assignments p
            where p.user_id = v_user_id and p.room_id = r.id and p.returned_at is null
        )
        order by r.created_at, r.id
    loop
        perform private.settle_community_progress(v_room_id);
    end loop;

    return private.community_pet_state(v_user_id, clock_timestamp()) || jsonb_build_object(
        'loans', (
            select coalesce(jsonb_agg(to_jsonb(l)), '[]'::jsonb)
            from public.community_ball_loans l where l.user_id = v_user_id
        ),
        'memberships', (
            select coalesce(jsonb_agg(to_jsonb(m)), '[]'::jsonb)
            from public.community_members m where m.user_id = v_user_id
        ),
        'unlocked_artworks', (
            select coalesce(jsonb_agg(
                jsonb_build_object('artwork_id', u.artwork_id, 'unlocked_at', u.unlocked_at)
                order by u.unlocked_at, u.artwork_id
            ), '[]'::jsonb)
            from public.community_unlocks u where u.user_id = v_user_id
        )
    );
end;
$$;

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
        'my_contribution', coalesce(m.contributed_pixels, 0)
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
    where r.id = p_room_id;

    return v_result;
end;
$$;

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
                'next_return_at', p.next_return_at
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
        cross join lateral (
            select count(*) filter (where g.return_at > v_now) as pet_count,
                coalesce(sum(g.pixels_per_second) filter (where g.return_at > v_now), 0) as rate,
                min(g.return_at) filter (where g.return_at > v_now) as next_return_at,
                coalesce(sum(g.pixels_per_second * greatest(
                    0, extract(epoch from least(v_now, g.return_at) - greatest(r.last_calculated_at, g.assigned_at))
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

create or replace function public.leave_community_room(p_room_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_room public.community_rooms%rowtype;
    v_now timestamptz;
    v_has_pets boolean;
    v_players integer;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));
    perform private.settle_community_progress(p_room_id);

    select * into strict v_room from public.community_rooms where id = p_room_id;
    v_now := clock_timestamp();
    v_has_pets := private.community_member_has_pets(p_room_id, v_user_id, v_now);

    update public.community_members
    set last_seen_at = v_now, lease_until = v_now,
        left_at = case when not v_has_pets then v_now else left_at end
    where room_id = p_room_id and user_id = v_user_id and left_at is null;

    v_players := private.community_player_count(p_room_id, v_now);
    return jsonb_build_object(
        'room_id', p_room_id,
        'released', not v_has_pets,
        'has_active_loan', false,
        'has_active_pets', v_has_pets,
        'player_count', v_players,
        'max_players', v_room.max_players,
        'available_slots', greatest(v_room.max_players - v_players, 0),
        'server_time', v_now
    );
end;
$$;

notify pgrst, 'reload schema';
