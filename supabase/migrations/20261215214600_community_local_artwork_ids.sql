-- Las identidades de las construcciones comunitarias pasan al cliente.
--
-- Supabase conserva solo el id estable de cada obra y `required_pixels`, que
-- decide cuándo se completa. Nombre, descripción, imagen, tamaño y escenarios
-- viven en lib/features/community/community_artwork_catalog.dart.
--
-- Reemplaza los UUID por ids locales, quita las columnas de presentación y
-- recrea las dos funciones que declaraban uuid para el id.

create or replace function private.community_artwork_key(p_legacy_id uuid)
returns text
language sql
immutable
set search_path to ''
as $function$
    select case p_legacy_id
        when '387e9683-b452-410a-a5ed-cb658a67ceb7'::uuid then 'apple_tree'
        when '5566f3af-a366-4993-8215-08ae6b80c782'::uuid then 'birch_tree'
        when 'b8455937-31a8-4c39-a463-56265123c3fd'::uuid then 'oak_tree'
        when '00a04e58-d4e4-4b43-8072-f26ab17d6ae0'::uuid then 'pine_tree'
        when '83564c7a-e230-4e06-a274-6ca497527359'::uuid then 'sakura'
        when '39522eee-a653-4574-838b-0dc440c840d8'::uuid then 'weeping_willow'
    end
$function$;

do $$
begin
    if exists (
        select 1
        from public.community_artworks
        where private.community_artwork_key(id) is null
    ) then
        raise exception 'Community artwork without a local id mapping';
    end if;
end
$$;

-- 1. Quitar las FK que apuntan al id uuid.
alter table public.community_rooms drop constraint community_rooms_artwork_id_fkey;
alter table public.community_unlocks drop constraint community_unlocks_artwork_id_fkey;
alter table public.community_rewards drop constraint community_rewards_artwork_id_fkey;

-- 2. La firma con uuid se reemplaza por una con text.
drop function public.join_community_artwork(uuid);

-- 3. Convertir las llaves a ids locales.
alter table public.community_rooms alter column artwork_id type text using private.community_artwork_key(artwork_id);
alter table public.community_unlocks alter column artwork_id type text using private.community_artwork_key(artwork_id);
alter table public.community_rewards alter column artwork_id type text using private.community_artwork_key(artwork_id);
alter table public.community_artworks alter column id drop default;
alter table public.community_artworks alter column id type text using private.community_artwork_key(id);

-- 4. Quitar la presentación del catálogo remoto. `required_pixels` es una
-- columna generada (width * height): se convierte en columna normal con los
-- mismos valores antes de quitar width y height.
alter table public.community_artworks alter column required_pixels drop expression;
alter table public.community_artworks alter column required_pixels set not null;
alter table public.community_artworks drop column name, drop column description, drop column image_path, drop column width, drop column height;

-- 5. Restaurar las FK con los ids nuevos.
alter table public.community_rooms add constraint community_rooms_artwork_id_fkey foreign key (artwork_id) references public.community_artworks (id);
alter table public.community_unlocks add constraint community_unlocks_artwork_id_fkey foreign key (artwork_id) references public.community_artworks (id) on delete cascade;
alter table public.community_rewards add constraint community_rewards_artwork_id_fkey foreign key (artwork_id) references public.community_artworks (id);

-- 6. Recrear la sala con el id text.
create or replace function private.join_community_room(p_room_id uuid) returns void language plpgsql set search_path to '' as $function$
declare
    v_user_id uuid := auth.uid();
    v_room public.community_rooms%rowtype;
    v_settings public.community_settings%rowtype;
    v_now timestamptz;
    v_artwork_id text;
    v_players integer;
begin
    if v_user_id is null then raise exception 'Authentication required'; end if;
    perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));
    select artwork_id into v_artwork_id from public.community_rooms where id = p_room_id;
    if not found then raise exception 'Room not found'; end if;
    perform pg_advisory_xact_lock(hashtextextended('community-artwork:' || v_artwork_id, 0));
    perform private.settle_community_progress(p_room_id);
    perform private.expire_community_reservations(p_room_id);
    select * into v_room from public.community_rooms where id = p_room_id for update;
    v_now := clock_timestamp();
    if v_room.status <> 'active' or v_now < v_room.starts_at or v_now >= v_room.ends_at then raise exception 'Room is not available'; end if;
    select * into v_settings from public.community_settings where game_mode = v_room.game_mode and active = true;
    if not found then raise exception 'Game mode unavailable'; end if;
    if exists (select 1 from public.community_members m join public.community_rooms r on r.id = m.room_id where m.user_id = v_user_id and r.artwork_id = v_room.artwork_id and r.id <> p_room_id and r.status = 'active' and r.ends_at > v_now and private.community_member_is_active(r.id, v_user_id, v_now)) then raise exception 'Player already joined another room'; end if;
    if private.community_member_is_active(p_room_id, v_user_id, v_now) then
        update public.community_members set last_seen_at = v_now, lease_until = v_now + make_interval(secs => v_settings.reservation_seconds) where room_id = p_room_id and user_id = v_user_id;
        return;
    end if;
    v_players := private.community_player_count(p_room_id, v_now);
    if v_players >= v_room.max_players then raise exception 'Room is full'; end if;
    insert into public.community_members (room_id, user_id, joined_at, last_seen_at, lease_until, left_at)
    values (p_room_id, v_user_id, v_now, v_now, v_now + make_interval(secs => v_settings.reservation_seconds), null)
    on conflict (room_id, user_id) do update set left_at = null, last_seen_at = excluded.last_seen_at, lease_until = excluded.lease_until;
end;
$function$;

-- 7. Recrear la entrada pública con el id local.
create function public.join_community_artwork(p_artwork_id text) returns jsonb language plpgsql security definer set search_path to '' as $function$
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

revoke all on function public.join_community_artwork(text) from public, anon;
grant execute on function public.join_community_artwork(text) to authenticated, service_role;

drop function private.community_artwork_key(uuid);
