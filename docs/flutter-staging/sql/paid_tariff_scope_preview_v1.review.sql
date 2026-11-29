-- Private fixture-only subset projection: paid/partial current invoices only.
begin;
create function moldatk_private.flutter_preview_paid_tariff_scope_v1(p_command jsonb,p_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare b jsonb; gid uuid; target text; inv public.generator_invoices%rowtype;
 sub public.generator_subscribers%rowtype; t jsonb; active public.generator_monthly_tariffs%rowtype;
 rate bigint; fee bigint; new_rate bigint; new_fee bigint; old_charge bigint; proposed bigint;
 a jsonb; n bigint:=0; original numeric:=0; recorded numeric:=0; remaining numeric:=0;
 new_remaining numeric:=0; excess numeric:=0; new_charge numeric:=0;
begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
 b:=moldatk_private.flutter_preview_active_tariff_v1(p_command,p_epoch);
 gid:=(b->>'generatorId')::uuid; target:=b->>'activeMonth';
 select * into strict active from public.generator_monthly_tariffs where generator_id=gid and id=target and is_current_active;
 if (select count(*) from public.generator_invoices where generator_id=gid and month_id=target)>10000
 then raise exception 'projection_capacity_exceeded'; end if;
 if exists(select 1 from public.generator_invoices where generator_id=gid and month_id=target and status<>'cancelled'
 group by subscriber_id having count(*)>1)
 then raise exception 'duplicate_active_invoice'; end if;
 for inv in select * from public.generator_invoices where generator_id=gid and month_id=target
 and status<>'cancelled' and (paid_amount<>0 or status in ('paid','partial')) order by id loop
  select * into strict sub from public.generator_subscribers where generator_id=gid and id=inv.subscriber_id;
  if inv.paid_amount=0 and inv.status='paid' and inv.total_amount=0 and inv.remaining_amount=0 then continue; end if;
  if inv.status not in ('paid','partial') or inv.paid_amount<=0
  or (inv.status='paid' and inv.remaining_amount<>0)
  or (inv.status='partial' and inv.remaining_amount<=0)
  or inv.tier='free' or sub.is_exempted or sub.tier<>inv.tier or sub.amperes<>inv.amperes
  or inv.amperes<=0 or inv.amperes>999999 or sub.ampere_discount<0 or sub.ampere_discount>inv.amperes
  or mod(sub.ampere_discount*2,1)<>0 or coalesce(inv.notes,'') like '%MOLDATK_%'
  then raise exception 'protected_or_inconsistent_invoice'; end if;
  select value into strict t from jsonb_array_elements(active.tiers) where value->>'type'=inv.tier;
  rate:=(t->>'pricePerAmpere')::bigint; fee:=(t->>'fixedFee')::bigint;
  new_rate:=(b->'prices'->(t->>'id')->>'pricePerAmpere')::bigint;
  new_fee:=(b->'prices'->(t->>'id')->>'fixedFee')::bigint;
  if rate<=0 or fee<0 or inv.price_per_ampere<>rate or inv.fixed_fee<>fee
  or mod(sub.ampere_discount*rate,1)<>0 or mod(sub.ampere_discount*new_rate,1)<>0
  then raise exception 'current_tariff_mismatch'; end if;
  old_charge:=inv.amperes::bigint*rate+fee-(sub.ampere_discount*rate)::bigint;
  if old_charge<>inv.total_amount then raise exception 'current_tariff_mismatch'; end if;
  proposed:=inv.amperes::bigint*new_rate+new_fee-(sub.ampere_discount*new_rate)::bigint;
  a:=moldatk_private.flutter_paid_tariff_projection_v1(inv.total_amount,inv.paid_amount,inv.remaining_amount,proposed);
  -- Require traceable, non-reversed allocations; unsupported legacy history
  -- must remain blocked rather than inferred from the invoice balance.
  if inv.paid_amount is distinct from coalesce((
   select sum(a.amount) from public.generator_payment_allocations a
   join public.generator_payments p on p.generator_id=a.generator_id and p.id=a.payment_id
   where a.generator_id=gid and a.subscriber_id=inv.subscriber_id
   and a.month_id=target and p.subscriber_id=inv.subscriber_id
   and not exists(select 1 from moldatk_private.flutter_payment_reversals r
    where r.generator_id=gid and r.payment_id=p.id)
  ),0) then raise exception 'paid_allocation_reconciliation_required'; end if;
  if exists(
   select 1 from public.generator_payment_allocations a
   join public.generator_payments p on p.generator_id=a.generator_id and p.id=a.payment_id
   where a.generator_id=gid and a.subscriber_id=inv.subscriber_id and a.month_id=target
   and not exists(select 1 from moldatk_private.flutter_payment_reversals r
    where r.generator_id=gid and r.payment_id=p.id)
   and (p.subscriber_id<>inv.subscriber_id
    or p.amount is distinct from (select coalesce(sum(x.amount),0)
     from public.generator_payment_allocations x where x.generator_id=gid and x.payment_id=p.id)
    or exists(select 1 from public.generator_payment_allocations x
     where x.generator_id=gid and x.payment_id=p.id and x.subscriber_id<>p.subscriber_id)
    or not exists(select 1 from public.generator_cashbox_entries c
     where c.generator_id=gid and c.source_id=p.id and c.amount=p.amount))
  ) then raise exception 'payment_provenance_required'; end if;
  n:=n+1; original:=original+inv.total_amount; recorded:=recorded+inv.paid_amount;
  remaining:=remaining+inv.remaining_amount; new_charge:=new_charge+proposed;
  new_remaining:=new_remaining+(a->>'proposedOutstanding')::bigint;
  excess:=excess+(a->>'excessPaid')::bigint;
 end loop;
 return jsonb_build_object('ok',true,'previewOnly',true,'writeEnabled',false,'scope','paid_current_invoices_only',
 'generatorId',gid,'epoch',p_epoch,'activeMonth',target,'paidInvoices',n,'originalCharge',original,
 'recordedPaid',recorded,'originalOutstanding',remaining,'proposedCharge',new_charge,
 'proposedOutstanding',new_remaining,'excessPaid',excess,'requiresCreditPolicy',excess>0);
end;
$$;
revoke all on function moldatk_private.flutter_preview_paid_tariff_scope_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
