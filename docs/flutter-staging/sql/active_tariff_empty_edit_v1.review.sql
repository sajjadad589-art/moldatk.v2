-- Fixture-only conservative write. Accounts with financial history remain blocked.
begin;
create table moldatk_private.flutter_active_tariff_edit_requests(
 generator_id uuid not null references public.generators(id),
 request_id uuid not null, actor_id uuid not null, epoch bigint not null,
 fingerprint text not null, receipt jsonb not null,
 primary key(generator_id,request_id)
);
alter table moldatk_private.flutter_active_tariff_edit_requests enable row level security;
revoke all on moldatk_private.flutter_active_tariff_edit_requests from public,anon,authenticated,service_role;
create function moldatk_private.flutter_edit_empty_active_tariff_v1(
 p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor uuid:=auth.uid(); gid uuid; actor_name text; e bigint; a jsonb;
 rid uuid; digest text; previous moldatk_private.flutter_active_tariff_edit_requests%rowtype;
 preview jsonb; result jsonb; new_tiers jsonb; stamp timestamptz; target text;
begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
 if actor is null then raise exception 'not_authorized' using errcode='42501'; end if;
 select p.generator_id,p.full_name into strict gid,actor_name from public.profiles p
 where p.id=actor and p.is_active and p.role='generator_admin' for share;
 if gid is null or public.is_generator_admin_for(gid) is distinct from true
 then raise exception 'not_authorized' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(gid::text,89144));
 select coalesce((select epoch from public.generator_sync_state where generator_id=gid),0) into e;
 if p_expected_epoch is distinct from e or
 (coalesce(nullif(current_setting('request.headers',true),''),'{}')::jsonb->>'x-moldatk-sync-epoch') is distinct from e::text
 then raise exception 'MOLDATK_STALE_SYNC_EPOCH'; end if;
 a:=public.get_my_subscription_access_state();
 if a->>'ok' is distinct from 'true' or a->>'accessActive' is distinct from 'true'
 or a#>>'{generator,id}' is distinct from gid::text
 then raise exception 'subscription_unavailable' using errcode='42501'; end if;
 if jsonb_typeof(p_command) is distinct from 'object'
 or not (p_command ?& array['requestId','previewCommand','tariffFingerprint'])
 or exists(select 1 from jsonb_object_keys(p_command) k(key)
 where key not in ('requestId','previewCommand','tariffFingerprint'))
 or coalesce(p_command->>'requestId','') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or coalesce(p_command->>'tariffFingerprint','') !~ '^[0-9a-f]{64}$'
 then raise exception 'invalid_active_tariff_edit'; end if;
 rid:=(p_command->>'requestId')::uuid;
 digest:=encode(sha256(convert_to(p_command::text,'UTF8')),'hex');
 select * into previous from moldatk_private.flutter_active_tariff_edit_requests
 where generator_id=gid and request_id=rid;
 if found then
  if previous.actor_id<>actor or previous.epoch<>e or previous.fingerprint<>digest
  then raise exception 'active_tariff_edit_conflict'; end if;
  return previous.receipt||jsonb_build_object('replayed',true);
 end if;
 -- Global locks are deliberately limited to disposable fixture testing.
 lock table public.generator_monthly_tariffs,public.generator_subscribers,
 public.generator_invoices,public.generator_monthly_accounts,public.generator_payments,
 public.generator_payment_allocations,public.generator_cashbox_entries,
 public.generator_cashbox_resets in share row exclusive mode;
 preview:=moldatk_private.flutter_preview_active_tariff_v1(p_command->'previewCommand',e);
 if preview->>'tariffFingerprint' is distinct from p_command->>'tariffFingerprint'
 then raise exception 'stale_tariff_preview'; end if;
 if preview->>'financialReviewRequired' is distinct from 'false'
 or exists(select 1 from public.generator_invoices where generator_id=gid)
 or exists(select 1 from public.generator_monthly_accounts where generator_id=gid)
 or exists(select 1 from public.generator_payments where generator_id=gid)
 or exists(select 1 from public.generator_payment_allocations where generator_id=gid)
 or exists(select 1 from public.generator_cashbox_entries where generator_id=gid)
 or exists(select 1 from public.generator_cashbox_resets where generator_id=gid)
 then raise exception 'active_tariff_requires_financial_review'; end if;
 target:=preview->>'activeMonth';
 select jsonb_agg(t.value||(preview->'prices'->(t.value->>'id')) order by t.ord)
 into new_tiers from public.generator_monthly_tariffs m
 cross join lateral jsonb_array_elements(m.tiers) with ordinality t(value,ord)
 where m.generator_id=gid and m.id=target and m.is_current_active;
 stamp:=clock_timestamp();
 update public.generator_monthly_tariffs set tiers=new_tiers,updated_at=stamp
 where generator_id=gid and id=target and is_current_active;
 if not found then raise exception 'stale_tariff'; end if;
 insert into public.generator_audit_logs(generator_id,id,category,title,details,entity_id,actor_name)
 values(gid,'flutter-active-tariff-'||rid::text,'update','تعديل التسعيرة','تعديل حساب خال من السجل المالي',target,actor_name);
 result:=jsonb_build_object('ok',true,'generatorId',gid,'epoch',e,'requestId',rid,
 'activeMonth',target,'prices',preview->'prices','invoicesChanged',0,
 'updatedAt',stamp,'replayed',false);
 insert into moldatk_private.flutter_active_tariff_edit_requests
 values(gid,rid,actor,e,digest,result);
 return result;
end;
$$;
revoke all on function moldatk_private.flutter_edit_empty_active_tariff_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
