-- Maram 0.1.0 staging: private single-use device activation state.
-- Apply only after 001_read_pilot.sql on the isolated Maram database.
-- This migration alone does not enable a public QR endpoint or change existing session rules.
begin;
set local lock_timeout='5s';
set local statement_timeout='30s';
do $$
begin
  if to_regnamespace('moldatk_pilot_private') is null or to_regclass('public.profiles') is null
     or to_regclass('auth.sessions') is null then
    raise exception 'Maram read pilot foundation required';
  end if;
end
$$;

create table moldatk_pilot_private.device_activation_codes (
  id uuid primary key default gen_random_uuid(),
  digest bytea not null unique check (octet_length(digest)=32),
  account_id uuid not null references public.profiles(id) on delete cascade,
  issued_by uuid not null references public.profiles(id),
  issued_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  cancelled_at timestamptz,
  consumed_at timestamptz,
  check (expires_at > issued_at)
);
create index moldatk_activation_account_pending on moldatk_pilot_private.device_activation_codes(account_id)
  where consumed_at is null and cancelled_at is null;
create table moldatk_pilot_private.device_sessions (
  activation_id uuid primary key references moldatk_pilot_private.device_activation_codes(id) on delete cascade,
  session_id uuid not null unique,
  account_id uuid not null references public.profiles(id) on delete cascade,
  bound_at timestamptz not null default clock_timestamp(),
  revoked_at timestamptz
);
alter table moldatk_pilot_private.device_activation_codes enable row level security;
alter table moldatk_pilot_private.device_sessions enable row level security;
revoke all on table moldatk_pilot_private.device_activation_codes,
  moldatk_pilot_private.device_sessions from public, anon, authenticated, service_role;

create function public.moldatk_issue_device_activation(p_account uuid)
returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare actor uuid := auth.uid(); token text; exp timestamptz;
begin
  if not exists (select 1 from public.profiles where id=actor and role='super_admin' and is_active) then
    raise exception 'not_authorized' using errcode='42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_account::text,824610));
  if not exists (
    select 1 from public.profiles p join public.generators g on g.id=p.generator_id
    where p.id=p_account and p.is_active and g.status='active' and
      (p.role='generator_admin' or (p.role='employee' and exists (
        select 1 from public.generator_collectors c where c.id=p.id and c.generator_id=p.generator_id and c.is_active)))
  ) then raise exception 'account_unavailable' using errcode='22023'; end if;
  update moldatk_pilot_private.device_activation_codes
  set cancelled_at=clock_timestamp()
  where account_id=p_account and consumed_at is null and cancelled_at is null;
  token := replace(gen_random_uuid()::text||gen_random_uuid()::text,'-','');
  exp := clock_timestamp()+interval '10 minutes';
  insert into moldatk_pilot_private.device_activation_codes(digest,account_id,issued_by,expires_at)
    values(sha256(convert_to(token,'UTF8')),p_account,actor,exp);
  return jsonb_build_object('ok',true,'token',token,'expiresAt',exp);
end
$$;

-- Only the backend exchange can consume; no direct client access to account IDs.
create function public.moldatk_consume_device_activation(p_token text)
returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare candidate record;
begin
  if p_token is null or p_token !~ '^[a-f0-9]{64}$' then return null; end if;
  update moldatk_pilot_private.device_activation_codes c set consumed_at=clock_timestamp()
  where c.digest=sha256(convert_to(p_token,'UTF8'))
    and c.cancelled_at is null and c.consumed_at is null and c.expires_at>clock_timestamp()
    and exists (
      select 1 from public.profiles p join public.generators g on g.id=p.generator_id
      where p.id=c.account_id and p.is_active and g.status='active' and
        (p.role='generator_admin' or (p.role='employee' and exists (
          select 1 from public.generator_collectors cc where cc.id=p.id and cc.generator_id=p.generator_id and cc.is_active)))
    )
  returning c.id,c.account_id into candidate;
  if not found then return null; end if;
  return jsonb_build_object('activationId',candidate.id,'userId',candidate.account_id);
end
$$;

-- Bind only an existing GoTrue session belonging to the consumed code's account.
create function public.moldatk_bind_device_session(p_activation uuid,p_session uuid,p_user uuid)
returns boolean language plpgsql volatile security definer set search_path='' as $$
begin
  insert into moldatk_pilot_private.device_sessions(activation_id,session_id,account_id)
  select c.id,s.id,c.account_id
  from moldatk_pilot_private.device_activation_codes c
  join auth.sessions s on s.id=p_session and s.user_id=c.account_id
  join public.profiles p on p.id=c.account_id and p.is_active
  where c.id=p_activation and c.account_id=p_user and c.cancelled_at is null
    and c.consumed_at>clock_timestamp()-interval '90 seconds'
    and s.created_at>=c.consumed_at
  on conflict do nothing;
  return found;
end
$$;

revoke all on function public.moldatk_issue_device_activation(uuid) from public, anon, authenticated, service_role;
grant execute on function public.moldatk_issue_device_activation(uuid) to authenticated;
revoke all on function public.moldatk_consume_device_activation(text) from public, anon, authenticated, service_role;
revoke all on function public.moldatk_bind_device_session(uuid,uuid,uuid) from public, anon, authenticated, service_role;
grant execute on function public.moldatk_consume_device_activation(text),
  public.moldatk_bind_device_session(uuid,uuid,uuid) to service_role;
notify pgrst,'reload schema';
commit;
