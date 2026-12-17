-- Sesión activa en el servidor.
--
-- Cuando otro celular entra a la misma cuenta, Supabase borra las otras
-- sesiones (signOut scope others). Un token viejo sigue siendo válido hasta
-- que vence (1 hora por defecto), así que sin esta migración ese celular puede
-- seguir escribiendo en la nube todo ese tiempo.
--
-- Aquí cada escritura exige que el claim session_id del token todavía exista en
-- auth.sessions. Es la comprobación que recomienda la guía de sesiones de
-- Supabase. Las lecturas no cambian.
--
-- Estado: aplicada. La migración 20261216050000_active_device_lock.sql
-- redefine private.active_user_session() para exigir además el dispositivo
-- activo.

-- 1. Comprobación reutilizable.
create or replace function private.active_user_session()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select
    coalesce(auth.jwt() ->> 'role', '') <> 'authenticated'
    or exists (
      select 1
      from auth.sessions as s
      where s.id = (auth.jwt() ->> 'session_id')::uuid
        and s.user_id = auth.uid()
    );
$$;

create or replace function private.require_active_session()
returns void
language plpgsql
stable
security definer
set search_path to ''
as $$
begin
  if not private.active_user_session() then
    raise exception 'session_ended' using errcode = '42501';
  end if;
end;
$$;

revoke all on function private.active_user_session() from public;
revoke all on function private.require_active_session() from public;
grant usage on schema private to anon, authenticated;
grant execute on function private.active_user_session() to anon, authenticated;
grant execute on function private.require_active_session() to anon, authenticated;

-- 2. Partida en la nube: insertar y actualizar exigen sesión activa.
alter policy "Insert own linked save" on public.game_saves
  with check (
    (user_id = (select auth.uid() as uid))
    and (coalesce((select ((auth.jwt() ->> 'is_anonymous'::text))::boolean as bool), false) = false)
    and (select private.active_user_session())
  );

alter policy "Update own linked save" on public.game_saves
  using (
    (user_id = (select auth.uid() as uid))
    and (coalesce((select ((auth.jwt() ->> 'is_anonymous'::text))::boolean as bool), false) = false)
    and (select private.active_user_session())
  )
  with check (
    (user_id = (select auth.uid() as uid))
    and (coalesce((select ((auth.jwt() ->> 'is_anonymous'::text))::boolean as bool), false) = false)
    and (select private.active_user_session())
  );

-- 3. Funciones de Comunidad, perfil e invitado que escriben.
--    Solo cambia la línea de comprobación; la lógica de cada función es la misma.

create or replace function public.join_community_artwork(p_artwork_id text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
    v_user_id uuid := auth.uid();
    v_artwork public.community_artworks%rowtype;
    v_settings public.community_settings%rowtype;
    v_room public.community_rooms%rowtype;
    v_candidate_id uuid;
    v_room_id uuid;
    v_now timestamptz;
    v_players integer;
    v_created boolean := false;
begin
    if v_user_id is null then raise exception 'Authentication required'; end if;
    perform private.require_active_session();
    perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));
    perform pg_advisory_xact_lock(hashtextextended('community-artwork:' || p_artwork_id, 0));
    select * into v_artwork from public.community_artworks where id = p_artwork_id and active = true;
    if not found then raise exception 'Artwork unavailable'; end if;
    select * into v_settings from public.community_settings where game_mode = 'idle' and active = true;
    if not found then raise exception 'Game mode unavailable'; end if;
    v_now := clock_timestamp();
    select r.id into v_room_id from public.community_rooms r join public.community_members m on m.room_id = r.id
    where r.artwork_id = p_artwork_id and r.game_mode = 'idle' and r.status = 'active' and r.starts_at <= v_now and r.ends_at > v_now
      and m.user_id = v_user_id and private.community_member_is_active(r.id, v_user_id, v_now)
    order by r.created_at, r.id limit 1;
    if v_room_id is not null then
        perform private.settle_community_progress(v_room_id);
        if not exists (select 1 from public.community_rooms where id = v_room_id and status = 'active' and ends_at > clock_timestamp()) then v_room_id := null; end if;
    end if;
    if v_room_id is null then
        for v_candidate_id in
            select r.id from public.community_rooms r
            where r.artwork_id = p_artwork_id and r.game_mode = 'idle' and r.status = 'active' and r.starts_at <= clock_timestamp() and r.ends_at > clock_timestamp()
            order by r.created_at, r.id
        loop
            perform private.settle_community_progress(v_candidate_id);
            perform private.expire_community_reservations(v_candidate_id);
            select * into v_room from public.community_rooms where id = v_candidate_id;
            v_now := clock_timestamp();
            if v_room.status = 'active' and v_room.ends_at > v_now and private.community_player_count(v_room.id, v_now) < v_room.max_players then
                v_room_id := v_room.id;
                exit;
            end if;
        end loop;
    end if;
    if v_room_id is null then
        v_now := clock_timestamp();
        insert into public.community_rooms (artwork_id, game_mode, status, max_players, target_pixels, accumulated_pixels, pixels_per_second, last_calculated_at, starts_at, ends_at)
        values (p_artwork_id, 'idle', 'active', v_settings.room_max_players, v_artwork.required_pixels, 0, 0, v_now, v_now, v_now + make_interval(hours => v_settings.room_duration_hours))
        returning id into v_room_id;
        v_created := true;
    end if;
    perform private.join_community_room(v_room_id);
    select * into v_room from public.community_rooms where id = v_room_id;
    v_now := clock_timestamp();
    v_players := private.community_player_count(v_room_id, v_now);
    return jsonb_build_object('room_id', v_room_id, 'artwork_id', p_artwork_id, 'created_room', v_created, 'player_count', v_players,
        'max_players', v_room.max_players, 'available_slots', greatest(v_room.max_players - v_players, 0),
        'heartbeat_seconds', v_settings.heartbeat_seconds, 'reservation_seconds', v_settings.reservation_seconds, 'server_time', v_now,
        'lease_until', (select lease_until from public.community_members where room_id = v_room_id and user_id = v_user_id));
end;
$function$;

create or replace function public.leave_community_room(p_room_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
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
    perform private.require_active_session();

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
$function$;

create or replace function public.heartbeat_community_room(p_room_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
    v_user_id uuid := auth.uid();
    v_room public.community_rooms%rowtype;
    v_settings public.community_settings%rowtype;
    v_now timestamptz;
    v_lease_until timestamptz;
    v_players integer;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;
    perform private.require_active_session();

    perform pg_advisory_xact_lock(
        hashtextextended(v_user_id::text, 0)
    );

    select *
    into v_room
    from public.community_rooms
    where id = p_room_id
    for update;

    if not found then
        raise exception 'Room not found';
    end if;

    v_now := clock_timestamp();

    if v_room.status <> 'active'
       or v_room.ends_at <= v_now then

        return jsonb_build_object(
            'active', false,
            'reason', 'room_unavailable',
            'server_time', v_now
        );

    end if;

    -- Un heartbeat no puede recuperar un espacio vencido.
    if not private.community_member_is_active(
        p_room_id,
        v_user_id,
        v_now
    ) then

        return jsonb_build_object(
            'active', false,
            'reason', 'reservation_expired',
            'server_time', v_now
        );

    end if;

    select *
    into v_settings
    from public.community_settings
    where game_mode = v_room.game_mode
      and active = true;

    if not found then
        raise exception 'Game mode unavailable';
    end if;

    v_lease_until := v_now + make_interval(
        secs => v_settings.reservation_seconds
    );

    update public.community_members
    set
        last_seen_at = v_now,
        lease_until = v_lease_until
    where room_id = p_room_id
      and user_id = v_user_id;

    v_players := private.community_player_count(
        p_room_id,
        v_now
    );

    return jsonb_build_object(
        'active', true,
        'room_id', p_room_id,
        'player_count', v_players,
        'max_players', v_room.max_players,
        'available_slots',
            greatest(v_room.max_players - v_players, 0),
        'server_time', v_now,
        'lease_until', v_lease_until,
        'heartbeat_seconds', v_settings.heartbeat_seconds
    );

end;
$function$;

create or replace function public.join_community_room(p_room_id uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;
    perform private.require_active_session();

    perform private.join_community_room(p_room_id);
end;
$function$;

create or replace function public.claim_community_reward(p_room_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;
    perform private.require_active_session();

    return private.claim_community_reward(p_room_id);
end;
$function$;

create or replace function public.loan_community_balls(p_room_id uuid, p_balls jsonb, p_duration_hours integer, p_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;
    perform private.require_active_session();

    return private.loan_community_balls(
        p_room_id,
        p_balls,
        p_duration_hours,
        p_request_id
    );
end;
$function$;

create or replace function public.return_community_balls(p_loan_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;
    perform private.require_active_session();

    return private.return_community_balls(p_loan_id);
end;
$function$;

create or replace function public.assign_community_pets(p_room_id uuid, p_pet_pixels jsonb, p_request_id uuid)
returns jsonb
language plpgsql
set search_path to ''
as $function$
begin
    perform private.require_active_session();
    return private.assign_community_pets(p_room_id, p_pet_pixels, p_request_id);
end;
$function$;

create or replace function public.recall_community_pet(p_assignment_id uuid)
returns jsonb
language plpgsql
set search_path to ''
as $function$
begin
    perform private.require_active_session();
    return private.recall_community_pet(p_assignment_id);
end;
$function$;

create or replace function public.sync_community_pet_levels(p_pet_pixels jsonb)
returns jsonb
language plpgsql
set search_path to ''
as $function$
begin
    perform private.require_active_session();
    return private.sync_community_pet_levels(p_pet_pixels);
end;
$function$;

create or replace function public.update_my_profile(p_username text)
returns text
language plpgsql
security definer
set search_path to ''
as $function$
declare
    v_user_id uuid := auth.uid();
    v_username text := pg_catalog.btrim(p_username);
begin
    if v_user_id is null then
        raise exception using
            errcode = '28000',
            message = 'Authentication required';
    end if;
    perform private.require_active_session();

    if v_username is null
       or pg_catalog.char_length(v_username) < 1
       or pg_catalog.char_length(v_username) > 24
       or v_username ~ '[[:cntrl:]]' then
        raise exception using
            errcode = '22023',
            message = 'Invalid player name';
    end if;

    update public.profiles
    set username = v_username
    where id = v_user_id;

    if not found then
        raise exception 'Player profile not found';
    end if;

    return v_username;
end;
$function$;

-- Invitado: clave de salida. Solo la sesión activa del invitado puede pedirla.
create or replace function public.issue_guest_exit_key()
returns text
language plpgsql
set search_path to ''
as $function$
begin
    perform private.require_active_session();
    return private.issue_guest_exit_key();
end;
$function$;

create or replace function public.finish_guest_exit(p_key text)
returns integer
language plpgsql
set search_path to ''
as $function$
begin
    perform private.require_active_session();
    return private.finish_guest_exit(p_key);
end;
$function$;
