-- Disposable fixture only. Bootstrap pricing for a truly empty generator.
begin;
create table moldatk_private.flutter_initial_tariff_requests(
 generator_id uuid not null references public.generators(id) on delete cascade,
 actor_id uuid not null, request_id uuid not null, epoch bigint not null,
 fingerprint text not null, receipt jsonb not null,
 primary key(generator_id,request_id)
);
alter table moldatk_private.flutter_initial_tariff_requests enable row level security;
revoke all on moldatk_private.flutter_initial_tariff_requests from public,anon,authenticated,service_role;

create function moldatk_private.flutter_initial_tariff_v1(p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor uuid:=auth.uid(); gid uuid; actor_name text; e bigint; a jsonb;
 rid uuid; digest text; previous moldatk_private.flutter_initial_tariff_requests%rowtype;
 target text; today date; month_label text; prices jsonb; tiers jsonb; result jsonb; stamp timestamptz;
 kind text; price jsonb;
begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
 if actor is null then raise exception 'not_authorized' using errcode='42501'; end if;
 select p.generator_id,p.full_name into strict gid,actor_name from public.profiles p
 where p.id=actor and p.is_active and p.role='generator_admin' for share;
 if gid is null or public.is_generator_admin_for(gid) is distinct from true then
  raise exception 'not_authorized' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(gid::text,89144));
 select coalesce((select epoch from public.generator_sync_state where generator_id=gid),0) into e;
 if p_expected_epoch is distinct from e or
 (coalesce(nullif(current_setting('request.headers',true),''),'{}')::jsonb->>'x-moldatk-sync-epoch') is distinct from e::text
 then raise exception 'MOLDATK_STALE_SYNC_EPOCH'; end if;
 a:=public.get_my_subscription_access_state();
 if a->>'ok' is distinct from 'true' or a->>'accessActive' is distinct from 'true'
 or a#>>'{generator,id}' is distinct from gid::text then
  raise exception 'subscription_unavailable' using errcode='42501'; end if;
 if jsonb_typeof(p_command) is distinct from 'object'
 or not (p_command ?& array['requestId','month','prices'])
 or exists(select 1 from jsonb_object_keys(p_command) k(key) where key not in ('requestId','month','prices'))
 or coalesce(p_command->>'requestId','') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or jsonb_typeof(p_command->'prices') is distinct from 'object'
 or coalesce(p_command->>'month','') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
 then raise exception 'invalid_initial_tariff_command'; end if;
 rid:=(p_command->>'requestId')::uuid; prices:=p_command->'prices';
 digest:=encode(sha256(convert_to(p_command::text,'UTF8')),'hex');
 select * into previous from moldatk_private.flutter_initial_tariff_requests where generator_id=gid and request_id=rid;
 if found then
  if previous.actor_id<>actor or previous.epoch<>e or previous.fingerprint<>digest then
   raise exception 'initial_tariff_request_conflict'; end if;
  return previous.receipt||jsonb_build_object('replayed',true);
 end if;
 if not (prices ?& array['normal','commercial','golden'])
 or exists(select 1 from jsonb_object_keys(prices) k(key) where key not in ('normal','commercial','golden'))
 then raise exception 'invalid_initial_prices'; end if;
 foreach kind in array array['normal','commercial','golden'] loop
  price:=prices->kind;
  if jsonb_typeof(price) is distinct from 'number' or price::text !~ '^[0-9]{1,9}$'
  or (price::text)::bigint<=0 then raise exception 'invalid_initial_prices'; end if;
 end loop;
 today:=(clock_timestamp() at time zone 'Asia/Baghdad')::date;
 target:=p_command->>'month';
 if target<>to_char(today,'YYYY-MM') then raise exception 'initial_month_changed'; end if;
 -- Global table locks deliberately restricted to the disposable fixture.
 lock table public.generator_monthly_tariffs,public.generator_subscribers,
 public.generator_invoices,public.generator_monthly_accounts,
 public.generator_payments,public.generator_payment_allocations,
 public.generator_cashbox_entries,public.generator_cashbox_resets in share row exclusive mode;
 if exists(select 1 from public.generator_monthly_tariffs where generator_id=gid)
 or exists(select 1 from public.generator_subscribers where generator_id=gid)
 or exists(select 1 from public.generator_invoices where generator_id=gid)
 or exists(select 1 from public.generator_monthly_accounts where generator_id=gid)
 or exists(select 1 from public.generator_payments where generator_id=gid)
 or exists(select 1 from public.generator_payment_allocations where generator_id=gid)
 or exists(select 1 from public.generator_cashbox_entries where generator_id=gid)
 or exists(select 1 from public.generator_cashbox_resets where generator_id=gid)
 then raise exception 'initial_tariff_requires_empty_generator'; end if;
 -- Same four canonical types and Arabic labels as the legacy template.
 select jsonb_agg(jsonb_build_object('id','tier-'||v.kind,'type',v.kind,'nameAr',v.ar,
 'nameEn',v.en,'pricePerAmpere',case when v.kind='free' then 0 else (prices->>v.kind)::bigint end,
 'fixedFee',0,'description','','badgeColor',v.color,'is24Hours',v.kind='golden',
 'priorityLevel',v.priority) order by v.ord) into tiers
 from (values ('normal','نهاري','Normal (Residential)','blue',1,1),
 ('commercial','محلات','Commercial','amber',2,2),
 ('golden','ذهبي','Golden (VIP 24h)','emerald',3,3),
 ('free','مجاني','Free Exemptions','purple',0,4)) v(kind,ar,en,color,priority,ord);
 stamp:=clock_timestamp();
 month_label:=extract(month from today)::int::text||'-'||extract(year from today)::int::text;
 insert into public.generator_monthly_tariffs(generator_id,id,month,year,month_name_ar,tiers,is_current_active,created_at,updated_at)
 values(gid,target,extract(month from today)::int,extract(year from today)::int,month_label,tiers,true,stamp,stamp);
 insert into public.generator_audit_logs(id,generator_id,category,title,details,entity_id,entity_name,actor_name)
 values('flutter-first-tariff-'||rid::text,gid,'update','التسعيرة الأولى','إنشاء تسعيرة بدون فواتير',target,month_label,actor_name);
 result:=jsonb_build_object('ok',true,'generatorId',gid,'epoch',e,'requestId',rid,'month',target,
 'prices',prices,'tiers',tiers,'invoicesCreated',0,'createdAt',stamp,'replayed',false);
 insert into moldatk_private.flutter_initial_tariff_requests values(gid,actor,rid,e,digest,result);
 return result;
end;
$$;
revoke all on function moldatk_private.flutter_initial_tariff_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
