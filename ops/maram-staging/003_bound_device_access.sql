-- Maram staging only. Enforce bound GoTrue sessions before enabling QR exchange.
begin;
set local lock_timeout='5s';
set local statement_timeout='30s';
do $$
begin
  if to_regclass('moldatk_pilot_private.device_sessions') is null then
    raise exception 'Device activation foundation required';
  end if;
end
$$;

create function moldatk_pilot_private.device_session_active()
returns boolean language sql stable security definer set search_path='' as $$
 select exists (
   select 1 from moldatk_pilot_private.device_sessions d
   join auth.sessions s on s.id=d.session_id and s.user_id=d.account_id
   where d.account_id=auth.uid() and d.session_id::text=auth.jwt()->>'session_id'
     and d.revoked_at is null
 )
$$;
revoke all on function moldatk_pilot_private.device_session_active() from public,anon,authenticated,service_role;
grant execute on function moldatk_pilot_private.device_session_active() to authenticated;

create or replace function moldatk_pilot_private.owner_can_read(target_id uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select moldatk_pilot_private.device_session_active() and exists (
   select 1 from public.profiles p join public.generators g on g.id=p.generator_id
   join public.subscriptions s on s.generator_id=g.id
   where p.id=auth.uid() and p.is_active and p.role='generator_admin'
     and g.id=target_id and g.status='active'
     and s.status='active' and s.starts_at<=now() and s.ends_at>now()
 )
$$;

create policy pilot_bound_profile on public.profiles as restrictive for select to authenticated
 using ((select moldatk_pilot_private.device_session_active()));
create policy pilot_bound_generator on public.generators as restrictive for select to authenticated
 using ((select moldatk_pilot_private.device_session_active()));
create policy pilot_bound_collector on public.generator_collectors as restrictive for select to authenticated
 using ((select moldatk_pilot_private.device_session_active()));

alter function public.get_my_subscription_access_state() set schema moldatk_pilot_private;
revoke all on function moldatk_pilot_private.get_my_subscription_access_state() from public,anon,authenticated,service_role;
create function public.get_my_subscription_access_state()
returns jsonb language sql stable security definer set search_path='' as $$
 select case when moldatk_pilot_private.device_session_active()
   then moldatk_pilot_private.get_my_subscription_access_state()
   else jsonb_build_object('ok',false,'reason','device_not_activated','serverNow',now())
  end
$$;
revoke all on function public.get_my_subscription_access_state() from public,anon,authenticated,service_role;
grant execute on function public.get_my_subscription_access_state() to authenticated;

create function public.moldatk_revoke_device_session(p_session uuid)
returns boolean language plpgsql volatile security definer set search_path='' as $$
begin
  if not exists(select 1 from public.profiles where id=auth.uid() and role='super_admin' and is_active) then
    raise exception 'not_authorized' using errcode='42501';
  end if;
  update moldatk_pilot_private.device_sessions
   set revoked_at=clock_timestamp() where session_id=p_session and revoked_at is null;
  return found;
end
$$;
revoke all on function public.moldatk_revoke_device_session(uuid) from public,anon,authenticated,service_role;
grant execute on function public.moldatk_revoke_device_session(uuid) to authenticated;

-- Single shared budget for the synthetic staging endpoint, not a production rate policy.
create table moldatk_pilot_private.device_activation_budget (
  minute_bucket timestamptz primary key,
  used smallint not null check (used between 1 and 30)
);
alter table moldatk_pilot_private.device_activation_budget enable row level security;
revoke all on table moldatk_pilot_private.device_activation_budget from public,anon,authenticated,service_role;
create function public.moldatk_allow_device_activation_attempt()
returns boolean language plpgsql volatile security definer set search_path='' as $$
declare minute_now timestamptz := date_trunc('minute',clock_timestamp());
begin
  delete from moldatk_pilot_private.device_activation_budget where minute_bucket < minute_now-interval '5 minutes';
  insert into moldatk_pilot_private.device_activation_budget as b (minute_bucket,used)
    values(minute_now,1) on conflict(minute_bucket) do update
    set used=b.used+1 where b.used<30;
  return found;
end
$$;
revoke all on function public.moldatk_allow_device_activation_attempt() from public,anon,authenticated,service_role;
grant execute on function public.moldatk_allow_device_activation_attempt() to service_role;
notify pgrst,'reload schema';
commit;
