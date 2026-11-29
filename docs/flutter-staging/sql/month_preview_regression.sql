begin;
insert into generators values ('11111111-1111-4111-8111-111111111111');
insert into profiles values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Owner',true,'generator_admin'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111','Collector',true,'employee');
insert into generator_sync_state values ('11111111-1111-4111-8111-111111111111',0);
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers) values
 ('11111111-1111-4111-8111-111111111111','2026-11','November',true,
 '[{"id":"n","type":"normal","pricePerAmpere":8000,"fixedFee":0},{"id":"f","type":"free","pricePerAmpere":0,"fixedFee":0}]');
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
do $$
declare g uuid:='11111111-1111-4111-8111-111111111111'; c jsonb; r jsonb; caught boolean; before_rows jsonb;
begin
 insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,payment_status,amount_due,amount_paid)
 values(g,'s','1','Fixture','','normal',5,0.5,'partial',30000,10000),
 (g,'f','2','Free','','free',3,0,'free',0,0);
 insert into generator_invoices(generator_id,id,subscriber_id,month_id,month_name_ar,issue_date,amperes,tier,price_per_ampere,fixed_fee,total_amount,paid_amount,remaining_amount,status)
 values(g,'i','s','2026-11','November','2026-11-01',5,'normal',8000,0,40000,10000,30000,'partial'),
 (g,'fi','f','2026-11','November','2026-11-01',3,'free',0,0,0,0,0,'free');
 c:='{"expectedActiveMonth":"2026-11","targetMonth":"2026-12","prices":{"n":{"pricePerAmpere":10000,"fixedFee":1000},"f":{"pricePerAmpere":0,"fixedFee":0}}}';
 select jsonb_agg(to_jsonb(i) order by id) into before_rows from generator_invoices i;
 r:=moldatk_private.flutter_preview_month_v1(c,0);
 if r->>'newCharges' is distinct from '46000' or r->>'discounts' is distinct from '5000'
 or r->>'carriedDebt' is distinct from '30000' or r->>'expectedOutstanding' is distinct from '76000'
 or r->>'subscribers' is distinct from '2' or r->>'exempted' is distinct from '1'
 or r->>'previewOnly' is distinct from 'true'
 or before_rows is distinct from (select jsonb_agg(to_jsonb(i) order by id) from generator_invoices i)
 or (select count(*) from generator_monthly_tariffs)<>1 or exists(select 1 from generator_cashbox_entries)
 then raise exception 'month preview mismatch'; end if;
 caught:=false;
 begin perform moldatk_private.flutter_preview_month_v1(jsonb_set(c,'{prices,n,pricePerAmpere}','10001'),0);
 exception when others then if sqlerrm<>'fractional_iqd' then raise; end if; caught:=true; end;
 if not caught then raise exception 'fractional IQD accepted'; end if;
 update generator_subscribers set amount_due=1 where id='s';
 caught:=false;
 begin perform moldatk_private.flutter_preview_month_v1(c,0);
 exception when others then if sqlerrm<>'ledger_reconciliation_required' then raise; end if; caught:=true; end;
 if not caught then raise exception 'inconsistent debt accepted'; end if;
 update generator_subscribers set amount_due=30000 where id='s';
 insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers)
 values(g,'2026-12','December',false,'[]');
 caught:=false;
 begin perform moldatk_private.flutter_preview_month_v1(c,0);
 exception when others then if sqlerrm<>'target_month_already_exists' then raise; end if; caught:=true; end;
 if not caught then raise exception 'duplicate month accepted'; end if;
 perform set_config('fixture.actor','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
 caught:=false;
 begin perform moldatk_private.flutter_preview_month_v1(c,0);
 exception when no_data_found then caught:=true; when insufficient_privilege then caught:=true; end;
 if not caught then raise exception 'collector accepted'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_preview_month_v1(jsonb,bigint)','EXECUTE') then raise exception 'private exposed'; end if;
 raise notice 'PASS: next month estimate, half ampere, exemption, debt, no writes, fractional IQD, duplicate month and owner isolation';
end;
$$;
rollback;
