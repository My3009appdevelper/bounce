-- claim_active_device ahora avisa si antes había otro celular activo.
--
-- Devuelve true cuando la cuenta tenía un dispositivo activo distinto al que
-- llama (este celular le quitó el lugar). El juego lo usa al abrir: si otro
-- celular jugó mientras tanto y los dos lados cambiaron, se queda la nube.
-- Devuelve false si no había dispositivo activo, si ya era este mismo, o si
-- el jugador es invitado.
--
-- Cambia el tipo de retorno (void -> boolean), por eso se borra y se crea.

drop function if exists public.claim_active_device(text);

create function public.claim_active_device(p_device_id text)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_user uuid := auth.uid();
  v_previous text;
begin
  if v_user is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.session_exists() then
    raise exception 'session_ended' using errcode = '42501';
  end if;
  -- Un invitado no necesita bloqueo.
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    return false;
  end if;
  if p_device_id is null or char_length(p_device_id) not between 8 and 64 then
    raise exception 'invalid_device' using errcode = '22023';
  end if;

  select d.device_id
    into v_previous
    from private.active_devices as d
   where d.user_id = v_user
   for update;

  insert into private.active_devices as d (user_id, device_id, claimed_at)
  values (v_user, p_device_id, now())
  on conflict (user_id) do update
    set device_id = excluded.device_id,
        claimed_at = excluded.claimed_at;

  return v_previous is not null and v_previous <> p_device_id;
end;
$$;

revoke all on function public.claim_active_device(text) from public, anon;
grant execute on function public.claim_active_device(text) to authenticated;
