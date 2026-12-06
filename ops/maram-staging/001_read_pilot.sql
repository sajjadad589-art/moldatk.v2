-- 0.1.0 Maram staging only: empty-database bootstrap for the existing owner read pilot.
-- Not a restore, not an existing migration chain, and not a release schema.
-- Auth users, signup/QR, write RPCs, payments and collector ledger access are not provisioned here.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '30s';
select pg_advisory_xact_lock(hashtextextended('moldatk-010-read-bootstrap',0));
do $$
begin
  if to_regclass('auth.users') is null or to_regprocedure('auth.uid()') is null or
     to_regrole('authenticated') is null or to_regrole('anon') is null then
    raise exception 'Supabase-compatible authentication foundation required';
  end if;
  if exists (select 1 from information_schema.tables where table_schema='public' and table_type='BASE TABLE') then
    raise exception 'Refusing an existing public schema';
  end if;
end
$$;
create schema moldatk_pilot_private;
revoke all on schema moldatk_pilot_private from public, anon;
grant usage on schema moldatk_pilot_private to authenticated;
create table public.generators (
  id uuid primary key default gen_random_uuid(), name text not null,
  owner_name text, phone text, area text, status text not null default 'inactive',
  suspension_reason text
);
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  generator_id uuid references public.generators(id),
  full_name text not null, role text not null check(role in ('generator_admin','employee','super_admin')),
  is_active boolean not null default false
);
create table public.subscriptions (
  id uuid primary key default gen_random_uuid(), generator_id uuid not null references public.generators(id),
  starts_at timestamptz not null, ends_at timestamptz not null,
  status text not null default 'inactive', created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);
create index moldatk_pilot_subscription_lookup on public.subscriptions(generator_id, ends_at desc, created_at desc);
create table public.generator_collectors (
  id uuid primary key references public.profiles(id) on delete cascade,
  generator_id uuid not null references public.generators(id), is_active boolean not null default false,
  permissions jsonb not null default '{}'::jsonb, assigned_line_id text,
  assigned_line_ids text[] not null default '{}', assigned_all_lines boolean not null default false
);
create table public.generator_sync_state (
  generator_id uuid primary key references public.generators(id), epoch bigint not null default 0 check(epoch>=0)
);
create table public.generator_lines (
  generator_id uuid not null references public.generators(id), id text not null, name text not null,
  zone text not null default '', technician_name text not null default '',
  max_capacity_amperes integer not null default 0, current_load_amperes integer not null default 0,
  subscribers_count integer not null default 0, updated_at timestamptz not null default now(),
  primary key(generator_id,id)
);
create table public.generator_subscribers (
  generator_id uuid not null references public.generators(id), id text not null, code text not null,
  full_name text not null, phone text not null default '', amperes integer not null check(amperes>=0),
  line_id text, line_name text, is_exempted boolean not null default false,
  tier text not null default 'normal', payment_status text not null default 'unpaid',
  amount_due bigint not null default 0 check(amount_due>=0),
  ampere_discount numeric not null default 0 check(ampere_discount>=0),
  updated_at timestamptz not null default now(),
  primary key(generator_id,id), unique(generator_id,code),
  foreign key(generator_id,line_id) references public.generator_lines(generator_id,id)
);
create table public.generator_monthly_tariffs (
  generator_id uuid not null references public.generators(id), id text not null,
  is_current_active boolean not null default false, tiers jsonb not null,
  month_name_ar text not null, created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(), primary key(generator_id,id)
);
create unique index moldatk_pilot_one_current_tariff on public.generator_monthly_tariffs(generator_id) where is_current_active;
create table public.generator_invoices (
  generator_id uuid not null, id text not null, subscriber_id text not null, month_id text not null,
  status text not null, total_amount bigint not null check(total_amount>=0),
  paid_amount bigint not null default 0 check(paid_amount>=0),
  remaining_amount bigint not null check(remaining_amount>=0), notes text,
  primary key(generator_id,id),
  foreign key(generator_id,subscriber_id) references public.generator_subscribers(generator_id,id)
);
create table public.generator_monthly_accounts (
  generator_id uuid not null, id text not null, subscriber_id text not null, month_id text not null,
  amperes integer not null check(amperes>=0), month_charge bigint not null default 0 check(month_charge>=0),
  carried_debt bigint not null default 0 check(carried_debt>=0),
  paid_amount bigint not null default 0 check(paid_amount>=0),
  remaining_amount bigint not null default 0 check(remaining_amount>=0),
  status text not null default 'unpaid', is_exempted boolean not null default false,
  primary key(generator_id,id), unique(generator_id,subscriber_id,month_id),
  foreign key(generator_id,subscriber_id) references public.generator_subscribers(generator_id,id)
);

create function moldatk_pilot_private.owner_can_read(target_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.profiles p join public.generators g on g.id=p.generator_id
    join public.subscriptions s on s.generator_id=g.id
    where p.id=auth.uid() and p.is_active and p.role='generator_admin'
      and g.id=target_id and g.status='active'
      and s.status='active' and s.starts_at<=now() and s.ends_at>now()
  )
$$;
revoke all on function moldatk_pilot_private.owner_can_read(uuid) from public, anon, authenticated;
grant execute on function moldatk_pilot_private.owner_can_read(uuid) to authenticated;

do $$
declare t text;
begin
  foreach t in array array['generators','profiles','subscriptions','generator_collectors','generator_sync_state',
    'generator_lines','generator_subscribers','generator_monthly_tariffs','generator_invoices','generator_monthly_accounts'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
  end loop;
  foreach t in array array['generator_lines','generator_subscribers','generator_monthly_tariffs',
    'generator_invoices','generator_monthly_accounts'] loop
    execute format('grant select on table public.%I to authenticated',t);
    execute format('create policy pilot_owner_read on public.%I for select to authenticated using (moldatk_pilot_private.owner_can_read(generator_id))',t);
  end loop;
end
$$;
grant select (id,role,generator_id,is_active) on public.profiles to authenticated;
create policy pilot_self_profile on public.profiles for select to authenticated
  using (id=(select auth.uid()) and is_active);
grant select (id,name,status) on public.generators to authenticated;
create policy pilot_linked_generator on public.generators for select to authenticated using (
  exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.generator_id=generators.id
    and p.is_active and p.role in ('generator_admin','employee'))
);
grant select (id,generator_id,is_active,permissions,assigned_line_id,assigned_line_ids,assigned_all_lines)
  on public.generator_collectors to authenticated;
create policy pilot_self_collector on public.generator_collectors for select to authenticated using (
  id=(select auth.uid()) and is_active and exists(select 1 from public.profiles p where p.id=(select auth.uid())
    and p.role='employee' and p.is_active and p.generator_id=generator_collectors.generator_id)
);

create function public.get_generator_sync_state(p_generator_id uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when moldatk_pilot_private.owner_can_read(p_generator_id)
    then jsonb_build_object('authorized',true,'epoch',coalesce(
      (select epoch from public.generator_sync_state where generator_id=p_generator_id),0))
    else jsonb_build_object('authorized',false) end
$$;
revoke all on function public.get_generator_sync_state(uuid) from public, anon, authenticated;
grant execute on function public.get_generator_sync_state(uuid) to authenticated;

-- Included verbatim from the repository migration 20260919165000.

-- Authoritative owner/collector subscription access using the server clock.
-- This prevents collector devices from being falsely locked when the generator subscription is active.

create or replace function public.get_my_subscription_access_state()
returns jsonb
language plpgsql
security definer
stable
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_generator_id uuid;
  v_generator public.generators%rowtype;
  v_current public.subscriptions%rowtype;
  v_latest public.subscriptions%rowtype;
  v_now timestamptz := now();
  v_has_current boolean := false;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select p.generator_id
    into v_generator_id
  from public.profiles p
  where p.id = v_uid
    and p.is_active = true
  limit 1;

  if v_generator_id is null then
    return jsonb_build_object('ok', false, 'reason', 'generator_not_linked', 'serverNow', v_now);
  end if;

  select g.*
    into v_generator
  from public.generators g
  where g.id = v_generator_id
  limit 1;

  if not found then
    return jsonb_build_object('ok', false, 'reason', 'generator_not_found', 'serverNow', v_now);
  end if;

  select s.*
    into v_current
  from public.subscriptions s
  where s.generator_id = v_generator_id
    and s.status = 'active'
    and s.starts_at <= v_now
    and s.ends_at > v_now
  order by s.ends_at desc, s.created_at desc
  limit 1;

  v_has_current := found;

  if not v_has_current then
    select s.*
      into v_latest
    from public.subscriptions s
    where s.generator_id = v_generator_id
    order by s.ends_at desc, s.created_at desc
    limit 1;
  else
    v_latest := v_current;
  end if;

  return jsonb_build_object(
    'ok', true,
    'serverNow', v_now,
    'accessActive', (v_generator.status = 'active' and v_has_current),
    'generator', jsonb_build_object(
      'id', v_generator.id,
      'name', coalesce(v_generator.name, 'مولدتك'),
      'ownerName', coalesce(v_generator.owner_name, 'صاحب المولدة'),
      'phone', v_generator.phone,
      'area', v_generator.area,
      'status', v_generator.status,
      'suspensionReason', v_generator.suspension_reason
    ),
    'subscription',
      case when v_latest.id is null then null
      else jsonb_build_object(
        'startsAt', v_latest.starts_at,
        'endsAt', v_latest.ends_at,
        'status', v_latest.status
      )
      end
  );
end;
$$;

revoke all on function public.get_my_subscription_access_state() from public, anon;
grant execute on function public.get_my_subscription_access_state() to authenticated, service_role;

comment on function public.get_my_subscription_access_state() is
  'Returns authoritative subscription access for the authenticated profile generator. Uses server time and works identically for owner and collector accounts.';

notify pgrst, 'reload schema';
commit;
