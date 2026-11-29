begin;
insert into generators values ('11111111-1111-4111-8111-111111111111');
insert into profiles values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Owner',true,'generator_admin');
insert into generator_sync_state values ('11111111-1111-4111-8111-111111111111',0);
insert into generator_lines(generator_id,id,name,max_capacity_amperes) values ('11111111-1111-4111-8111-111111111111','l','A',10);
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers) values
 ('11111111-1111-4111-8111-111111111111','2026-11','November',true,'[{"id":"normal","type":"normal","pricePerAmpere":10000,"fixedFee":0}]');
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
do $$
declare g uuid:='11111111-1111-4111-8111-111111111111'; sid text; c jsonb; r jsonb; caught boolean;
begin
 insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,line_id,line_name,payment_status,amount_due,amount_paid)
 values(g,'s','1','Fixture','','normal',5,0,'l','A','unpaid',70000,0);
 sid:='s';
 insert into generator_invoices(generator_id,id,subscriber_id,month_id,month_name_ar,issue_date,amperes,tier,price_per_ampere,fixed_fee,total_amount,paid_amount,remaining_amount,status)
 values(g,'old',sid,'2026-10','October','2026-10-01',5,'normal',6000,0,30000,0,30000,'unpaid'),
 (g,'current',sid,'2026-11','November','2026-11-01',5,'normal',8000,0,40000,0,40000,'unpaid');
 insert into generator_monthly_accounts(generator_id,subscriber_id,month_id,month_charge,carried_debt,paid_amount,remaining_amount,status)
 values(g,sid,'2026-11',40000,30000,0,70000,'unpaid');
 perform moldatk_recount_generator_line(g,'l');
 c:=jsonb_build_object('requestId','11111111-0000-4000-8000-111111111111','subscriberId',sid,
 'expectedUpdatedAt',(select updated_at from generator_subscribers where id=sid),'month','2026-11','tierId','normal',
 'amperes',6,'discountHalfAmperes',1,'expectedRate',10000,'expectedFee',0,'expectedDebt',85000,
 'expectedLedger',(select jsonb_agg(jsonb_build_object('id',id,'month',month_id,'status',status,'total',total_amount,
 'paid',paid_amount,'remaining',remaining_amount,'notes',coalesce(notes,'')) order by month_id,id) from generator_invoices));
 caught:=false;
 begin
 perform moldatk_private.flutter_edit_service_v1(c||'{"amperes":11}',0);
 exception when others then if sqlerrm<>'line_capacity_exceeded' then raise; end if; caught:=true;
 end;
 if not caught then raise exception 'capacity guard failed'; end if;
 perform set_config('fixture.fail_invoice','yes',true);
 caught:=false;
 begin
 perform moldatk_private.flutter_edit_service_v1(c,0);
 exception when others then if sqlerrm<>'fixture_invoice_failure' then raise; end if; caught:=true;
 end;
 if not caught or (select amount_due from generator_subscribers where id=sid)<>70000 then raise exception 'rollback failed'; end if;
 perform set_config('fixture.fail_invoice','no',true);
 r:=moldatk_private.flutter_edit_service_v1(c,0);
 if r->>'debtAfter' is distinct from '85000' or r->>'currentTotal' is distinct from '55000'
 or not exists(select 1 from generator_invoices where id='old' and total_amount=30000 and remaining_amount=30000)
 or not exists(select 1 from generator_monthly_accounts where subscriber_id=sid and month_charge=55000 and remaining_amount=85000)
 or not exists(select 1 from generator_lines where id='l' and current_load_amperes=6)
 or exists(select 1 from generator_cashbox_entries)
 then raise exception 'service edit mismatch'; end if;
 r:=moldatk_private.flutter_edit_service_v1(c,0);
 if r->>'replayed' is distinct from 'true' or (select count(*) from generator_audit_logs)<>1 then raise exception 'replay duplicated'; end if;
 caught:=false;
 begin
 perform moldatk_private.flutter_edit_service_v1(c||'{"expectedDebt":1}',0);
 exception when others then if sqlerrm<>'service_request_conflict' then raise; end if; caught:=true;
 end;
 if not caught then raise exception 'changed replay accepted'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_edit_service_v1(jsonb,bigint)','EXECUTE') then raise exception 'private exposed'; end if;
 raise notice 'PASS: service change, capacity, rollback, historical debt, projection, replay and cashbox unchanged';
end;
$$;
rollback;
