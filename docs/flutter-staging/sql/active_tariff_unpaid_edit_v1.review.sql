-- Private fixture-only projection. No public endpoint or financial writes.
begin;
create function moldatk_private.flutter_preview_unpaid_active_tariff_v1(
 p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare p jsonb; gid uuid; target text; sub public.generator_subscribers%rowtype;
 inv public.generator_invoices%rowtype; active public.generator_monthly_tariffs%rowtype;
 t jsonb; rate bigint; fee bigint; old_rate bigint; old_fee bigint; gross bigint;
 discount_value bigint; charge bigint; carried bigint; due bigint; old_total bigint;
 is_free boolean; status_value text; n bigint:=0; total bigint:=0; old_due bigint:=0;
 plan jsonb:='[]'; fingerprint text; history jsonb; accounts jsonb;
begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
 p:=moldatk_private.flutter_preview_active_tariff_v1(p_command,p_expected_epoch);
 gid:=(p->>'generatorId')::uuid; target:=p->>'activeMonth';
 -- These records require separate allocation/reversal policy; never truncate a payment.
 if exists(select 1 from public.generator_payments where generator_id=gid)
 or exists(select 1 from public.generator_payment_allocations where generator_id=gid)
 or exists(select 1 from public.generator_cashbox_entries where generator_id=gid)
 or exists(select 1 from public.generator_cashbox_resets where generator_id=gid)
 or exists(select 1 from public.generator_invoices where generator_id=gid and paid_amount<>0)
 or exists(select 1 from public.generator_subscribers where generator_id=gid and amount_paid<>0)
 then raise exception 'paid_history_requires_review'; end if;
 if (select count(*) from public.generator_subscribers where generator_id=gid)>10000
 or (select count(*) from public.generator_invoices where generator_id=gid)>50000
 then raise exception 'repricing_capacity_exceeded'; end if;
 if exists(select 1 from public.generator_invoices where generator_id=gid and
 (month_id>target or month_id !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
 or status not in ('paid','unpaid','free','cancelled') or total_amount<0 or remaining_amount<0
 or (status<>'cancelled' and (remaining_amount<>total_amount
 or (status in ('paid','free') and total_amount<>0)))
 or (status<>'cancelled' and not exists(select 1 from public.generator_monthly_tariffs m
 where m.generator_id=gid and m.id=month_id))))
 or exists(select 1 from public.generator_invoices where generator_id=gid and status<>'cancelled'
 group by subscriber_id,month_id having count(*)>1)
 or exists(select 1 from public.generator_monthly_accounts a where a.generator_id=gid and
 (a.month_id>target or not exists(select 1 from public.generator_subscribers s
 where s.generator_id=gid and s.id=a.subscriber_id)))
 then raise exception 'ledger_reconciliation_required'; end if;
 select * into strict active from public.generator_monthly_tariffs where generator_id=gid and id=target and is_current_active;
 fingerprint:=p->>'tariffFingerprint';
 for sub in select * from public.generator_subscribers where generator_id=gid order by id loop
  select * into strict inv from public.generator_invoices where generator_id=gid
  and subscriber_id=sub.id and month_id=target and status<>'cancelled';
  select coalesce(sum(remaining_amount),0) into due from public.generator_invoices
  where generator_id=gid and subscriber_id=sub.id and status<>'cancelled';
  if due<>sub.amount_due or sub.amperes<=0 or sub.amperes>999999
  or sub.ampere_discount<0 or sub.ampere_discount>sub.amperes
  or mod(sub.ampere_discount*2,1)<>0 or inv.payment_date is not null
  or inv.amperes<>sub.amperes or coalesce(inv.notes,'') like '%MOLDATK_%'
  then raise exception 'protected_or_inconsistent_invoice'; end if;
  carried:=due-inv.remaining_amount;
  is_free:=sub.tier='free' or sub.is_exempted;
  if is_free then
   if due<>0 or inv.status<>'free' or inv.tier<>'free' or inv.price_per_ampere<>0
   or inv.fixed_fee<>0 or sub.payment_status<>'free' then raise exception 'exemption_requires_review'; end if;
   rate:=0; fee:=0; gross:=0; discount_value:=0; charge:=0; status_value:='free';
  else
   if sub.payment_status<>'unpaid' or inv.status<>'unpaid' or inv.tier<>sub.tier
   then raise exception 'protected_or_inconsistent_invoice'; end if;
   select value into strict t from jsonb_array_elements(active.tiers) where value->>'type'=sub.tier;
   old_rate:=(t->>'pricePerAmpere')::bigint; old_fee:=(t->>'fixedFee')::bigint;
   if old_rate<=0 or old_fee<0 or mod(sub.ampere_discount*old_rate,1)<>0
   or inv.price_per_ampere<>old_rate or inv.fixed_fee<>old_fee
   then raise exception 'current_tariff_mismatch'; end if;
   old_total:=sub.amperes::bigint*old_rate+old_fee-(sub.ampere_discount*old_rate)::bigint;
   if old_total<=0 or inv.total_amount<>old_total then raise exception 'current_tariff_mismatch'; end if;
   rate:=(p->'prices'->(t->>'id')->>'pricePerAmpere')::bigint;
   fee:=(p->'prices'->(t->>'id')->>'fixedFee')::bigint;
   if mod(sub.ampere_discount*rate,1)<>0 then raise exception 'fractional_iqd'; end if;
   gross:=sub.amperes::bigint*rate+fee; discount_value:=(sub.ampere_discount*rate)::bigint;
   charge:=gross-discount_value;
   if charge<=0 then raise exception 'zero_charge_requires_review'; end if;
   status_value:='unpaid';
  end if;
  if exists(select 1 from public.generator_monthly_accounts a where a.generator_id=gid and a.subscriber_id=sub.id
  and a.month_id=target and (a.month_charge<>inv.total_amount or a.carried_debt<>carried
  or a.paid_amount<>0 or a.remaining_amount<>due or a.is_exempted<>is_free or a.status<>status_value))
  then raise exception 'monthly_account_reconciliation_required'; end if;
  select coalesce(jsonb_agg(to_jsonb(i) order by i.id),'[]'::jsonb) into history
  from public.generator_invoices i where i.generator_id=gid and i.subscriber_id=sub.id;
  select coalesce(jsonb_agg(to_jsonb(a) order by a.month_id),'[]'::jsonb) into accounts
  from public.generator_monthly_accounts a where a.generator_id=gid and a.subscriber_id=sub.id;
  fingerprint:=encode(sha256(convert_to(jsonb_build_array(fingerprint,to_jsonb(sub),history,accounts)::text,'UTF8')),'hex');
  plan:=plan||jsonb_build_array(jsonb_build_object('subscriberId',sub.id,'invoiceId',inv.id,
  'rate',rate,'fee',fee,'gross',gross,'discount',discount_value,
  'discountAmps',case when is_free then 0 else sub.ampere_discount end,
  'billedAmps',case when is_free then 0 else sub.amperes-sub.ampere_discount end,
  'charge',charge,'due',carried+charge,'status',status_value));
  n:=n+1; old_due:=old_due+due; total:=total+carried+charge;
 end loop;
 if n=0 then raise exception 'empty_account_use_empty_edit'; end if;
 return jsonb_build_object('ok',true,'previewOnly',true,'generatorId',gid,'epoch',p_expected_epoch,
 'activeMonth',target,'prices',p->'prices','subscribers',n,'oldOutstanding',old_due,
 'newOutstanding',total,'ledgerFingerprint',fingerprint,'plan',plan);
end;
$$;
revoke all on function moldatk_private.flutter_preview_unpaid_active_tariff_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;

-- Fixture-only repricing for reconciled accounts with no recorded payments.
begin;
create table moldatk_private.flutter_unpaid_tariff_edit_requests(
 generator_id uuid not null references public.generators(id),
 request_id uuid not null, actor_id uuid not null, epoch bigint not null,
 fingerprint text not null, receipt jsonb not null,
 primary key(generator_id,request_id)
);
alter table moldatk_private.flutter_unpaid_tariff_edit_requests enable row level security;
revoke all on moldatk_private.flutter_unpaid_tariff_edit_requests from public,anon,authenticated,service_role;
create function moldatk_private.flutter_edit_unpaid_active_tariff_v1(
 p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor uuid:=auth.uid(); gid uuid; actor_name text; e bigint; a jsonb;
 rid uuid; digest text; previous moldatk_private.flutter_unpaid_tariff_edit_requests%rowtype;
 preview jsonb; result jsonb; new_tiers jsonb; stamp timestamptz; target text;
 item jsonb; plan jsonb; n bigint:=0;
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
 or not (p_command ?& array['requestId','previewCommand','ledgerFingerprint'])
 or exists(select 1 from jsonb_object_keys(p_command) k(key)
 where key not in ('requestId','previewCommand','ledgerFingerprint'))
 or coalesce(p_command->>'requestId','') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or coalesce(p_command->>'ledgerFingerprint','') !~ '^[0-9a-f]{64}$'
 then raise exception 'invalid_active_tariff_edit'; end if;
 rid:=(p_command->>'requestId')::uuid;
 digest:=encode(sha256(convert_to(p_command::text,'UTF8')),'hex');
 select * into previous from moldatk_private.flutter_unpaid_tariff_edit_requests
 where generator_id=gid and request_id=rid;
 if found then
  if previous.actor_id<>actor or previous.epoch<>e or previous.fingerprint<>digest
  then raise exception 'active_tariff_edit_conflict'; end if;
  return previous.receipt||jsonb_build_object('replayed',true);
 end if;
 -- Lock all relevant fixture tables before recomputing the confirmed projection.
 lock table public.generator_monthly_tariffs,public.generator_subscribers,
 public.generator_invoices,public.generator_monthly_accounts,public.generator_payments,
 public.generator_payment_allocations,public.generator_cashbox_entries,
 public.generator_cashbox_resets in share row exclusive mode;
 preview:=moldatk_private.flutter_preview_unpaid_active_tariff_v1(p_command->'previewCommand',e);
 if preview->>'ledgerFingerprint' is distinct from p_command->>'ledgerFingerprint'
 then raise exception 'stale_tariff_preview'; end if;
 target:=preview->>'activeMonth'; plan:=preview->'plan'; stamp:=clock_timestamp();
 select jsonb_agg(t.value||(preview->'prices'->(t.value->>'id')) order by t.ord)
 into new_tiers from public.generator_monthly_tariffs m
 cross join lateral jsonb_array_elements(m.tiers) with ordinality t(value,ord)
 where m.generator_id=gid and m.id=target and m.is_current_active;
 update public.generator_monthly_tariffs set tiers=new_tiers,updated_at=stamp
 where generator_id=gid and id=target and is_current_active;
 if not found then raise exception 'stale_tariff'; end if;
 for item in select value from jsonb_array_elements(plan) loop
  update public.generator_invoices set price_per_ampere=(item->>'rate')::bigint,
  fixed_fee=(item->>'fee')::bigint,total_amount=(item->>'charge')::bigint,
  remaining_amount=(item->>'charge')::bigint,original_amperes=amperes,
  discounted_amperes=(item->>'discountAmps')::numeric,billed_amperes=(item->>'billedAmps')::numeric,
  gross_amount_before_discount=(item->>'gross')::bigint,discount_amount=(item->>'discount')::bigint,
  updated_at=stamp where generator_id=gid and id=item->>'invoiceId' and month_id=target
  and subscriber_id=item->>'subscriberId' and paid_amount=0 and status=item->>'status';
  if not found then raise exception 'stale_invoice'; end if;
  update public.generator_subscribers set amount_due=(item->>'due')::bigint,updated_at=stamp
  where generator_id=gid and id=item->>'subscriberId' and amount_paid=0;
  if not found then raise exception 'stale_subscriber'; end if;
  update public.generator_monthly_accounts set price_per_ampere=(item->>'rate')::bigint,
  fixed_fee=(item->>'fee')::bigint,month_charge=(item->>'charge')::bigint,
  remaining_amount=(item->>'due')::bigint,updated_at=stamp
  where generator_id=gid and subscriber_id=item->>'subscriberId' and month_id=target;
  n:=n+1;
 end loop;
 if n<>(preview->>'subscribers')::bigint then raise exception 'repricing_count_mismatch'; end if;
 insert into public.generator_audit_logs(generator_id,id,category,title,details,entity_id,actor_name)
 values(gid,'flutter-unpaid-tariff-'||rid::text,'update','تعديل التسعيرة','إعادة احتساب الفواتير غير المسددة فقط',target,actor_name);
 result:=jsonb_build_object('ok',true,'generatorId',gid,'epoch',e,'requestId',rid,
 'activeMonth',target,'prices',preview->'prices','invoicesChanged',n,
 'oldOutstanding',preview->'oldOutstanding','newOutstanding',preview->'newOutstanding',
 'updatedAt',stamp,'replayed',false);
 insert into moldatk_private.flutter_unpaid_tariff_edit_requests values(gid,rid,actor,e,digest,result);
 return result;
end;
$$;
revoke all on function moldatk_private.flutter_edit_unpaid_active_tariff_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
