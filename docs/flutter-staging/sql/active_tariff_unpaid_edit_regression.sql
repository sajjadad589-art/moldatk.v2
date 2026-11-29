begin;
insert into generators values ('11111111-1111-4111-8111-111111111111');
insert into profiles values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Owner',true,'generator_admin');
insert into generator_sync_state values ('11111111-1111-4111-8111-111111111111',0);
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers) values
 ('11111111-1111-4111-8111-111111111111','2026-10','October',false,'[{"id":"n","type":"normal","pricePerAmpere":6000,"fixedFee":0}]'),
 ('11111111-1111-4111-8111-111111111111','2026-11','November',true,'[{"id":"n","type":"normal","pricePerAmpere":8000,"fixedFee":0},{"id":"f","type":"free","pricePerAmpere":0,"fixedFee":0}]');
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
do $$
declare g uuid:='11111111-1111-4111-8111-111111111111'; c jsonb; p jsonb; cmd jsonb; r jsonb;
 caught boolean; historical jsonb; old_tariff jsonb;
begin
 insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,payment_status,amount_due,amount_paid)
 values(g,'s','1','Fixture','','normal',5,0.5,'unpaid',66000,0),(g,'f','2','Free','','free',3,0,'free',0,0);
 insert into generator_invoices(generator_id,id,subscriber_id,month_id,month_name_ar,issue_date,amperes,tier,price_per_ampere,fixed_fee,total_amount,paid_amount,remaining_amount,status)
 values(g,'old','s','2026-10','October','2026-10-01',5,'normal',6000,0,30000,0,30000,'unpaid'),
 (g,'current','s','2026-11','November','2026-11-01',5,'normal',8000,0,36000,0,36000,'unpaid'),
 (g,'free','f','2026-11','November','2026-11-01',3,'free',0,0,0,0,0,'free');
 insert into generator_monthly_accounts(generator_id,subscriber_id,month_id,month_charge,carried_debt,paid_amount,remaining_amount,status)
 values(g,'s','2026-11',36000,30000,0,66000,'unpaid');
 c:='{"expectedActiveMonth":"2026-11","expectedPrices":{"n":{"pricePerAmpere":8000,"fixedFee":0},"f":{"pricePerAmpere":0,"fixedFee":0}},"prices":{"n":{"pricePerAmpere":10000,"fixedFee":1000},"f":{"pricePerAmpere":0,"fixedFee":0}}}';
 select to_jsonb(i) into historical from generator_invoices i where id='old';
 select to_jsonb(t) into old_tariff from generator_monthly_tariffs t where id='2026-10';
 p:=moldatk_private.flutter_preview_unpaid_active_tariff_v1(c,0);
 if p->>'newOutstanding' is distinct from '76000' or p->>'oldOutstanding' is distinct from '66000'
 or p->>'subscribers' is distinct from '2' then raise exception 'projection mismatch'; end if;
 cmd:=jsonb_build_object('requestId','11111111-0000-4000-8000-111111111111','previewCommand',c,'ledgerFingerprint',p->'ledgerFingerprint');
 update generator_subscribers set updated_at=clock_timestamp() where id='s';
 caught:=false;
 begin perform moldatk_private.flutter_edit_unpaid_active_tariff_v1(cmd,0);
 exception when others then if sqlerrm<>'stale_tariff_preview' then raise; end if; caught:=true; end;
 if not caught then raise exception 'stale ledger accepted'; end if;
 p:=moldatk_private.flutter_preview_unpaid_active_tariff_v1(c,0);
 cmd:=jsonb_set(cmd,'{ledgerFingerprint}',p->'ledgerFingerprint');
 perform set_config('fixture.fail_invoice','yes',true);
 caught:=false;
 begin perform moldatk_private.flutter_edit_unpaid_active_tariff_v1(cmd,0);
 exception when others then if sqlerrm<>'fixture_invoice_failure' then raise; end if; caught:=true; end;
 if not caught or (select tiers->0->>'pricePerAmpere' from generator_monthly_tariffs where id='2026-11')<>'8000'
 or (select amount_due from generator_subscribers where id='s')<>66000
 then raise exception 'atomic rollback failed'; end if;
 perform set_config('fixture.fail_invoice','no',true);
 r:=moldatk_private.flutter_edit_unpaid_active_tariff_v1(cmd,0);
 if r->>'newOutstanding' is distinct from '76000'
 or not exists(select 1 from generator_invoices where id='current' and total_amount=46000 and paid_amount=0)
 or not exists(select 1 from generator_invoices where id='free' and total_amount=0 and status='free')
 or not exists(select 1 from generator_monthly_accounts where subscriber_id='s' and month_charge=46000 and remaining_amount=76000)
 or historical is distinct from (select to_jsonb(i) from generator_invoices i where id='old')
 or old_tariff is distinct from (select to_jsonb(t) from generator_monthly_tariffs t where id='2026-10')
 or exists(select 1 from generator_cashbox_entries) then raise exception 'repricing mismatch'; end if;
 r:=moldatk_private.flutter_edit_unpaid_active_tariff_v1(cmd,0);
 if r->>'replayed' is distinct from 'true' or (select count(*) from generator_audit_logs)<>1
 then raise exception 'replay duplicated'; end if;
 c:=jsonb_set(jsonb_set(jsonb_set(c,'{expectedPrices,n}',c->'prices'->'n'),'{prices,n,pricePerAmpere}','12000'),'{prices,n,fixedFee}','1000');
 update generator_invoices set paid_amount=1000,remaining_amount=45000,status='partial' where id='current';
 caught:=false;
 begin perform moldatk_private.flutter_preview_unpaid_active_tariff_v1(c,0);
 exception when others then if sqlerrm<>'paid_history_requires_review' then raise; end if; caught:=true; end;
 if not caught then raise exception 'paid history accepted'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_edit_unpaid_active_tariff_v1(jsonb,bigint)','EXECUTE')
 then raise exception 'private write exposed'; end if;
 raise notice 'PASS: populated unpaid repricing, historical debt, free tier, stale ledger, rollback, replay, payment guard';
end;
$$;
rollback;
