-- Permite que una sesión autenticada cambie únicamente su nombre público.
-- La función no acepta un user_id: siempre toma el propietario de auth.uid().
create or replace function public.update_my_profile(p_username text)
returns text
language plpgsql
security definer
set search_path to ''
as $function$
declare
    v_user_id uuid := auth.uid();
    v_username text := pg_catalog.btrim(p_username);
begin
    if v_user_id is null then
        raise exception using
            errcode = '28000',
            message = 'Authentication required';
    end if;

    if v_username is null
       or pg_catalog.char_length(v_username) < 1
       or pg_catalog.char_length(v_username) > 24
       or v_username ~ '[[:cntrl:]]' then
        raise exception using
            errcode = '22023',
            message = 'Invalid player name';
    end if;

    update public.profiles
    set username = v_username
    where id = v_user_id;

    if not found then
        raise exception 'Player profile not found';
    end if;

    return v_username;
end;
$function$;

revoke all on function public.update_my_profile(text)
    from public, anon, authenticated;
grant execute on function public.update_my_profile(text)
    to authenticated;
