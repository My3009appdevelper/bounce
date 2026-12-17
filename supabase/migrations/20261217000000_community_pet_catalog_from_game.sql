-- El catálogo de mascotas es el del juego (lib/features/pets/catalog). En vez de
-- copiar cada mascota nueva a mano, el cliente avisa las que tiene antes de
-- mandarlas a una obra. Una que ya estaba no se cambia.
create function private.register_community_pets(p_pets jsonb)
returns void
language plpgsql security definer
set search_path = ''
as $$
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;
    if p_pets is null or jsonb_typeof(p_pets) <> 'object' then
        raise exception 'Invalid pet catalog';
    end if;

    insert into private.community_pet_catalog (pet_id, base_pixels)
    select key, value::integer
    from jsonb_each_text(p_pets)
    where key ~ '^[a-z0-9_]{1,64}$' and value ~ '^[1-9][0-9]{0,6}$'
    on conflict (pet_id) do nothing;
end;
$$;

create function public.register_community_pets(p_pets jsonb)
returns void
language sql security invoker
set search_path = ''
begin atomic
    select private.register_community_pets(p_pets);
end;

revoke all on function
    private.register_community_pets(jsonb),
    public.register_community_pets(jsonb)
from public, anon, authenticated;

grant execute on function
    private.register_community_pets(jsonb),
    public.register_community_pets(jsonb)
to authenticated;
