-- Visitas a amigos: globitos de material y regalos.
--
-- Reglas:
--   * Una visita con premio por amigo cada 24 horas y máximo 5 en 24 horas.
--     Mirar el Home sigue siendo libre.
--   * En una visita con premio se recogen hasta 3 globitos y se deja 1 regalo.
--     La cantidad de cada globito la pone el juego con el nivel de las mascotas
--     de quien visita; aquí solo se cuentan.
--   * Al visitado no se le quita nada. El regalo son 50 de un material al azar
--     que recoge desde su pestaña Amigos.
--
-- Requiere 20261216080000_friends.sql.

create table private.friend_visits (
    id uuid primary key default gen_random_uuid(),
    visitor_id uuid not null references public.profiles(id) on delete cascade,
    host_id uuid not null references public.profiles(id) on delete cascade,
    created_at timestamptz not null default clock_timestamp(),
    collected_pet_ids text[] not null default '{}',
    gift_material text,
    gift_amount integer check (gift_amount > 0),
    gifted_at timestamptz,
    claimed_at timestamptz,
    check (visitor_id <> host_id)
);

create index friend_visits_visitor on private.friend_visits (visitor_id, created_at);
create index friend_visits_gifts on private.friend_visits (host_id)
    where gifted_at is not null and claimed_at is null;

alter table private.friend_visits enable row level security;
revoke all on private.friend_visits from public, anon, authenticated;

create function private.are_friends(p_first uuid, p_second uuid)
returns boolean
language sql stable
set search_path = ''
as $$
    select exists (
        select 1 from private.friend_links l
        where l.status = 'accepted'
          and ((l.requester_id = p_first and l.addressee_id = p_second)
            or (l.requester_id = p_second and l.addressee_id = p_first))
    );
$$;

-- La visita con premio a ese amigo que sigue vigente, si hay.
create function private.current_friend_visit(p_visitor uuid, p_host uuid)
returns private.friend_visits
language sql stable
set search_path = ''
as $$
    select v.*
    from private.friend_visits v
    where v.visitor_id = p_visitor and v.host_id = p_host
      and v.created_at > clock_timestamp() - interval '24 hours'
    order by v.created_at desc
    limit 1;
$$;

create function private.friend_visit_status(p_visitor uuid, p_host uuid)
returns jsonb
language plpgsql stable
set search_path = ''
as $$
declare
    v_visit private.friend_visits := private.current_friend_visit(p_visitor, p_host);
begin
    return jsonb_build_object(
        'can_reward', v_visit.id is not null or (
            select count(*) from private.friend_visits v
            where v.visitor_id = p_visitor and v.created_at > clock_timestamp() - interval '24 hours'
        ) < 5,
        'collected', to_jsonb(coalesce(v_visit.collected_pet_ids, '{}'::text[])),
        'gifted', v_visit.gifted_at is not null
    );
end;
$$;

-- Devuelve la visita con premio vigente o la abre si aún quedan.
create function private.open_friend_visit(p_visitor uuid, p_host uuid)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
    v_visit private.friend_visits;
    v_id uuid;
begin
    -- Los topes se cuentan de uno en uno por jugador.
    perform pg_advisory_xact_lock(hashtextextended('friend_visit:' || p_visitor::text, 0));
    if not private.are_friends(p_visitor, p_host) then
        raise exception 'friend_not_friends';
    end if;
    v_visit := private.current_friend_visit(p_visitor, p_host);
    if v_visit.id is not null then
        return v_visit.id;
    end if;
    if (select count(*) from private.friend_visits v
        where v.visitor_id = p_visitor and v.created_at > clock_timestamp() - interval '24 hours') >= 5 then
        raise exception 'friend_visit_limit';
    end if;
    insert into private.friend_visits (visitor_id, host_id)
    values (p_visitor, p_host)
    returning id into v_id;
    return v_id;
end;
$$;

revoke all on function
    private.are_friends(uuid, uuid),
    private.current_friend_visit(uuid, uuid),
    private.friend_visit_status(uuid, uuid),
    private.open_friend_visit(uuid, uuid)
from public, anon, authenticated;

create function public.collect_visit_material(p_friend_id uuid, p_pet_id text)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
    v_id uuid;
    v_collected text[];
begin
    perform private.require_active_session();
    if p_pet_id is null or char_length(p_pet_id) not between 1 and 64 then
        raise exception 'friend_visit_collected';
    end if;
    v_id := private.open_friend_visit(v_user_id, p_friend_id);
    select v.collected_pet_ids into v_collected
    from private.friend_visits v where v.id = v_id for update;
    if p_pet_id = any (v_collected) then
        raise exception 'friend_visit_collected';
    end if;
    if cardinality(v_collected) >= 3 then
        raise exception 'friend_visit_full';
    end if;
    update private.friend_visits v
    set collected_pet_ids = v.collected_pet_ids || p_pet_id
    where v.id = v_id;
end;
$$;

create function public.leave_friend_gift(p_friend_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
    v_materials constant text[] := array['ramas', 'hojas', 'piedra', 'madera', 'mineral'];
    v_id uuid;
begin
    perform private.require_active_session();
    v_id := private.open_friend_visit(v_user_id, p_friend_id);
    update private.friend_visits v
    set gift_material = v_materials[1 + floor(random() * cardinality(v_materials))::integer],
        gift_amount = 50,
        gifted_at = clock_timestamp()
    where v.id = v_id and v.gifted_at is null;
    if not found then
        raise exception 'friend_gift_done';
    end if;
end;
$$;

-- Recoge de una vez todos los regalos que me dejaron.
create function public.claim_friend_gifts()
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
    v_result jsonb;
begin
    perform private.require_active_session();
    with claimed as (
        update private.friend_visits v
        set claimed_at = clock_timestamp()
        where v.host_id = v_user_id and v.gifted_at is not null and v.claimed_at is null
        returning v.gift_material, v.gift_amount
    )
    select coalesce(jsonb_agg(
        jsonb_build_object('material', c.gift_material, 'amount', c.gift_amount)), '[]'::jsonb)
    into v_result
    from claimed c;
    return v_result;
end;
$$;

revoke all on function
    public.collect_visit_material(uuid, text),
    public.leave_friend_gift(uuid),
    public.claim_friend_gifts()
from public, anon;

grant execute on function
    public.collect_visit_material(uuid, text),
    public.leave_friend_gift(uuid),
    public.claim_friend_gifts()
to authenticated;

-- Las listas ahora traen los regalos por recoger.
create or replace function public.get_friends()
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
        ),
        'gifts', (
            select coalesce(jsonb_agg(
                jsonb_build_object('username', p.username, 'material', v.gift_material,
                                   'amount', v.gift_amount)
                order by v.gifted_at, v.id), '[]'::jsonb)
            from private.friend_visits v
            join public.profiles p on p.id = v.visitor_id
            where v.host_id = v_user_id and v.gifted_at is not null and v.claimed_at is null
        )
    );
end;
$$;

-- La visita ahora dice qué premio queda con ese amigo.
create or replace function public.get_friend_home(p_user_id uuid)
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
    if not private.are_friends(v_user_id, p_user_id) then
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
        ),
        'visit', private.friend_visit_status(v_user_id, p_user_id)
    );
end;
$$;
