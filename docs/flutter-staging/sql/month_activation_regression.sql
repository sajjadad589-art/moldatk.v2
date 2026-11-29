begin;
insert into generators values ('11111111-1111-4111-8111-111111111111');
insert into profiles values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Owner',true,'generator_admin');
insert into generator_sync_state values ('11111111-1111-4111-8111-111111111111',0);
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers) values
 ('11111111-1111-4111-8111-111111111111','2025-11','November',true,
 '[{"id":"n","type":"normal","nameAr":"Normal","pricePerAmpere":8000,"fixedFee":0},{"id":"f","type":"free","nameAr":"Free","pricePerAmpere":0,"fixedFee":0}]');
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
do $$
declare g uuid:='11111111-1111-4111-8111-111111111111'; c jsonb; p jsonb; r jsonb; caught boolean; before_rows jsonb;
begin
 insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,payment_status,amount_due,amount_paid)
 values(g,'s','1','Fixture','','normal',5,0.5,'partial',30000,10000),
 (g,'f','2','Free','','free',3,0,'free',0,0);
 insert into generator_invoices(generator_id,id,subscriber_id,month_id,month_name_ar,issue_date,amperes,tier,price_per_ampere,fixed_fee,total_amount,paid_amount,remaining_amount,status)
 values(g,'i','s','2025-11','November','2025-11-01',5,'normal',8000,0,40000,10000,30000,'partial'),
 (g,'fi','f','2025-11','November','2025-11-01',3,'free',0,0,0,0,0,'free');
 p:='{"expectedActiveMonth":"2025-11","targetMonth":"2025-12","prices":{"n":{"pricePerAmpere":10000,"fixedFee":1000},"f":{"pricePerAmpere":0,"fixedFee":0}}}';
 c:=jsonb_build_object('requestId','11111111-0000-4000-8000-111111111111','previewCommand',p,
 'expectedPreview',moldatk_private.flutter_preview_month_v1(p,0));
 update generator_subscribers set full_name='Changed' where id='s';
 caught:=false;
 begin perform moldatk_private.flutter_activate_month_v1(c,0);
 exception when others then if sqlerrm<>'month_preview_changed' then raise; end if; caught:=true; end;
 if not caught or (select count(*) from generator_monthly_tariffs)<>1 then raise exception 'stale preview accepted'; end if;
 c:=jsonb_set(c,'{expectedPreview}',moldatk_private.flutter_preview_month_v1(p,0));
 select jsonb_agg(to_jsonb(i) order by id) into before_rows from generator_invoices i;
 perform set_config('fixture.fail_invoice','yes',true);
 caught:=false;
 begin perform moldatk_private.flutter_activate_month_v1(c,0);
 exception when others then if sqlerrm<>'fixture_invoice_failure' then raise; end if; caught:=true; end;
 if not caught or (select count(*) from generator_monthly_tariffs)<>1
 or not exists(select 1 from generator_monthly_tariffs where id='2025-11' and is_current_active)
 or (select count(*) from generator_monthly_accounts)<>0 then raise exception 'activation rollback failed'; end if;
 perform set_config('fixture.fail_invoice','no',true);
 r:=moldatk_private.flutter_activate_month_v1(c,0);
 if r->>'invoicesCreated' is distinct from '2' or r->>'expectedOutstanding' is distinct from '76000'
 or not exists(select 1 from generator_invoices where subscriber_id='s' and month_id='2025-12' and total_amount=46000 and paid_amount=0)
 or not exists(select 1 from generator_invoices where subscriber_id='f' and month_id='2025-12' and status='free' and total_amount=0)
 or not exists(select 1 from generator_monthly_accounts where subscriber_id='s' and month_id='2025-12' and carried_debt=30000 and remaining_amount=76000)
 or not exists(select 1 from generator_subscribers where id='s' and amount_due=76000 and amount_paid=0)
 or before_rows is distinct from (select jsonb_agg(to_jsonb(i) order by id) from generator_invoices i where month_id='2025-11')
 or (select count(*) from generator_monthly_tariffs where is_current_active)<>1 or exists(select 1 from generator_cashbox_entries)
 then raise exception 'activation mismatch'; end if;
 r:=moldatk_private.flutter_activate_month_v1(c,0);
 if r->>'replayed' is distinct from 'true' or (select count(*) from generator_invoices)<>4
 or (select count(*) from generator_audit_logs)<>1 then raise exception 'duplicate activation'; end if;
 caught:=false;
 begin perform moldatk_private.flutter_activate_month_v1(jsonb_set(c,'{requestId}','"22222222-0000-4000-8000-222222222222"'),0);
 exception when others then if sqlerrm<>'stale_tariff' then raise; end if; caught:=true; end;
 if not caught then raise exception 'second activation accepted'; end if;
 raise notice 'PASS: frozen preview, rollback, exact replay, protected prior invoices, free accounts, debt and cashbox unchanged';
end;
$$;
rollback;
