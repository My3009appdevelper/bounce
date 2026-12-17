-- Al eliminar al jugador invitado, su lugar en la sala se libera al instante.
--
-- finish_guest_exit regresa las mascotas del invitado. Antes dejaba su
-- membresía en la sala hasta que vencía la reserva (90 s). Ahora la cierra en
-- el mismo momento, así la sala no cuenta a un jugador que ya no existe.

create or replace function private.finish_guest_exit(p_key text)
returns integer
language plpgsql
security definer
set search_path to ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_guest_id uuid;
    v_room_id uuid;
    v_cursor timestamptz;
    v_count integer;
    v_returned integer := 0;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    if exists (
        select 1 from auth.users u where u.id = v_user_id and u.is_anonymous
    ) then
        raise exception 'A signed-in account is required';
    end if;

    select g.guest_id into v_guest_id
    from public.guest_exits g
    where g.key_hash = encode(sha256(convert_to(p_key, 'UTF8')), 'hex')
      and g.deactivated_at is null
      and g.key_expires_at > now()
      and g.guest_id <> v_user_id
    for update;

    if v_guest_id is null then
        return null;
    end if;

    perform pg_advisory_xact_lock(hashtextextended(v_guest_id::text, 0));

    for v_room_id in
        select distinct p.room_id
        from private.community_pet_assignments p
        where p.user_id = v_guest_id and p.returned_at is null
    loop
        perform private.settle_community_progress(v_room_id);

        select r.last_calculated_at into strict v_cursor
        from public.community_rooms r
        where r.id = v_room_id;

        update private.community_pet_assignments p
        set returned_at = greatest(p.assigned_at, least(p.return_at, v_cursor))
        where p.room_id = v_room_id
          and p.user_id = v_guest_id
          and p.returned_at is null;
        get diagnostics v_count = row_count;
        v_returned := v_returned + v_count;

        update public.community_rooms r
        set pixels_per_second = private.community_pet_room_rate(v_room_id, v_cursor)
        where r.id = v_room_id and r.status = 'active';

        -- El invitado ya no existe: su lugar en la sala se libera al instante.
        update public.community_members m
        set last_seen_at = clock_timestamp(),
            lease_until = clock_timestamp(),
            left_at = clock_timestamp()
        where m.room_id = v_room_id
          and m.user_id = v_guest_id
          and m.left_at is null;
    end loop;

    update public.guest_exits g
    set deactivated_at = now(),
        replaced_by = v_user_id,
        key_hash = null
    where g.guest_id = v_guest_id;

    return v_returned;
end;
$$;
