begin;
insert into generators values ('11111111-1111-4111-8111-111111111111');
insert into profiles values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Owner',true,'generator_admin');
insert into generator_sync_state values ('11111111-1111-4111-8111-111111111111',0);
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers) values
 ('11111111-1111-4111-8111-111111111111','2026-11','November',true,'[{"id":"n","type":"normal","pricePerAmpere":10000,"fixedFee":0}]');
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
do $$
declare g uuid:='11111111-1111-4111-8111-111111111111'; c jsonb; p jsonb; before_rows jsonb; caught boolean;
begin
 insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,payment_status,amount_due,amount_paid)
 values(g,'s','1','Fixture','','normal',5,0,'partial',10000,40000),
 (g,'u','2','Unpaid','','normal',5,0,'unpaid',50000,0);
 insert into generator_invoices(generator_id,id,subscriber_id,month_id,month_name_ar,issue_date,amperes,tier,price_per_ampere,fixed_fee,total_amount,paid_amount,remaining_amount,status)
 values(g,'p','s','2026-11','November','2026-11-01',5,'normal',10000,0,50000,40000,10000,'partial'),
 (g,'u','u','2026-11','November','2026-11-01',5,'normal',10000,0,50000,0,50000,'unpaid');
 c:='{"expectedActiveMonth":"2026-11","expectedPrices":{"n":{"pricePerAmpere":10000,"fixedFee":0}},"prices":{"n":{"pricePerAmpere":6000,"fixedFee":0}}}';
 -- A paid invoice alone is not proof of payment.
 caught:=false;
 begin perform moldatk_private.flutter_preview_paid_tariff_scope_v1(c,0);
 exception when others then if sqlerrm<>'paid_allocation_reconciliation_required' then raise; end if; caught:=true; end;
 if not caught then raise exception 'untraceable payment accepted'; end if;
 insert into generator_payments(generator_id,id,subscriber_id,received_at,amount,collector_name,receipt_number)
 values(g,'paid-fixture','s',now(),40000,'Owner','TEST-PAID');
 insert into generator_payment_allocations(generator_id,id,payment_id,subscriber_id,month_id,amount,allocation_order)
 values(g,'allocation-fixture','paid-fixture','s','2026-11',40000,1);
 caught:=false;
 begin perform moldatk_private.flutter_preview_paid_tariff_scope_v1(c,0);
 exception when others then if sqlerrm<>'payment_provenance_required' then raise; end if; caught:=true; end;
 if not caught then raise exception 'missing cashbox accepted'; end if;
 insert into generator_cashbox_entries(generator_id,source_id,occurred_at,amount)
 values(g,'paid-fixture',now(),40000);
 select jsonb_agg(to_jsonb(i) order by i.id) into before_rows from generator_invoices i;
 p:=moldatk_private.flutter_preview_paid_tariff_scope_v1(c,0);
 if p->>'paidInvoices' is distinct from '1' or p->>'originalCharge' is distinct from '50000'
 or p->>'recordedPaid' is distinct from '40000' or p->>'proposedCharge' is distinct from '30000'
 or p->>'proposedOutstanding' is distinct from '0' or p->>'excessPaid' is distinct from '10000'
 or p->>'writeEnabled' is distinct from 'false' then raise exception 'paid scope mismatch'; end if;
 if before_rows is distinct from (select jsonb_agg(to_jsonb(i) order by i.id) from generator_invoices i)
 or (select count(*) from generator_payments)<>1 or (select count(*) from generator_cashbox_entries)<>1
 or (select amount from generator_payments where id='paid-fixture')<>40000
 or (select amount from generator_cashbox_entries where source_id='paid-fixture')<>40000
 then raise exception 'projection mutated financial state'; end if;
 update generator_invoices set remaining_amount=5000 where id='p';
 caught:=false;
 begin perform moldatk_private.flutter_preview_paid_tariff_scope_v1(c,0);
 exception when others then if sqlerrm<>'unreconciled_paid_invoice' then raise; end if; caught:=true; end;
 if not caught then raise exception 'inconsistent ledger accepted'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_preview_paid_tariff_scope_v1(jsonb,bigint)','EXECUTE')
 then raise exception 'private projection exposed'; end if;
 raise notice 'PASS: paid subset, unpaid exclusion, no mutation, ledger integrity, private boundary';
end;
$$;
rollback;
