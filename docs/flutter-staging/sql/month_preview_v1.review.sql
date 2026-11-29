-- REVIEW ONLY. No tariff activation, invoice creation or financial writes.
begin;
create function moldatk_private.flutter_preview_month_v1(p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor uuid:=auth.uid(); gid uuid; e bigint; a jsonb;
 active public.generator_monthly_tariffs%rowtype; target text; prices jsonb;
 t jsonb; proposed jsonb; tier_id text; tier_type text; ids text[]:='{}'; types text[]:='{}';
 rates jsonb:='{}'; sub public.generator_subscribers%rowtype;
 n integer:=0; free_count integer:=0; zero_count integer:=0;
 rate bigint; fee bigint; charge bigint; discount_value bigint; debt bigint; current_count integer;
 charges bigint:=0; discounts bigint:=0; carried bigint:=0;
 fingerprint text; history_digest text; projection_digest text;
begin
 if actor is null then raise exception 'not_authorized' using errcode='42501'; end if;
 select generator_id into strict gid from public.profiles
 where id=actor and is_active and role='generator_admin' for share;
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
 or not (p_command ?& array['expectedActiveMonth','targetMonth','prices'])
 or exists(select 1 from jsonb_object_keys(p_command) k(key) where key not in ('expectedActiveMonth','targetMonth','prices'))
 or jsonb_typeof(p_command->'prices') is distinct from 'object'
 or coalesce(p_command->>'targetMonth','') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
 then raise exception 'invalid_month_preview'; end if;
 target:=p_command->>'targetMonth'; prices:=p_command->'prices';
 select * into strict active from public.generator_monthly_tariffs where generator_id=gid and is_current_active for share;
 if active.id is distinct from p_command->>'expectedActiveMonth'
 or active.id !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'stale_tariff'; end if;
 if target is distinct from to_char((active.id||'-01')::date+interval '1 month','YYYY-MM')
 then raise exception 'next_month_required'; end if;
 if exists(select 1 from public.generator_monthly_tariffs where generator_id=gid and id>=target)
 or exists(select 1 from public.generator_invoices where generator_id=gid and month_id>=target)
 or exists(select 1 from public.generator_monthly_accounts where generator_id=gid and month_id>=target)
 then raise exception 'target_month_already_exists'; end if;
 if jsonb_typeof(active.tiers) is distinct from 'array' or jsonb_array_length(active.tiers) not between 1 and 50
 then raise exception 'invalid_active_tiers'; end if;
 for t in select value from jsonb_array_elements(active.tiers) loop
  tier_id:=t->>'id'; tier_type:=t->>'type';
  if coalesce(tier_id,'')='' or length(tier_id)>200 or tier_id=any(ids)
  or coalesce(tier_type,'') not in ('normal','commercial','golden','free','custom') or tier_type=any(types)
  then raise exception 'ambiguous_active_tiers'; end if;
  ids:=array_append(ids,tier_id); types:=array_append(types,tier_type);
  proposed:=prices->tier_id;
  if jsonb_typeof(proposed) is distinct from 'object' then raise exception 'missing_tier_price'; end if;
  if not (proposed ?& array['pricePerAmpere','fixedFee'])
  or exists(select 1 from jsonb_object_keys(proposed) k(key) where key not in ('pricePerAmpere','fixedFee'))
  or jsonb_typeof(proposed->'pricePerAmpere') is distinct from 'number'
  or jsonb_typeof(proposed->'fixedFee') is distinct from 'number'
  or coalesce(proposed->>'pricePerAmpere','') !~ '^[0-9]{1,9}$'
  or coalesce(proposed->>'fixedFee','') !~ '^[0-9]{1,9}$'
  then raise exception 'invalid_tier_price'; end if;
  rate:=(proposed->>'pricePerAmpere')::bigint; fee:=(proposed->>'fixedFee')::bigint;
  if (tier_type='free' and (rate<>0 or fee<>0)) or (tier_type<>'free' and rate<=0)
  then raise exception 'invalid_tier_price'; end if;
  rates:=rates||jsonb_build_object(tier_type,proposed);
 end loop;
 if exists(select 1 from jsonb_object_keys(prices) k(key) where not (key=any(ids)))
 then raise exception 'unknown_tier_price'; end if;
 if exists(select 1 from public.generator_invoices where generator_id=gid and
 (month_id !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or status not in ('paid','partial','unpaid','free','cancelled')
 or total_amount<0 or paid_amount<0 or remaining_amount<0 or
 (status<>'cancelled' and (paid_amount+remaining_amount<>total_amount
 or (status in ('paid','free') and remaining_amount<>0) or (status='free' and total_amount<>0)
 or (status='unpaid' and paid_amount<>0) or (status='partial' and (paid_amount<=0 or remaining_amount<=0))))))
 or exists(select 1 from public.generator_invoices where generator_id=gid and status<>'cancelled'
 group by subscriber_id,month_id having count(*)>1) then raise exception 'ledger_reconciliation_required'; end if;
 fingerprint:=encode(sha256(convert_to(jsonb_build_array(to_jsonb(active),p_command,e)::text,'UTF8')),'hex');
 for sub in select * from public.generator_subscribers where generator_id=gid order by id for share loop
  n:=n+1; if n>10000 then raise exception 'preview_capacity_exceeded'; end if;
  select coalesce(sum(remaining_amount),0),count(*) filter(where month_id=active.id)
   into debt,current_count from public.generator_invoices
   where generator_id=gid and subscriber_id=sub.id and status<>'cancelled';
  if debt<>sub.amount_due or current_count<>1 then raise exception 'ledger_reconciliation_required'; end if;
  if sub.amperes<=0 or sub.amperes>999999 or sub.ampere_discount<0
  or sub.ampere_discount>sub.amperes or mod(sub.ampere_discount*2,1)<>0
  then raise exception 'invalid_subscriber_amperes'; end if;
  if sub.tier='free' or coalesce(sub.is_exempted,false) then
   if debt<>0 then raise exception 'exemption_debt_requires_review'; end if;
   free_count:=free_count+1;
  else
   proposed:=rates->sub.tier;
   if proposed is null or sub.payment_status='free' then raise exception 'subscriber_tier_requires_review'; end if;
   rate:=(proposed->>'pricePerAmpere')::bigint; fee:=(proposed->>'fixedFee')::bigint;
   if mod(sub.ampere_discount*rate,1)<>0 then raise exception 'fractional_iqd'; end if;
   discount_value:=(sub.ampere_discount*rate)::bigint;
   charge:=sub.amperes::bigint*rate+fee-discount_value;
   if charge=0 then zero_count:=zero_count+1; end if;
   charges:=charges+charge; discounts:=discounts+discount_value;
  end if;
  carried:=carried+debt;
  select encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(i) order by i.id),'[]'::jsonb)::text,'UTF8')),'hex') into history_digest
   from public.generator_invoices i where i.generator_id=gid and i.subscriber_id=sub.id;
  select encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(m) order by m.month_id),'[]'::jsonb)::text,'UTF8')),'hex') into projection_digest
   from public.generator_monthly_accounts m where m.generator_id=gid and m.subscriber_id=sub.id;
  fingerprint:=encode(sha256(convert_to(jsonb_build_array(fingerprint,to_jsonb(sub),history_digest,projection_digest)::text,'UTF8')),'hex');
 end loop;
 return jsonb_build_object('ok',true,'generatorId',gid,'epoch',e,'activeMonth',active.id,'targetMonth',target,
 'subscribers',n,'exempted',free_count,'zeroCharge',zero_count,'newCharges',charges,
 'discounts',discounts,'carriedDebt',carried,'expectedOutstanding',carried+charges,
 'prices',prices,'snapshotFingerprint',fingerprint,'previewOnly',true);
end;
$$;
revoke all on function moldatk_private.flutter_preview_month_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
