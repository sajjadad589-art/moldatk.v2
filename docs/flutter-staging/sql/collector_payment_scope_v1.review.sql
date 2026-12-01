-- PRIVATE REVIEW ONLY. No deployment or public grant.
-- Guard for a future collector payment transaction, not a payment endpoint.
-- Locks are held until the surrounding transaction ends.
begin;
create function moldatk_private.flutter_assert_collector_payment_scope_v1(
  p_subscriber_id text, p_expected_epoch bigint
) returns uuid language plpgsql security definer set search_path='' as $$
declare
  actor uuid:=auth.uid();
  gid uuid;
  roster jsonb;
  access_state jsonb;
  epoch_now bigint;
  target_line text;
  legacy_line text;
  assigned_ids jsonb;
begin
  if actor is null or p_subscriber_id is null or trim(p_subscriber_id)=''
    or p_expected_epoch is null or p_expected_epoch<0 then
    raise exception 'collector_scope_denied' using errcode='42501';
  end if;
  select p.generator_id into gid from public.profiles p
    where p.id=actor and p.is_active and p.role='employee' for share;
  if gid is null then raise exception 'collector_scope_denied' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(gid::text,89144));
  select coalesce((select epoch from public.generator_sync_state where generator_id=gid),0)
    into epoch_now;
  if epoch_now is distinct from p_expected_epoch or
    (coalesce(nullif(current_setting('request.headers',true),''),'{}')::jsonb
      ->>'x-moldatk-sync-epoch') is distinct from epoch_now::text then
    raise exception 'MOLDATK_STALE_SYNC_EPOCH';
  end if;
  access_state:=public.get_my_subscription_access_state();
  if access_state->'ok' is distinct from 'true'::jsonb
    or access_state->'accessActive' is distinct from 'true'::jsonb
    or access_state#>>'{generator,id}' is distinct from gid::text then
    raise exception 'collector_scope_denied' using errcode='42501';
  end if;
  select to_jsonb(c) into roster from public.generator_collectors c
    where c.id=actor and c.generator_id=gid and c.is_active for share;
  if roster is null or roster#>'{permissions,canCollectPayments}' is distinct from 'true'::jsonb
    or jsonb_typeof(roster->'assigned_all_lines') is distinct from 'boolean'
    or jsonb_typeof(roster->'assigned_line_ids') is distinct from 'array' then
    raise exception 'collector_scope_denied' using errcode='42501';
  end if;
  assigned_ids:=roster->'assigned_line_ids';
  if exists(select 1 from jsonb_array_elements(assigned_ids) as e(value)
    where jsonb_typeof(e.value)<>'string' or trim(e.value#>>'{}')=''
      or trim(e.value#>>'{}')<>e.value#>>'{}') then
    raise exception 'collector_scope_denied' using errcode='42501';
  end if;
  legacy_line:=nullif(roster->>'assigned_line_id','');
  if legacy_line is not null and (trim(legacy_line)='' or trim(legacy_line)<>legacy_line
    or (jsonb_array_length(assigned_ids)>0 and not assigned_ids ? legacy_line)) then
    raise exception 'collector_scope_denied' using errcode='42501';
  end if;
  select s.line_id into target_line from public.generator_subscribers s
    where s.generator_id=gid and s.id=p_subscriber_id for update;
  if not found then raise exception 'collector_scope_denied' using errcode='42501'; end if;
  if roster->'assigned_all_lines' is distinct from 'true'::jsonb and
    (target_line is null or not (assigned_ids ? target_line or
      coalesce(target_line=legacy_line,false))) then
    raise exception 'collector_scope_denied' using errcode='42501';
  end if;
  return gid;
end;
$$;
revoke all on function moldatk_private.flutter_assert_collector_payment_scope_v1(text,bigint)
  from public,anon,authenticated,service_role;
commit;
