-- Los visitantes se quedan un rato (de reloj) en vez de verse una sola vez.
--
-- Reglas:
--   * El tiempo corre desde que el dueño de casa los ve, aunque cierre la app.
--   * Quien recogió un globito o dejó regalo se queda más tiempo.
--   * Cuántos caben y cuánto duran lo manda el juego (HomeVisitors).
--
-- Requiere 20261216100000_home_visitors.sql.

alter table private.friend_home_views
    add column interacted boolean not null default false;

-- Recoger un globito o dejar regalo marca la visita.
create function private.mark_visit_interaction()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    update private.friend_home_views v
    set interacted = true
    where v.host_id = new.host_id and v.visitor_id = new.visitor_id;
    return new;
end;
$$;

create trigger friend_visit_interaction
    after update of collected_pet_ids, gifted_at on private.friend_visits
    for each row execute function private.mark_visit_interaction();

-- Una visita nueva empieza de cero si la anterior ya se había visto.
create function private.reset_visit_interaction()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    new.interacted := false;
    return new;
end;
$$;

create trigger friend_home_view_again
    before update of visited_at on private.friend_home_views
    for each row when (old.seen_at is not null)
    execute function private.reset_visit_interaction();

revoke all on function private.mark_visit_interaction(), private.reset_visit_interaction()
from public, anon, authenticated;

drop function public.claim_home_visitors(integer);

-- Quién está en mi casa ahora: los que siguen dentro de su tiempo y los nuevos.
create function public.claim_home_visitors(
    p_limit integer default 10,
    p_stay_seconds integer default 300,
    p_long_stay_seconds integer default 900
)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
    v_user_id uuid := private.require_friends_user();
    v_now timestamptz := clock_timestamp();
    v_stay interval := make_interval(secs => least(greatest(coalesce(p_stay_seconds, 0), 0), 86400));
    v_long interval := make_interval(secs => least(greatest(coalesce(p_long_stay_seconds, 0), 0), 86400));
    v_result jsonb;
begin
    perform private.require_active_session();
    with picked as (
        select v.visitor_id
        from private.friend_home_views v
        where v.host_id = v_user_id
          and private.are_friends(v_user_id, v.visitor_id)
          and (v.seen_at is null
               or v.seen_at + case when v.interacted then v_long else v_stay end > v_now)
        -- Primero los que ya están, para que no los saque uno nuevo.
        order by (v.seen_at is not null) desc, v.visited_at desc
        limit least(greatest(coalesce(p_limit, 0), 0), 30)
        for update
    ),
    seen as (
        update private.friend_home_views v
        set seen_at = coalesce(v.seen_at, v_now)
        from picked
        where v.host_id = v_user_id and v.visitor_id = picked.visitor_id
        returning v.visitor_id, v.visited_at, v.seen_at, v.interacted
    )
    select coalesce(jsonb_agg(
        jsonb_build_object(
            'user_id', p.id,
            'username', p.username,
            'character', p.visitor_character,
            'visited_at', s.visited_at,
            'seconds_left', extract(epoch from
                s.seen_at + case when s.interacted then v_long else v_stay end - v_now),
            'pet_pixels', coalesce(g.save_data #> '{progress,home_pet_construction_pixels}', '{}'::jsonb),
            'working_pet_ids', (
                select coalesce(jsonb_agg(distinct a.pet_id), '[]'::jsonb)
                from private.community_pet_assignments a
                where a.user_id = p.id and a.returned_at is null and a.return_at > v_now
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

revoke all on function public.claim_home_visitors(integer, integer, integer) from public, anon;
grant execute on function public.claim_home_visitors(integer, integer, integer) to authenticated;
