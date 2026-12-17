-- Amigos.
--
-- Cada jugador con cuenta vinculada tiene un código de 8 caracteres. Quien lo
-- escribe manda una solicitud y la otra persona decide. Entre amigos se puede
-- visitar el Home activo (solo mirar). También se puede mandar solicitud a
-- alguien que aparece en la clasificación de una sala de Comunidad.
--
-- Reglas:
--   * Invitados (anónimos) no usan Amigos: su partida no se guarda en la nube.
--   * Máximo 50 amigos.
--   * Máximo 30 solicitudes sin responder recibidas y 30 enviadas.
--   * Rechazar borra la solicitud; bloquear impide que vuelva a mandar.
--   * Las tablas viven en private: solo se tocan desde estas funciones.
--
-- Requiere 20261216030000_active_session_checks.sql (usa
-- private.require_active_session()).

create table private.friend_codes (
    user_id uuid primary key references public.profiles(id) on delete cascade,
    code text not null unique check (code ~ '^[A-HJ-NP-Z2-9]{8}$'),
    created_at timestamptz not null default now()
);

create table private.friend_links (
    requester_id uuid not null references public.profiles(id) on delete cascade,
    addressee_id uuid not null references public.profiles(id) on delete cascade,
    status text not null default 'pending' check (status in ('pending', 'accepted')),
    created_at timestamptz not null default now(),
    responded_at timestamptz,
    primary key (requester_id, addressee_id),
    check (requester_id <> addressee_id)
);

-- Una sola relación por pareja, sin importar quién la pidió.
create unique index friend_links_pair on private.friend_links
    (least(requester_id, addressee_id), greatest(requester_id, addressee_id));
create index friend_links_addressee on private.friend_links (addressee_id, status);

create table private.friend_blocks (
    blocker_id uuid not null references public.profiles(id) on delete cascade,
    blocked_id uuid not null references public.profiles(id) on delete cascade,
    created_at timestamptz not null default now(),
    primary key (blocker_id, blocked_id),
    check (blocker_id <> blocked_id)
);

alter table private.friend_codes enable row level security;
alter table private.friend_links enable row level security;
alter table private.friend_blocks enable row level security;

revoke all on private.friend_codes, private.friend_links, private.friend_blocks
    from public, anon, authenticated;

-- Jugador de la petición: con sesión y con cuenta vinculada.
create function private.require_friends_user()
returns uuid
language plpgsql stable
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
begin
    if v_user_id is null then
        raise exception 'Authentication required' using errcode = '28000';
    end if;
    if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
        raise exception 'friends_account_required' using errcode = '42501';
    end if;
    return v_user_id;
end;
$$;

-- Código del jugador; se crea la primera vez. Sin 0, O, 1 ni I para que no se
-- confundan al copiarlo a mano.
create function private.ensure_friend_code(p_user_id uuid)
returns text
language plpgsql
set search_path = ''
as $$
declare
    v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    v_bytes bytea;
    v_code text;
begin
    loop
        select c.code into v_code from private.friend_codes c where c.user_id = p_user_id;
        if found then
            return v_code;
        end if;

        -- Bytes de un uuid v4 sin los dos que llevan bits fijos (6 y 8).
        v_bytes := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
        select string_agg(substr(v_alphabet, get_byte(v_bytes, i) % 32 + 1, 1), '' order by n)
        into v_code
        from unnest(array[0, 1, 2, 3, 4, 5, 10, 11]) with ordinality as b(i, n);

        insert into private.friend_codes (user_id, code)
        values (p_user_id, v_code)
        on conflict do nothing;
    end loop;
end;
$$;

create function private.friend_count(p_user_id uuid)
returns integer
language sql stable
set search_path = ''
as $$
    select count(*)::integer
    from private.friend_links l
    where l.status = 'accepted' and p_user_id in (l.requester_id, l.addressee_id);
$$;

-- Los cambios que dependen de topes se turnan por jugador, siempre en el mismo
-- orden para no trabarse entre sí.
create function private.lock_friend_pair(p_first uuid, p_second uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
    perform pg_advisory_xact_lock(hashtextextended('friends:' || least(p_first, p_second)::text, 0));
    perform pg_advisory_xact_lock(hashtextextended('friends:' || greatest(p_first, p_second)::text, 0));
end;
$$;

create function private.request_friend(p_user_id uuid, p_target_id uuid)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
    v_link private.friend_links%rowtype;
    v_username text;
    v_status text := 'sent';
begin
    if p_target_id = p_user_id then
        raise exception 'friend_self';
    end if;
    perform private.lock_friend_pair(p_user_id, p_target_id);

    select p.username into v_username from public.profiles p where p.id = p_target_id;
    -- Si me bloqueó, responde igual que si no existiera.
    if not found or exists (
        select 1 from private.friend_blocks b
        where b.blocker_id = p_target_id and b.blocked_id = p_user_id
    ) then
        raise exception 'friend_not_found';
    end if;
    -- Volver a agregar a alguien que yo bloqueé lo desbloquea.
    delete from private.friend_blocks b
    where b.blocker_id = p_user_id and b.blocked_id = p_target_id;

    select * into v_link
    from private.friend_links l
    where (l.requester_id = p_user_id and l.addressee_id = p_target_id)
       or (l.requester_id = p_target_id and l.addressee_id = p_user_id);

    if found then
        if v_link.status = 'accepted' then
            raise exception 'friend_already';
        end if;
        if v_link.requester_id = p_user_id then
            raise exception 'friend_pending';
        end if;
    end if;

    if private.friend_count(p_user_id) >= 50 then
        raise exception 'friend_limit';
    end if;
    if private.friend_count(p_target_id) >= 50 then
        raise exception 'friend_limit_other';
    end if;

    if v_link.requester_id is not null then
        -- La otra persona ya me había mandado solicitud: quedan como amigos.
        update private.friend_links l
        set status = 'accepted', responded_at = now()
        where l.requester_id = p_target_id and l.addressee_id = p_user_id;
        v_status := 'accepted';
    else
        if (select count(*) from private.friend_links l
            where l.addressee_id = p_target_id and l.status = 'pending') >= 30 then
            raise exception 'friend_inbox_full';
        end if;
        if (select count(*) from private.friend_links l
            where l.requester_id = p_user_id and l.status = 'pending') >= 30 then
            raise exception 'friend_sent_full';
        end if;
        insert into private.friend_links (requester_id, addressee_id)
        values (p_user_id, p_target_id);
    end if;

    return jsonb_build_object('status', v_status, 'username', v_username);
end;
$$;

revoke all on function
    private.require_friends_user(),
    private.ensure_friend_code(uuid),
    private.friend_count(uuid),
    private.lock_friend_pair(uuid, uuid),
    private.request_friend(uuid, uuid)
from public, anon, authenticated;

-- Mi código y mis listas.
create function public.get_friends()
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
    v_code text := private.ensure_friend_code(v_user_id);
begin
    return jsonb_build_object(
        'code', v_code,
        'max_friends', 50,
        'friends', (
            select coalesce(jsonb_agg(
                jsonb_build_object('user_id', p.id, 'username', p.username)
                order by lower(p.username), p.id), '[]'::jsonb)
            from private.friend_links l
            join public.profiles p on p.id =
                case when l.requester_id = v_user_id then l.addressee_id else l.requester_id end
            where l.status = 'accepted' and v_user_id in (l.requester_id, l.addressee_id)
        ),
        'incoming', (
            select coalesce(jsonb_agg(
                jsonb_build_object('user_id', p.id, 'username', p.username)
                order by l.created_at, p.id), '[]'::jsonb)
            from private.friend_links l
            join public.profiles p on p.id = l.requester_id
            where l.status = 'pending' and l.addressee_id = v_user_id
        ),
        'outgoing', (
            select coalesce(jsonb_agg(
                jsonb_build_object('user_id', p.id, 'username', p.username)
                order by l.created_at, p.id), '[]'::jsonb)
            from private.friend_links l
            join public.profiles p on p.id = l.addressee_id
            where l.status = 'pending' and l.requester_id = v_user_id
        ),
        'blocked', (
            select coalesce(jsonb_agg(
                jsonb_build_object('user_id', p.id, 'username', p.username)
                order by b.created_at, p.id), '[]'::jsonb)
            from private.friend_blocks b
            join public.profiles p on p.id = b.blocked_id
            where b.blocker_id = v_user_id
        )
    );
end;
$$;

create function public.send_friend_request(p_code text)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
    v_target uuid;
begin
    perform private.require_active_session();
    select c.user_id into v_target
    from private.friend_codes c
    where c.code = upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
    if not found then
        raise exception 'friend_not_found';
    end if;
    return private.request_friend(v_user_id, v_target);
end;
$$;

-- Desde la clasificación de una sala: los dos tienen que ser de esa sala.
create function public.send_room_friend_request(p_room_id uuid, p_user_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
begin
    perform private.require_active_session();
    if not exists (
        select 1 from public.community_members m
        where m.room_id = p_room_id and m.user_id = v_user_id
    ) or not exists (
        select 1 from public.community_members m
        join auth.users u on u.id = m.user_id
        where m.room_id = p_room_id and m.user_id = p_user_id
          and not coalesce(u.is_anonymous, false)
    ) then
        raise exception 'friend_not_found';
    end if;
    return private.request_friend(v_user_id, p_user_id);
end;
$$;

create function public.respond_friend_request(p_user_id uuid, p_accept boolean)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
begin
    perform private.require_active_session();
    perform private.lock_friend_pair(v_user_id, p_user_id);

    if not exists (
        select 1 from private.friend_links l
        where l.requester_id = p_user_id and l.addressee_id = v_user_id and l.status = 'pending'
    ) then
        raise exception 'friend_request_gone';
    end if;

    if not coalesce(p_accept, false) then
        delete from private.friend_links l
        where l.requester_id = p_user_id and l.addressee_id = v_user_id;
        return;
    end if;

    if private.friend_count(v_user_id) >= 50 then
        raise exception 'friend_limit';
    end if;
    if private.friend_count(p_user_id) >= 50 then
        raise exception 'friend_limit_other';
    end if;
    update private.friend_links l
    set status = 'accepted', responded_at = now()
    where l.requester_id = p_user_id and l.addressee_id = v_user_id;
end;
$$;

-- Elimina a un amigo o cancela una solicitud enviada.
create function public.remove_friend(p_user_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
begin
    perform private.require_active_session();
    delete from private.friend_links l
    where (l.requester_id = v_user_id and l.addressee_id = p_user_id)
       or (l.requester_id = p_user_id and l.addressee_id = v_user_id);
end;
$$;

create function public.block_player(p_user_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
begin
    perform private.require_active_session();
    if p_user_id is null or p_user_id = v_user_id
       or not exists (select 1 from public.profiles p where p.id = p_user_id) then
        raise exception 'friend_not_found';
    end if;
    perform private.lock_friend_pair(v_user_id, p_user_id);
    delete from private.friend_links l
    where (l.requester_id = v_user_id and l.addressee_id = p_user_id)
       or (l.requester_id = p_user_id and l.addressee_id = v_user_id);
    insert into private.friend_blocks (blocker_id, blocked_id)
    values (v_user_id, p_user_id)
    on conflict do nothing;
end;
$$;

create function public.unblock_player(p_user_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
begin
    perform private.require_active_session();
    delete from private.friend_blocks b
    where b.blocker_id = v_user_id and b.blocked_id = p_user_id;
end;
$$;

-- El Home activo de un amigo, tal como quedó en su último guardado. Solo sale
-- lo necesario para dibujarlo: nada de monedas ni materiales.
create function public.get_friend_home(p_user_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
    v_username text;
    v_save jsonb;
    v_updated timestamptz;
    v_layout jsonb;
begin
    if not exists (
        select 1 from private.friend_links l
        where l.status = 'accepted'
          and ((l.requester_id = v_user_id and l.addressee_id = p_user_id)
            or (l.requester_id = p_user_id and l.addressee_id = v_user_id))
    ) then
        raise exception 'friend_not_friends';
    end if;

    select p.username into v_username from public.profiles p where p.id = p_user_id;
    select s.save_data, s.updated_at into v_save, v_updated
    from public.game_saves s where s.user_id = p_user_id;

    if jsonb_typeof(v_save #> '{home,layouts}') = 'array' then
        select layout into v_layout
        from jsonb_array_elements(v_save #> '{home,layouts}') as layout
        where layout ->> 'id' = v_save #>> '{home,selected_id}'
        limit 1;
    end if;

    return jsonb_build_object(
        'username', v_username,
        'updated_at', v_updated,
        'layout', v_layout,
        'land_level', v_save #> '{progress,home_land_expansion_level}',
        'pet_pixels', coalesce(v_save #> '{progress,home_pet_construction_pixels}', '{}'::jsonb),
        -- Las mascotas que están trabajando en Comunidad no se ven en casa.
        'working_pet_ids', (
            select coalesce(jsonb_agg(distinct a.pet_id), '[]'::jsonb)
            from private.community_pet_assignments a
            where a.user_id = p_user_id and a.returned_at is null and a.return_at > clock_timestamp()
        )
    );
end;
$$;

revoke all on function
    public.get_friends(),
    public.send_friend_request(text),
    public.send_room_friend_request(uuid, uuid),
    public.respond_friend_request(uuid, boolean),
    public.remove_friend(uuid),
    public.block_player(uuid),
    public.unblock_player(uuid),
    public.get_friend_home(uuid)
from public, anon;

grant execute on function
    public.get_friends(),
    public.send_friend_request(text),
    public.send_room_friend_request(uuid, uuid),
    public.respond_friend_request(uuid, boolean),
    public.remove_friend(uuid),
    public.block_player(uuid),
    public.unblock_player(uuid),
    public.get_friend_home(uuid)
to authenticated;

-- La clasificación de la sala ahora dice quién es cada quien y si ya se le puede
-- mandar solicitud.
create or replace function public.get_community_leaderboard(p_room_id uuid, p_limit integer default 20)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $function$
declare
    v_result jsonb;
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;

    select coalesce(jsonb_agg(to_jsonb(t) order by t.position), '[]'::jsonb)
    into v_result
    from (
        select
            row_number() over (order by m.contributed_pixels desc, m.user_id) as position,
            p.username,
            p.avatar_url,
            m.contributed_pixels,
            m.user_id = auth.uid() as is_me,
            m.user_id,
            case
                when m.user_id = auth.uid() then null
                when exists (
                    select 1 from private.friend_links l
                    where l.status = 'accepted'
                      and ((l.requester_id = auth.uid() and l.addressee_id = m.user_id)
                        or (l.requester_id = m.user_id and l.addressee_id = auth.uid()))
                ) then 'friend'
                when exists (
                    select 1 from private.friend_links l
                    where l.requester_id = auth.uid() and l.addressee_id = m.user_id
                ) then 'pending'
                when exists (
                    select 1 from auth.users u where u.id = m.user_id and coalesce(u.is_anonymous, false)
                ) then 'unavailable'
                else 'none'
            end as friend_state
        from public.community_members m
        join public.profiles p on p.id = m.user_id
        where m.room_id = p_room_id and m.contributed_pixels > 0
        order by m.contributed_pixels desc, m.user_id
        limit least(greatest(coalesce(p_limit, 20), 1), 100)
    ) t;

    return v_result;
end;
$function$;
