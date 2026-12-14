-- Desbloqueo permanente independiente de la pantalla que esté abierta.

create or replace function private.unlock_community_artwork_on_completion()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
    if new.status = 'completed'
       and old.status is distinct from 'completed' then
        insert into public.community_unlocks (user_id, artwork_id)
        select m.user_id, new.artwork_id
        from public.community_members m
        where m.room_id = new.id
          and m.contributed_pixels > 0
        on conflict (user_id, artwork_id) do nothing;
    end if;

    return new;
end;
$function$;

drop trigger if exists community_unlocks_after_completion
    on public.community_rooms;

create trigger community_unlocks_after_completion
    after update of status on public.community_rooms
    for each row
    when (new.status = 'completed'
          and old.status is distinct from 'completed')
    execute function private.unlock_community_artwork_on_completion();
