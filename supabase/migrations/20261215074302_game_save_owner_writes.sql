-- Cloud saves may be written only by a linked, non-anonymous owner.
revoke insert, update on table public.game_saves from public, anon;
grant insert, update on table public.game_saves to authenticated;

create policy "Insert own linked save"
on public.game_saves
for insert
to authenticated
with check (
    user_id = (select auth.uid())
    and coalesce(
        (select (auth.jwt() ->> 'is_anonymous')::boolean),
        false
    ) = false
);

create policy "Update own linked save"
on public.game_saves
for update
to authenticated
using (
    user_id = (select auth.uid())
    and coalesce(
        (select (auth.jwt() ->> 'is_anonymous')::boolean),
        false
    ) = false
)
with check (
    user_id = (select auth.uid())
    and coalesce(
        (select (auth.jwt() ->> 'is_anonymous')::boolean),
        false
    ) = false
);

create or replace function public.set_game_saves_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
    if tg_op = 'UPDATE' then
        if new.user_id is distinct from old.user_id then
            raise exception 'A cloud save cannot change owners'
                using errcode = '22023';
        end if;
        if new.revision is distinct from old.revision + 1 then
            raise exception 'Cloud save revision must increase by one'
                using errcode = '22023';
        end if;
    else
        new.revision := 1;
    end if;
    new.updated_at := pg_catalog.now();
    return new;
end;
$function$;

revoke all on function public.set_game_saves_updated_at()
    from public, anon, authenticated;

create trigger game_saves_set_updated_at
before insert or update on public.game_saves
for each row
execute function public.set_game_saves_updated_at();
