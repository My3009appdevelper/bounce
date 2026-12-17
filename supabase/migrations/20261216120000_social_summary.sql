-- "¿Qué hay nuevo?": una sola consulta que alimenta los avisos del menú y le
-- dice a cada pantalla si tiene que volver a cargar.
--
-- Requiere 20261216110000_home_visitor_stays.sql.

-- Desde cuándo no abro Comunidad, para avisar de las mascotas que volvieron.
create table private.community_seen (
    user_id uuid primary key references public.profiles(id) on delete cascade,
    seen_at timestamptz not null
);

alter table private.community_seen enable row level security;
revoke all on private.community_seen from public, anon, authenticated;

create function public.get_social_summary()
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_now timestamptz := clock_timestamp();
    v_seen timestamptz;
begin
    if v_user_id is null then
        raise exception using errcode = '28000', message = 'Authentication required';
    end if;
    -- Quien nunca abrió Comunidad solo recibe lo del último día.
    select coalesce(
        (select c.seen_at from private.community_seen c where c.user_id = v_user_id),
        v_now - interval '1 day')
    into v_seen;

    return jsonb_build_object(
        'friend_requests', (
            select count(*) from private.friend_links l
            where l.addressee_id = v_user_id and l.status = 'pending'
        ),
        'friends', (
            select count(*) from private.friend_links l
            where l.status = 'accepted' and v_user_id in (l.requester_id, l.addressee_id)
        ),
        'outgoing', (
            select count(*) from private.friend_links l
            where l.requester_id = v_user_id and l.status = 'pending'
        ),
        'gifts', (
            select count(*) from private.friend_visits v
            where v.host_id = v_user_id and v.gifted_at is not null and v.claimed_at is null
        ),
        'visitors', (
            select count(*) from private.friend_home_views v
            where v.host_id = v_user_id and v.seen_at is null
              and private.are_friends(v_user_id, v.visitor_id)
        ),
        -- Visitantes ya vistos que ganaron más tiempo al interactuar.
        'boosted_visitors', (
            select count(*) from private.friend_home_views v
            where v.host_id = v_user_id and v.interacted
              and v.seen_at > v_now - interval '1 day'
        ),
        'returned_pets', (
            select count(*) from private.community_pet_assignments a
            where a.user_id = v_user_id
              and coalesce(a.returned_at, a.return_at) > v_seen
              and coalesce(a.returned_at, a.return_at) <= v_now
        )
    );
end;
$$;

create function public.mark_community_seen()
returns void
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
    insert into private.community_seen (user_id, seen_at)
    values (v_user_id, clock_timestamp())
    on conflict (user_id) do update set seen_at = excluded.seen_at;
end;
$$;

revoke all on function public.get_social_summary(), public.mark_community_seen()
from public, anon;
grant execute on function public.get_social_summary(), public.mark_community_seen()
to authenticated;
