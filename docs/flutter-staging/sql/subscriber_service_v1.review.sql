-- REVIEW ONLY. Restrict service changes to ordinary, wholly unpaid current invoices.
begin;
create table moldatk_private.flutter_service_requests(
 generator_id uuid not null references public.generators(id) on delete cascade,
 actor_id uuid not null,request_id uuid not null,epoch bigint not null,
 fingerprint text not null,receipt jsonb not null,
 primary key(generator_id,actor_id,request_id)
);
alter table moldatk_private.flutter_service_requests enable row level security;
revoke all on moldatk_private.flutter_service_requests from public,anon,authenticated,service_role;

create function moldatk_private.flutter_edit_service_v1(p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); gid uuid; actor_name text; e bigint; a jsonb;
 rid uuid; digest text; sid text; sub public.generator_subscribers%rowtype;
 tariff public.generator_monthly_tariffs%rowtype; tier_value jsonb; tier_name text;
 line_row public.generator_lines%rowtype; inv public.generator_invoices%rowtype;
 prior moldatk_private.flutter_service_requests%rowtype;
 amps integer; half_discount integer; rate bigint; fee bigint; gross bigint; discount_value bigint;
 new_total bigint; old_due bigint; carried bigint; new_due bigint; live_load bigint;
 ledger jsonb; result jsonb; stamp timestamptz;
begin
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
 or coalesce(p_command->>'requestId','') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or not (p_command ?& array['requestId','subscriberId','expectedUpdatedAt','month','tierId','amperes','discountHalfAmperes','expectedLedger','expectedRate','expectedFee','expectedDebt'])
 or exists(select 1 from jsonb_object_keys(p_command) k(key) where key not in
 ('requestId','subscriberId','expectedUpdatedAt','month','tierId','amperes','discountHalfAmperes','expectedLedger','expectedRate','expectedFee','expectedDebt'))
 or jsonb_typeof(p_command->'expectedLedger') is distinct from 'array'
 or coalesce(p_command->>'amperes','') !~ '^[0-9]{1,6}$'
 or coalesce(p_command->>'discountHalfAmperes','') !~ '^[0-9]{1,7}$'
 or coalesce(p_command->>'expectedRate','') !~ '^[0-9]{1,12}$'
 or coalesce(p_command->>'expectedFee','') !~ '^[0-9]{1,12}$'
 or coalesce(p_command->>'expectedDebt','') !~ '^[0-9]{1,18}$'
 or jsonb_typeof(p_command->'subscriberId') is distinct from 'string'
 or jsonb_typeof(p_command->'expectedUpdatedAt') is distinct from 'string'
 or jsonb_typeof(p_command->'tierId') is distinct from 'string'
 or coalesce(p_command->>'month','') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
 then raise exception 'invalid_service_command'; end if;
 rid:=(p_command->>'requestId')::uuid; sid:=p_command->>'subscriberId';
 digest:=encode(sha256(convert_to(p_command::text,'UTF8')),'hex');
 select * into prior from moldatk_private.flutter_service_requests where generator_id=gid and actor_id=actor and request_id=rid;
 if found then
  if prior.epoch<>e or prior.fingerprint<>digest or not exists(select 1 from public.generator_subscribers where generator_id=gid and id=sid)
  then raise exception 'service_request_conflict'; end if;
  return prior.receipt||jsonb_build_object('replayed',true);
 end if;
 amps:=(p_command->>'amperes')::integer; half_discount:=(p_command->>'discountHalfAmperes')::integer;
 if amps<=0 or half_discount>amps*2 then raise exception 'invalid_service_amperes'; end if;
 select * into strict sub from public.generator_subscribers where generator_id=gid and id=sid for update;
 if sub.updated_at is distinct from (p_command->>'expectedUpdatedAt')::timestamptz then raise exception 'subscriber_changed'; end if;
 select * into strict tariff from public.generator_monthly_tariffs where generator_id=gid and is_current_active for share;
 if tariff.id is distinct from p_command->>'month' then raise exception 'stale_tariff'; end if;
 select value into strict tier_value from jsonb_array_elements(tariff.tiers) where value->>'id'=p_command->>'tierId';
 tier_name:=tier_value->>'type';
 if sub.tier not in ('normal','commercial','golden','custom') or coalesce(tier_name,'') not in ('normal','commercial','golden','custom')
 then raise exception 'free_transition_requires_review'; end if;
 if coalesce(tier_value->>'pricePerAmpere','') !~ '^[0-9]{1,12}$'
 or coalesce(tier_value->>'fixedFee','') !~ '^[0-9]{1,12}$' then raise exception 'invalid_tariff'; end if;
 rate:=(tier_value->>'pricePerAmpere')::bigint; fee:=(tier_value->>'fixedFee')::bigint;
 if rate<>(p_command->>'expectedRate')::bigint or fee<>(p_command->>'expectedFee')::bigint
 then raise exception 'stale_tariff'; end if;
 select * into strict line_row from public.generator_lines where generator_id=gid and id=sub.line_id for update;
 select coalesce(sum(amperes),0) into live_load from public.generator_subscribers where generator_id=gid and line_id=sub.line_id;
 if live_load<sub.amperes or (line_row.max_capacity_amperes>0 and
 greatest(live_load,coalesce(line_row.current_load_amperes,0))-sub.amperes+amps>line_row.max_capacity_amperes)
 then raise exception 'line_capacity_exceeded'; end if;
 perform 1 from public.generator_monthly_accounts where generator_id=gid and subscriber_id=sid order by month_id for update;
 perform 1 from public.generator_invoices where generator_id=gid and subscriber_id=sid order by id for update;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'month',month_id,'status',status,
 'total',total_amount,'paid',paid_amount,'remaining',remaining_amount,'notes',coalesce(notes,'')) order by month_id,id),'[]'::jsonb)
 into ledger from public.generator_invoices where generator_id=gid and subscriber_id=sid;
 if jsonb_array_length(ledger)>100 or ledger is distinct from p_command->'expectedLedger' then raise exception 'ledger_changed'; end if;
 if exists(select 1 from public.generator_invoices where generator_id=gid and subscriber_id=sid and
 (month_id>tariff.id or month_id !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or status not in ('paid','partial','unpaid','free','cancelled') or total_amount<0 or paid_amount<0 or remaining_amount<0 or
 (status<>'cancelled' and (paid_amount+remaining_amount<>total_amount or
 (status in ('paid','free') and remaining_amount<>0) or (status='free' and total_amount<>0) or
 (status='unpaid' and paid_amount<>0) or (status='partial' and (paid_amount<=0 or remaining_amount<=0))))))
 or exists(select 1 from public.generator_invoices where generator_id=gid and subscriber_id=sid and status<>'cancelled' group by month_id having count(*)>1)
 then raise exception 'ledger_reconciliation_required'; end if;
 select * into strict inv from public.generator_invoices where generator_id=gid and subscriber_id=sid and month_id=tariff.id and status<>'cancelled';
 if inv.status<>'unpaid' or inv.paid_amount<>0 or inv.payment_date is not null
 or coalesce(inv.notes,'') like '%MOLDATK_ONBOARDING_NO_CURRENT_CHARGE%'
 or coalesce(inv.notes,'') like '%MOLDATK_LUMP_SETTLEMENT%'
 then raise exception 'protected_current_invoice'; end if;
 if exists(select 1 from public.generator_payment_allocations where generator_id=gid and subscriber_id=sid and month_id=tariff.id)
 then raise exception 'current_payment_history_requires_review'; end if;
 select coalesce(sum(remaining_amount),0) into old_due from public.generator_invoices where generator_id=gid and subscriber_id=sid and status<>'cancelled';
 if old_due<>sub.amount_due then raise exception 'ledger_reconciliation_required'; end if;
 carried:=old_due-inv.remaining_amount;
 -- Only the current projection can change. Existing later or inconsistent rows require review.
 if exists(select 1 from public.generator_monthly_accounts m where m.generator_id=gid and m.subscriber_id=sid and
 (m.month_id>tariff.id or (m.month_id=tariff.id and
 (m.month_charge<>inv.total_amount or m.paid_amount<>0 or m.carried_debt<>carried or m.remaining_amount<>old_due or m.is_exempted))))
 then raise exception 'monthly_account_reconciliation_required'; end if;
 gross:=amps::bigint*rate+fee;
 if mod(half_discount::bigint*rate,2)<>0 then raise exception 'fractional_iqd'; end if;
 discount_value:=half_discount::bigint*rate/2;
 new_total:=gross-discount_value; new_due:=carried+new_total;
 if new_total<=0 or new_due<>(p_command->>'expectedDebt')::bigint then raise exception 'stale_debt_confirmation'; end if;
 stamp:=clock_timestamp();
 update public.generator_invoices set amperes=amps,tier=tier_name,price_per_ampere=rate,fixed_fee=fee,
 total_amount=new_total,remaining_amount=new_total,original_amperes=amps,
 discounted_amperes=half_discount::numeric/2,billed_amperes=amps-half_discount::numeric/2,
 gross_amount_before_discount=gross,discount_amount=discount_value,updated_at=stamp
 where generator_id=gid and id=inv.id;
 update public.generator_subscribers set amperes=amps,tier=tier_name,ampere_discount=half_discount::numeric/2,
 amount_due=new_due,amount_paid=0,payment_status=case when exists(select 1 from public.generator_invoices
 where generator_id=gid and subscriber_id=sid and status='partial') then 'partial' else 'unpaid' end,
 updated_at=stamp where generator_id=gid and id=sid;
 update public.generator_monthly_accounts set amperes=amps,tier=tier_name,price_per_ampere=rate,fixed_fee=fee,
 month_charge=new_total,remaining_amount=new_due,status='unpaid',updated_at=stamp
 where generator_id=gid and subscriber_id=sid and month_id=tariff.id;
 perform public.moldatk_recount_generator_line(gid,sub.line_id);
 insert into public.generator_audit_logs(id,generator_id,category,title,details,entity_id,entity_name,actor_name)
 values('flutter-service-'||rid::text,gid,'update','تعديل الاشتراك','إعادة احتساب فاتورة الشهر غير المسددة',sid,sub.full_name,actor_name);
 result:=jsonb_build_object('ok',true,'generatorId',gid,'subscriberId',sid,'requestId',rid,
 'amperes',amps,'discountHalfAmperes',half_discount,'tierId',p_command->>'tierId',
 'debtAfter',new_due,'currentTotal',new_total,'replayed',false,'updatedAt',stamp);
 insert into moldatk_private.flutter_service_requests values(gid,actor,rid,e,digest,result);
 return result;
end;
$$;
revoke all on function moldatk_private.flutter_edit_service_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
