-- Visitantes en Home: quien visita a un amigo aparece caminando en su casa.
--
-- Reglas:
--   * Cuenta cualquier visita, aunque solo haya mirado.
--   * Cada visita se ve una sola vez; volver a visitar cuenta de nuevo.
--   * Máximo 3 visitantes a la vez; los demás esperan a la siguiente entrada.
--   * Cada jugador elige en su Perfil con qué personaje lo ven (1 o 2).
--   * El visitante llega con sus mascotas; el juego elige hasta 3 al azar.
--
-- Requiere 20261216090000_friend_visits.sql.

alter table public.profiles
    add column visitor_character smallint not null default 1
    check (visitor_character in (1, 2));

create table private.friend_home_views (
    visitor_id uuid not null references public.profiles(id) on delete cascade,
    host_id uuid not null references public.profiles(id) on delete cascade,
    visited_at timestamptz not null default clock_timestamp(),
    seen_at timestamptz,
    primary key (host_id, visitor_id),
    check (visitor_id <> host_id)
);

alter table private.friend_home_views enable row level security;
revoke all on private.friend_home_views from public, anon, authenticated;

create function public.set_my_character(p_character integer)
returns integer
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
begin
    if v_user_id is null then
        raise exception using errcode = '28000', message = 'Authentication required';
    end if;
    perform private.require_active_session();
    if p_character is null or p_character not in (1, 2) then
        raise exception using errcode = '22023', message = 'Invalid character';
    end if;
    update public.profiles set visitor_character = p_character where id = v_user_id;
    if not found then
        raise exception 'Player profile not found';
    end if;
    return p_character;
end;
$$;

-- Entrega a los visitantes que aún no he visto y los da por vistos.
create function public.claim_home_visitors(p_limit integer default 3)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
    v_result jsonb;
begin
    perform private.require_active_session();
    with picked as (
        select v.visitor_id
        from private.friend_home_views v
        where v.host_id = v_user_id and v.seen_at is null
          and private.are_friends(v_user_id, v.visitor_id)
        order by v.visited_at desc
        limit least(greatest(coalesce(p_limit, 0), 0), 3)
        for update
    ),
    seen as (
        update private.friend_home_views v
        set seen_at = clock_timestamp()
        from picked
        where v.host_id = v_user_id and v.visitor_id = picked.visitor_id
        returning v.visitor_id, v.visited_at
    )
    select coalesce(jsonb_agg(
        jsonb_build_object(
            'username', p.username,
            'character', p.visitor_character,
            'pet_pixels', coalesce(g.save_data #> '{progress,home_pet_construction_pixels}', '{}'::jsonb),
            'working_pet_ids', (
                select coalesce(jsonb_agg(distinct a.pet_id), '[]'::jsonb)
                from private.community_pet_assignments a
                where a.user_id = p.id and a.returned_at is null and a.return_at > clock_timestamp()
            )
        )
        order by s.visited_at), '[]'::jsonb)
    into v_result
    from seen s
    join public.profiles p on p.id = s.visitor_id
    left join public.game_saves g on g.user_id = s.visitor_id;
    return v_result;
end;
$$;

revoke all on function public.set_my_character(integer), public.claim_home_visitors(integer)
from public, anon;

grant execute on function public.set_my_character(integer), public.claim_home_visitors(integer)
to authenticated;

-- Igual que antes, y además anota la visita.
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

    insert into private.friend_home_views (visitor_id, host_id)
    values (v_user_id, p_user_id)
    on conflict (host_id, visitor_id)
    do update set visited_at = clock_timestamp(), seen_at = null;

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
