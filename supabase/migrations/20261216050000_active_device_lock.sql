-- Dispositivo activo por cuenta.
--
-- La cuenta de Google queda vinculada en todos los celulares, pero solo uno es
-- "el que juega". Al abrir el juego, un celular se declara el activo
-- (claim_active_device). Los demás se enteran con check_active_device, se
-- pausan y muestran "Cerrar juego". No se cierra su sesión de Google: al abrir
-- otra vez sincronizan y bajan lo más nuevo de la nube.
--
-- El servidor también rechaza escrituras de un celular que no es el activo: el
-- cliente manda su id en el header x-device-id y private.active_user_session()
-- lo compara. Las lecturas no cambian. Los invitados (anónimos) no se bloquean.

-- 1. Quién es el dispositivo activo de cada cuenta. Solo se toca desde
--    funciones; no se expone a la API.
create table if not exists private.active_devices (
  user_id uuid primary key references auth.users (id) on delete cascade,
  device_id text not null check (char_length(device_id) between 8 and 64),
  claimed_at timestamptz not null default now()
);

alter table private.active_devices enable row level security;
revoke all on table private.active_devices from public, anon, authenticated;

-- 2. La sesión existe en auth.sessions (lo que hacía active_user_session).
create or replace function private.session_exists()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select
    coalesce(auth.jwt() ->> 'role', '') <> 'authenticated'
    or exists (
      select 1
      from auth.sessions as s
      where s.id = (auth.jwt() ->> 'session_id')::uuid
        and s.user_id = auth.uid()
    );
$$;

-- 3. El header x-device-id es el dispositivo activo de la cuenta. Sin fila para
--    la cuenta, o siendo invitado, no hay bloqueo.
create or replace function private.device_is_active()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select
    coalesce(auth.jwt() ->> 'role', '') <> 'authenticated'
    or coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
    or not exists (
      select 1 from private.active_devices as d where d.user_id = auth.uid()
    )
    or exists (
      select 1
      from private.active_devices as d
      where d.user_id = auth.uid()
        and d.device_id = coalesce(
          (nullif(current_setting('request.headers', true), '')::json)
            ->> 'x-device-id',
          ''
        )
    );
$$;

-- 4. Las escrituras (partida, Comunidad, perfil) ya llaman a esta función:
--    ahora exige sesión activa Y dispositivo activo.
create or replace function private.active_user_session()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select private.session_exists() and private.device_is_active();
$$;

revoke all on function private.session_exists() from public;
revoke all on function private.device_is_active() from public;
grant execute on function private.session_exists() to anon, authenticated;
grant execute on function private.device_is_active() to anon, authenticated;

-- 5. Declarar este celular como el activo.
create or replace function public.claim_active_device(p_device_id text)
returns void
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.session_exists() then
    raise exception 'session_ended' using errcode = '42501';
  end if;
  -- Un invitado no necesita bloqueo.
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    return;
  end if;
  if p_device_id is null or char_length(p_device_id) not between 8 and 64 then
    raise exception 'invalid_device' using errcode = '22023';
  end if;

  insert into private.active_devices as d (user_id, device_id, claimed_at)
  values (v_user, p_device_id, now())
  on conflict (user_id) do update
    set device_id = excluded.device_id,
        claimed_at = excluded.claimed_at;
end;
$$;

-- 6. Preguntar si este celular sigue siendo el activo.
create or replace function public.check_active_device(p_device_id text)
returns boolean
language plpgsql
stable
security definer
set search_path to ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.session_exists() then
    return false;
  end if;
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    return true;
  end if;
  return not exists (
      select 1 from private.active_devices as d where d.user_id = auth.uid()
    )
    or exists (
      select 1
      from private.active_devices as d
      where d.user_id = auth.uid()
        and d.device_id = p_device_id
    );
end;
$$;

revoke all on function public.claim_active_device(text) from public, anon;
revoke all on function public.check_active_device(text) from public, anon;
grant execute on function public.claim_active_device(text) to authenticated;
grant execute on function public.check_active_device(text) to authenticated;
