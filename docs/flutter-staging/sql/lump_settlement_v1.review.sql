-- FIXTURE ONLY. Not a migration, hosted RPC, or production permission grant.
begin;
do $$ begin
 if current_database() <> 'moldatk_fixture' then raise exception 'fixture_database_required'; end if;
end $$;
create table moldatk_private.flutter_lump_requests(
 generator_id uuid not null references public.generators(id) on delete cascade,
 actor_id uuid not null, request_id uuid not null, epoch bigint not null,
 fingerprint text not null, subscriber_id text not null, payment_id text not null,
 receipt jsonb not null, before_ledger jsonb not null, after_ledger jsonb not null,
 before_meta jsonb not null, after_meta jsonb not null,
 before_subscriber jsonb not null, after_subscriber jsonb not null,
 primary key(generator_id,actor_id,request_id)
);
alter table moldatk_private.flutter_lump_requests enable row level security;
revoke all on moldatk_private.flutter_lump_requests from public,anon,authenticated,service_role;

create function moldatk_private.flutter_lump_settlement_v1(p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 actor uuid:=auth.uid(); gid uuid; actor_name text; access_state jsonb;
 rid uuid; fingerprint text; epoch_now bigint;
 old_request moldatk_private.flutter_lump_requests%rowtype;
 sub public.generator_subscribers%rowtype; inv public.generator_invoices%rowtype;
 month_now text; month_name text; sid text; pid text; receipt_no text; amount_value bigint; due bigint;
 cash_left bigint; applied bigint; waived bigint; waived_sum bigint:=0; current_paid bigint; prior_debt bigint;
 current_charge bigint; current_price bigint; applied_prior bigint:=0; applied_current bigint:=0;
 after_ledger jsonb; before_meta jsonb; after_meta jsonb;
 before_subscriber jsonb; after_subscriber jsonb;
 n integer:=0; allocation_list jsonb:='[]'::jsonb; ledger jsonb; receipt jsonb;
 received timestamptz; received_day date; portal_snapshot jsonb;
 portal_allocations jsonb:='[]'::jsonb; current_issue_date date;
begin
 if actor is null then raise exception 'not_authorized' using errcode='42501'; end if;
 select p.generator_id,p.full_name into strict gid,actor_name from public.profiles p
   where p.id=actor and p.is_active and p.role='generator_admin' for share;
 if gid is null or public.is_generator_admin_for(gid) is distinct from true then
   raise exception 'not_authorized' using errcode='42501';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(gid::text,89144));
 select coalesce((select epoch from public.generator_sync_state where generator_id=gid),0) into epoch_now;
 if p_expected_epoch is distinct from epoch_now or
   (coalesce(nullif(current_setting('request.headers',true),''),'{}')::jsonb->>'x-moldatk-sync-epoch') is distinct from epoch_now::text then
   raise exception 'MOLDATK_STALE_SYNC_EPOCH';
 end if;
 access_state:=public.get_my_subscription_access_state();
 if access_state->>'ok' is distinct from 'true' or access_state->>'accessActive' is distinct from 'true'
   or access_state#>>'{generator,id}' is distinct from gid::text then
   raise exception 'subscription_unavailable' using errcode='42501';
 end if;
 if jsonb_typeof(p_command) is distinct from 'object'
   or coalesce(p_command->>'requestId','') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
   or jsonb_typeof(p_command->'subscriberId') is distinct from 'string'
   or jsonb_typeof(p_command->'expectedUpdatedAt') is distinct from 'string'
   or jsonb_typeof(p_command->'expectedMonth') is distinct from 'string'
   or jsonb_typeof(p_command->'expectedLedger') is distinct from 'array'
   or jsonb_typeof(p_command->'amountIqd') is distinct from 'number'
   or coalesce(p_command->>'amountIqd','') !~ '^[0-9]+$'
   or exists(select 1 from jsonb_object_keys(p_command) k(key)
     where key not in ('requestId','subscriberId','expectedUpdatedAt','expectedMonth','expectedLedger','amountIqd')) then
   raise exception 'invalid_payment_command';
 end if;
 rid:=(p_command->>'requestId')::uuid;
 sid:=p_command->>'subscriberId';
 amount_value:=(p_command->>'amountIqd')::bigint;
 if amount_value<=0 or trim(sid)='' then raise exception 'invalid_payment_amount'; end if;
 fingerprint:=encode(sha256(convert_to(p_command::text,'UTF8')),'hex');
 select * into old_request from moldatk_private.flutter_lump_requests
   where generator_id=gid and actor_id=actor and request_id=rid;
 if found then
   if old_request.epoch<>epoch_now or old_request.fingerprint<>fingerprint
     or not exists(select 1 from public.generator_payments where generator_id=gid and id=old_request.payment_id)
     or not exists(select 1 from public.generator_subscribers where generator_id=gid and id=sid) then
     raise exception 'request_conflict_or_reset';
   end if;
   if exists(select 1 from public.generator_audit_logs where generator_id=gid and id='flutter-void-'||old_request.payment_id) then
     raise exception 'payment_already_reversed';
   end if;
   return old_request.receipt||jsonb_build_object('replayed',true);
 end if;
 select id,month_name_ar into strict month_now,month_name from public.generator_monthly_tariffs
   where generator_id=gid and is_current_active and jsonb_typeof(tiers)='array' and jsonb_array_length(tiers)>0 for share;
 if month_now is distinct from p_command->>'expectedMonth' then raise exception 'stale_tariff'; end if;
 select * into strict sub from public.generator_subscribers where generator_id=gid and id=sid for update;
 if sub.updated_at is distinct from (p_command->>'expectedUpdatedAt')::timestamptz then raise exception 'subscriber_changed'; end if;
 -- Account projections must match their invoice ledger before collecting cash.
 perform 1 from public.generator_monthly_accounts where generator_id=gid and subscriber_id=sid order by month_id for update;
 perform 1 from public.generator_invoices where generator_id=gid and subscriber_id=sid order by id for update;
 if exists(select 1 from public.generator_invoices where generator_id=gid and subscriber_id=sid
   and (month_id !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or month_id>month_now
     or status not in ('paid','partial','unpaid','free','cancelled')
     or total_amount<0 or paid_amount<0 or remaining_amount<0
     or (status<>'cancelled' and (paid_amount+remaining_amount<>total_amount
       or (status='paid' and remaining_amount<>0) or (status='free' and total_amount<>0)
       or (status='unpaid' and paid_amount<>0) or (status='partial' and (paid_amount<=0 or remaining_amount<=0)))))) then
   raise exception 'inconsistent_invoice_ledger';
 end if;
 if exists(select 1 from public.generator_invoices where generator_id=gid and subscriber_id=sid and status<>'cancelled'
   group by month_id having count(*)>1) then raise exception 'duplicate_month_invoice'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'month',month_id,'status',status,'total',total_amount,'paid',paid_amount,'remaining',remaining_amount) order by month_id,id),'[]'::jsonb)
   into ledger from public.generator_invoices where generator_id=gid and subscriber_id=sid;
 if ledger is distinct from p_command->'expectedLedger' then raise exception 'invoice_ledger_changed'; end if;
 select coalesce(sum(remaining_amount),0),coalesce(sum(remaining_amount) filter(where month_id<month_now),0)
   into due,prior_debt from public.generator_invoices where generator_id=gid and subscriber_id=sid and status<>'cancelled';
 select paid_amount,total_amount,issue_date,price_per_ampere into strict current_paid,current_charge,current_issue_date,current_price from public.generator_invoices
   where generator_id=gid and subscriber_id=sid and month_id=month_now and status<>'cancelled';
 if sub.is_exempted or sub.tier='free' then raise exception 'exempt_settlement_unavailable'; end if;
 if due is distinct from sub.amount_due or amount_value>due or due<=0 then raise exception 'payment_amount_or_ledger_mismatch'; end if;
 -- Never guess chronology or resurrect a debt whose tariff was removed.
 if exists(select 1 from public.generator_invoices i
   where i.generator_id=gid and i.subscriber_id=sid and i.status not in ('cancelled','free')
     and i.remaining_amount>0 and not exists(select 1 from public.generator_monthly_tariffs t
       where t.generator_id=gid and t.id=i.month_id))
   then raise exception 'missing_debt_tariff'; end if;
 -- Legacy repair calculates carried debt from earlier tariff creation order.
 -- Both calendar month order and tariff creation order must agree for existing
 -- live invoice months. Equal creation times are ambiguous and fail closed.
 if exists(
   select 1 from public.generator_monthly_tariffs t1
   join public.generator_monthly_tariffs t2 on t2.generator_id=t1.generator_id and t1.id<t2.id
   where t1.generator_id=gid and t1.created_at>=t2.created_at
     and exists(select 1 from public.generator_invoices i where i.generator_id=gid and i.subscriber_id=sid and i.month_id=t1.id and i.status<>'cancelled')
     and exists(select 1 from public.generator_invoices i where i.generator_id=gid and i.subscriber_id=sid and i.month_id=t2.id and i.status<>'cancelled')
 ) then raise exception 'tariff_chronology_mismatch'; end if;
 -- Require every affected live month to be canonical before applying a payment.
 -- Existing archived/deleted-tariff account rows are not silently rewritten.
 if exists(
   select 1 from public.generator_monthly_accounts a
   left join public.generator_monthly_tariffs t on t.generator_id=a.generator_id and t.id=a.month_id
   left join public.generator_invoices i on i.generator_id=a.generator_id and i.subscriber_id=a.subscriber_id
       and i.month_id=a.month_id and i.status<>'cancelled'
   where a.generator_id=gid and a.subscriber_id=sid
     and (t.id is null or i.id is null or a.month_id>month_now
       or a.month_charge is distinct from i.total_amount
       or a.paid_amount is distinct from i.paid_amount
       or a.carried_debt is distinct from coalesce((select sum(j.remaining_amount)
         from public.generator_invoices j where j.generator_id=gid and j.subscriber_id=sid
           and j.month_id<a.month_id and j.status not in ('cancelled','free')),0)
       or a.remaining_amount is distinct from a.carried_debt+i.remaining_amount)
 ) then raise exception 'monthly_account_reconciliation_required'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'notes',notes,'paymentDate',payment_date) order by id),'[]'::jsonb) into before_meta from public.generator_invoices where generator_id=gid and subscriber_id=sid;
 select jsonb_build_object('amountDue',amount_due,'amountPaid',amount_paid,'status',payment_status,'lastPaymentDate',last_payment_date) into before_subscriber from public.generator_subscribers where generator_id=gid and id=sid;
 pid:='flutter-lump-'||rid::text;
 receipt_no:='REC-'||rid::text;
 received:=clock_timestamp(); received_day:=(received at time zone 'Asia/Baghdad')::date;
 insert into public.generator_payments(generator_id,id,subscriber_id,received_at,amount,collector_name,receipt_number)
   values(gid,pid,sid,received,amount_value,actor_name,receipt_no);
 cash_left:=amount_value;
 for inv in select * from public.generator_invoices where generator_id=gid and subscriber_id=sid
   and status in ('unpaid','partial') and remaining_amount>0 order by month_id,id loop
   applied:=least(cash_left,inv.remaining_amount);
   waived:=inv.remaining_amount-applied;
   waived_sum:=waived_sum+waived;
   update public.generator_invoices set total_amount=inv.total_amount-waived,
     paid_amount=inv.paid_amount+applied, remaining_amount=0, status='paid',
     payment_date=case when applied>0 then received_day else inv.payment_date end,
     notes=concat_ws(' | ',nullif(inv.notes,''),'MOLDATK_LUMP_SETTLEMENT_ALL_DEBT|original='||inv.total_amount||'|paidBefore='||inv.paid_amount||'|received='||applied||'|waived='||waived),
     updated_at=received where generator_id=gid and id=inv.id;
   if applied>0 then
     n:=n+1;
     insert into public.generator_payment_allocations(generator_id,id,payment_id,subscriber_id,month_id,amount,allocation_order)
       values(gid,pid||'-'||n,pid,sid,inv.month_id,applied,n);
     portal_allocations:=portal_allocations||jsonb_build_array(jsonb_build_object('monthId',inv.month_id,'monthNameAr',inv.month_name_ar,'amount',applied));
   end if;
   allocation_list:=allocation_list||jsonb_build_array(jsonb_build_object('invoiceId',inv.id,'month',inv.month_id,'amount',applied,'waived',waived,'originalTotal',inv.total_amount,'paidBefore',inv.paid_amount));
   if inv.month_id=month_now then applied_current:=applied_current+applied;
   else applied_prior:=applied_prior+applied; end if;
   cash_left:=cash_left-applied;
 end loop;
 if cash_left<>0 or applied_current+applied_prior<>amount_value or waived_sum<>due-amount_value then raise exception 'allocation_mismatch'; end if;
 update public.generator_subscribers set amount_due=0,amount_paid=current_paid+applied_current,
   payment_status='paid',
   last_payment_date=received_day,updated_at=received where generator_id=gid and id=sid;
 -- Refresh each existing account projection from the post-payment ledger.
 -- Adjust affected charges by the explicit waiver; no tariff or identity change.
 with account_calc as (
   select a.month_id,i.total_amount as adjusted_charge,i.paid_amount as paid,i.remaining_amount as current_remaining,
     coalesce((select sum(j.remaining_amount) from public.generator_invoices j
       where j.generator_id=gid and j.subscriber_id=sid and j.month_id<a.month_id
         and j.status not in ('cancelled','free')),0)::bigint as carried
   from public.generator_monthly_accounts a join public.generator_invoices i
     on i.generator_id=a.generator_id and i.subscriber_id=a.subscriber_id
       and i.month_id=a.month_id and i.status<>'cancelled'
   where a.generator_id=gid and a.subscriber_id=sid
 )
 update public.generator_monthly_accounts a set month_charge=c.adjusted_charge,carried_debt=c.carried,paid_amount=c.paid,
   remaining_amount=c.carried+c.current_remaining,
   status=case when a.is_exempted then 'free' when c.carried+c.current_remaining=0 then 'paid'
     when c.paid>0 then 'partial' else 'unpaid' end,updated_at=received
 from account_calc c where a.generator_id=gid and a.subscriber_id=sid and a.month_id=c.month_id;
 receipt:=jsonb_build_object('ok',true,'requestId',rid,'generatorId',gid,'subscriberId',sid,
   'paymentId',pid,'receiptNumber',receipt_no,'receivedAt',received,'amountIqd',amount_value,
   'debtBefore',due,'debtAfter',0,'waivedAmount',waived_sum,'previousDebtBefore',prior_debt,'currentCharge',current_charge,
   'appliedToPrevious',applied_prior,'appliedToCurrent',applied_current,'allocations',allocation_list,'replayed',false,
   'printData',jsonb_build_object('subscriberName',sub.full_name,'subscriberCode',sub.code,
     'phone',coalesce(sub.phone,''),'lineName',coalesce(sub.line_name,''),'amperes',sub.amperes,
     'collectorName',actor_name,'monthNameAr',month_name,'pricePerAmpere',current_price));
 -- Preserve legacy SubscriberReceiptSnapshot field names for the QR portal.
 portal_snapshot:=jsonb_build_object('monthId',month_now,'monthNameAr',month_name,
   'issueDate',current_issue_date,'paymentDate',received,'amperes',sub.amperes,
   'totalAmount',current_charge,'paidAmount',amount_value,'remainingAmount',0,'waivedAmount',waived_sum,
   'status','paid',
   'receiptNumber',receipt_no,'collectorName',actor_name,'previousDebtBefore',prior_debt,
   'currentCharge',current_charge,'totalBeforePayment',due,'appliedToPreviousDebt',applied_prior,
   'appliedToCurrentMonth',applied_current,'totalOutstandingAfter',0,
   'paymentAllocations',portal_allocations);
 update public.generator_payments set receipt_snapshot=portal_snapshot where generator_id=gid and id=pid;
 -- Existing AFTER INSERT audit trigger projects the cashbox entry. Never insert it twice.
 insert into public.generator_audit_logs(id,generator_id,category,title,details,entity_id,entity_name,actor_name,amount,timestamp)
   values(pid,gid,'payment','تسديد مقطوع','قبض='||amount_value||'؛ إعفاء='||waived_sum||'؛ الذمة الأصلية='||due,sid,sub.full_name,actor_name,amount_value,received);
 if not exists(select 1 from public.generator_cashbox_entries where generator_id=gid and source_id=pid and amount=amount_value)
   then raise exception 'cashbox_projection_missing'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'month',month_id,'status',status,'total',total_amount,'paid',paid_amount,'remaining',remaining_amount) order by month_id,id),'[]'::jsonb)
   into after_ledger from public.generator_invoices where generator_id=gid and subscriber_id=sid;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'notes',notes,'paymentDate',payment_date) order by id),'[]'::jsonb) into after_meta from public.generator_invoices where generator_id=gid and subscriber_id=sid;
 select jsonb_build_object('amountDue',amount_due,'amountPaid',amount_paid,'status',payment_status,'lastPaymentDate',last_payment_date) into after_subscriber from public.generator_subscribers where generator_id=gid and id=sid;
 insert into moldatk_private.flutter_lump_requests(generator_id,actor_id,request_id,epoch,fingerprint,subscriber_id,payment_id,receipt,before_ledger,after_ledger,before_meta,after_meta,before_subscriber,after_subscriber)
   values(gid,actor,rid,epoch_now,fingerprint,sid,pid,receipt,ledger,after_ledger,before_meta,after_meta,before_subscriber,after_subscriber);
 return receipt;
end;
$$;
revoke all on function moldatk_private.flutter_lump_settlement_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
