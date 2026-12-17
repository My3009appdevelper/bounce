-- Marca a un invitado como desactivado cuando su celular se queda con la nube
-- de otra cuenta de Google, y regresa sus mascotas en ese mismo paso.
--
-- El celular pide una clave secreta mientras todavía es invitado. El servidor
-- solo guarda el hash de la clave, así que solo ese celular puede marcar a su
-- invitado. Con "Guardado local" no se llama a finish_guest_exit.

create table if not exists public.guest_exits (
    guest_id uuid primary key references auth.users (id) on delete cascade,
    key_hash text,
    key_expires_at timestamptz not null,
    created_at timestamptz not null default now(),
    deactivated_at timestamptz,
    replaced_by uuid references auth.users (id) on delete set null,
    constraint guest_exits_replaced_by_other
        check (replaced_by is null or replaced_by <> guest_id)
);

alter table public.guest_exits enable row level security;
revoke all on public.guest_exits from public, anon, authenticated;

create function private.issue_guest_exit_key()
returns text
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_key text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    if not exists (
        select 1 from auth.users u where u.id = v_user_id and u.is_anonymous
    ) then
        raise exception 'Only guest accounts can request an exit key';
    end if;

    insert into public.guest_exits as g (guest_id, key_hash, key_expires_at)
    values (
        v_user_id,
        encode(sha256(convert_to(v_key, 'UTF8')), 'hex'),
        now() + interval '30 days'
    )
    on conflict (guest_id) do update
        set key_hash = excluded.key_hash,
            key_expires_at = excluded.key_expires_at
        where g.deactivated_at is null;

    return v_key;
end;
$$;

create function public.issue_guest_exit_key()
returns text
language sql security invoker
set search_path = ''
begin atomic
    select private.issue_guest_exit_key();
end;

create function private.finish_guest_exit(p_key text)
returns integer
language plpgsql security definer
set search_path = ''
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
    end loop;

    update public.guest_exits g
    set deactivated_at = now(),
        replaced_by = v_user_id,
        key_hash = null
    where g.guest_id = v_guest_id;

    return v_returned;
end;
$$;

create function public.finish_guest_exit(p_key text)
returns integer
language sql security invoker
set search_path = ''
begin atomic
    select private.finish_guest_exit(p_key);
end;

revoke all on function
    private.issue_guest_exit_key(),
    private.finish_guest_exit(text),
    public.issue_guest_exit_key(),
    public.finish_guest_exit(text)
from public, anon, authenticated;

grant execute on function
    private.issue_guest_exit_key(),
    private.finish_guest_exit(text),
    public.issue_guest_exit_key(),
    public.finish_guest_exit(text)
to authenticated;
