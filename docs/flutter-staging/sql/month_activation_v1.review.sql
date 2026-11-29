-- Disposable database only. Never execute this candidate on hosted production.
begin;
create table moldatk_private.flutter_month_activation_requests(
 generator_id uuid not null references public.generators(id) on delete cascade,
 actor_id uuid not null, request_id uuid not null, epoch bigint not null,
 fingerprint text not null, receipt jsonb not null,
 primary key(generator_id,request_id)
);
alter table moldatk_private.flutter_month_activation_requests enable row level security;
revoke all on moldatk_private.flutter_month_activation_requests from public,anon,authenticated,service_role;

create function moldatk_private.flutter_activate_month_v1(p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor uuid:=auth.uid(); gid uuid; actor_name text; e bigint; a jsonb;
 rid uuid; digest text; previous moldatk_private.flutter_month_activation_requests%rowtype;
 observed jsonb; request_preview jsonb; active public.generator_monthly_tariffs%rowtype;
 target text; target_date date; day_now date; month_label text; tiers jsonb;
 t jsonb; proposed jsonb; sub public.generator_subscribers%rowtype;
 rate bigint; fee bigint; gross bigint; discount_value bigint; charge bigint;
 total_charge bigint:=0; total_debt bigint:=0; total_discount bigint:=0; n integer:=0;
 is_free boolean; discount numeric; billed numeric; status_value text; invoice_tier text;
 stamp timestamptz; receipt jsonb;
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
 or not (p_command ?& array['requestId','previewCommand','expectedPreview'])
 or exists(select 1 from jsonb_object_keys(p_command) k(key) where key not in ('requestId','previewCommand','expectedPreview'))
 or coalesce(p_command->>'requestId','') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or jsonb_typeof(p_command->'previewCommand') is distinct from 'object'
 or jsonb_typeof(p_command->'expectedPreview') is distinct from 'object'
 then raise exception 'invalid_activation_command'; end if;
 rid:=(p_command->>'requestId')::uuid;
 digest:=encode(sha256(convert_to(p_command::text,'UTF8')),'hex');
 select * into previous from moldatk_private.flutter_month_activation_requests where generator_id=gid and request_id=rid;
 if found then
  if previous.actor_id<>actor or previous.epoch<>e or previous.fingerprint<>digest then
   raise exception 'month_activation_request_conflict'; end if;
  return previous.receipt||jsonb_build_object('replayed',true);
 end if;
 -- Fixture-only conservative table locks protect the batch from concurrent
 -- writers that do not honor the tenant lock. Hosted deployment needs review.
 lock table public.generator_monthly_tariffs,public.generator_subscribers,
 public.generator_invoices,public.generator_monthly_accounts in share row exclusive mode;
 request_preview:=p_command->'previewCommand';
 observed:=moldatk_private.flutter_preview_month_v1(request_preview,e);
 if observed is distinct from p_command->'expectedPreview' then raise exception 'month_preview_changed'; end if;
 if (observed->>'zeroCharge')::integer>0 then raise exception 'zero_charge_requires_review'; end if;
 target:=observed->>'targetMonth';
 target_date:=(target||'-01')::date;
 day_now:=(clock_timestamp() at time zone 'Asia/Baghdad')::date;
 if target_date>day_now then raise exception 'future_month_not_started'; end if;
 select * into strict active from public.generator_monthly_tariffs where generator_id=gid and is_current_active;
 select jsonb_agg(x.value||(request_preview->'prices'->(x.value->>'id')) order by x.ordinality)
 into tiers from jsonb_array_elements(active.tiers) with ordinality x(value,ordinality);
 month_label:=extract(month from target_date)::integer::text||'-'||extract(year from target_date)::integer::text;
 stamp:=clock_timestamp();
 update public.generator_monthly_tariffs set is_current_active=false,updated_at=stamp where generator_id=gid and is_current_active;
 insert into public.generator_monthly_tariffs(generator_id,id,month,year,month_name_ar,tiers,is_current_active,created_at,updated_at)
 values(gid,target,extract(month from target_date)::int,extract(year from target_date)::int,month_label,tiers,true,stamp,stamp);
 for sub in select * from public.generator_subscribers where generator_id=gid order by id for update loop
  n:=n+1;
  is_free:=sub.tier='free' or coalesce(sub.is_exempted,false);
  invoice_tier:=case when is_free then 'free' else sub.tier end;
  if is_free then
   rate:=0; fee:=0; gross:=0; discount_value:=0; charge:=0; discount:=0; billed:=0; status_value:='free';
  else
   select value into strict t from jsonb_array_elements(tiers) where value->>'type'=sub.tier;
   rate:=(t->>'pricePerAmpere')::bigint; fee:=(t->>'fixedFee')::bigint;
   discount:=sub.ampere_discount; billed:=sub.amperes-discount;
   gross:=sub.amperes::bigint*rate+fee; discount_value:=(discount*rate)::bigint;
   charge:=gross-discount_value; status_value:='unpaid';
  end if;
  insert into public.generator_invoices(generator_id,id,subscriber_id,month_id,month_name_ar,issue_date,amperes,tier,
   price_per_ampere,fixed_fee,total_amount,paid_amount,remaining_amount,status,original_amperes,discounted_amperes,
   billed_amperes,gross_amount_before_discount,discount_amount,updated_at)
  values(gid,'inv-'||target||'-'||sub.id,sub.id,target,month_label,day_now,sub.amperes,invoice_tier,
   rate,fee,charge,0,charge,status_value,sub.amperes,discount,billed,gross,discount_value,stamp);
  insert into public.generator_monthly_accounts(generator_id,id,subscriber_id,month_id,month,year,month_name_ar,tariff_id,
   subscriber_name,subscriber_code,phone,line_id,line_name,amperes,tier,price_per_ampere,fixed_fee,month_charge,
   carried_debt,paid_amount,remaining_amount,status,is_exempted,created_at,updated_at)
  values(gid,'account-'||target||'-'||sub.id,sub.id,target,extract(month from target_date)::int,extract(year from target_date)::int,
   month_label,target,sub.full_name,sub.code,sub.phone,sub.line_id,sub.line_name,sub.amperes,invoice_tier,rate,fee,
   charge,sub.amount_due,0,sub.amount_due+charge,status_value,is_free,stamp,stamp);
  update public.generator_subscribers set amount_due=sub.amount_due+charge,amount_paid=0,
   payment_status=status_value,updated_at=stamp where generator_id=gid and id=sub.id;
  total_charge:=total_charge+charge; total_debt:=total_debt+sub.amount_due; total_discount:=total_discount+discount_value;
 end loop;
 if n<>(observed->>'subscribers')::integer or total_charge<>(observed->>'newCharges')::bigint
 or total_debt<>(observed->>'carriedDebt')::bigint or total_discount<>(observed->>'discounts')::bigint
 then raise exception 'activation_totals_mismatch'; end if;
 insert into public.generator_audit_logs(id,generator_id,category,title,details,entity_id,entity_name,actor_name)
 values('flutter-month-'||rid::text,gid,'update','اعتماد تسعيرة شهرية','إصدار الفواتير دون قبض نقدي',target,month_label,actor_name);
 receipt:=jsonb_build_object('ok',true,'generatorId',gid,'requestId',rid,'epoch',e,
 'targetMonth',target,'invoicesCreated',n,'newCharges',total_charge,'discounts',total_discount,'carriedDebt',total_debt,
 'expectedOutstanding',total_debt+total_charge,'activatedAt',stamp,'replayed',false);
 insert into moldatk_private.flutter_month_activation_requests values(gid,actor,rid,e,digest,receipt);
 return receipt;
end;
$$;
revoke all on function moldatk_private.flutter_activate_month_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
