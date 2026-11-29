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
declare g uuid:='11111111-1111-4111-8111-111111111111'; c jsonb; r jsonb;
 bad jsonb; caught boolean; before_rows jsonb; before_tariff jsonb; before_sub jsonb;
begin
 insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,payment_status,amount_due,amount_paid)
 values(g,'s','1','Fixture','','normal',5,0,'partial',30000,10000),
 (g,'f','2','Free','','free',3,0,'free',0,0);
 insert into generator_invoices(generator_id,id,subscriber_id,month_id,month_name_ar,issue_date,amperes,tier,price_per_ampere,fixed_fee,total_amount,paid_amount,remaining_amount,status)
 values(g,'i','s','2026-11','November','2026-11-01',5,'normal',8000,0,40000,10000,30000,'partial'),
 (g,'fi','f','2026-11','November','2026-11-01',3,'free',0,0,0,0,0,'free'),
 (g,'prior','s','2026-10','October','2026-10-01',5,'normal',7000,0,35000,35000,0,'paid');
 c:='{"expectedActiveMonth":"2026-11","expectedPrices":{"n":{"pricePerAmpere":8000,"fixedFee":0},"f":{"pricePerAmpere":0,"fixedFee":0}},"prices":{"n":{"pricePerAmpere":10000,"fixedFee":0},"f":{"pricePerAmpere":0,"fixedFee":0}}}';
 select jsonb_agg(to_jsonb(i) order by id) into before_rows from generator_invoices i;
 select jsonb_agg(to_jsonb(t) order by id) into before_tariff from generator_monthly_tariffs t;
 select jsonb_agg(to_jsonb(s) order by id) into before_sub from generator_subscribers s;
 r:=public.flutter_stage_preview_active_tariff_v1(c,0);
 if r->>'previewOnly' is distinct from 'true' or r->>'writeEnabled' is distinct from 'false'
 or r->>'financialReviewRequired' is distinct from 'true'
 or r->>'subscribers' is distinct from '2' or r->>'currentInvoices' is distinct from '2'
 or r->>'currentPaid' is distinct from '10000' or r->>'currentOutstanding' is distinct from '30000'
 or r->'prices' is distinct from c->'prices' then raise exception 'preview mismatch'; end if;
 foreach bad in array array[
 jsonb_set(c,'{expectedPrices,n,pricePerAmpere}','7000'),
 jsonb_set(c,'{prices,f,pricePerAmpere}','1'),
 jsonb_set(c,'{prices,n,pricePerAmpere}','0'),
 jsonb_set(c,'{prices}',c->'expectedPrices'),
 jsonb_set(c,'{expectedActiveMonth}','"2026-10"')
 ] loop
  caught:=false;
  begin perform public.flutter_stage_preview_active_tariff_v1(bad,0);
  exception when others then
   if sqlerrm not in ('stale_tariff_price','invalid_tier_price','no_tariff_change','stale_tariff') then raise; end if;
   caught:=true;
  end;
  if not caught then raise exception 'unsafe preview accepted'; end if;
 end loop;
 caught:=false;
 begin perform public.flutter_stage_preview_active_tariff_v1(c,1);
 exception when others then if sqlerrm<>'MOLDATK_STALE_SYNC_EPOCH' then raise; end if; caught:=true; end;
 if not caught then raise exception 'stale epoch accepted'; end if;
 perform set_config('fixture.actor','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
 caught:=false;
 begin perform public.flutter_stage_preview_active_tariff_v1(c,0);
 exception when insufficient_privilege then caught:=true; end;
 if not caught then raise exception 'collector accepted'; end if;
 if before_rows is distinct from (select jsonb_agg(to_jsonb(i) order by id) from generator_invoices i)
 or before_tariff is distinct from (select jsonb_agg(to_jsonb(t) order by id) from generator_monthly_tariffs t)
 or before_sub is distinct from (select jsonb_agg(to_jsonb(s) order by id) from generator_subscribers s)
 or exists(select 1 from generator_cashbox_entries)
 then raise exception 'read-only preview changed data'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_preview_active_tariff_v1(jsonb,bigint)','EXECUTE')
 or has_function_privilege('anon','public.flutter_stage_preview_active_tariff_v1(jsonb,bigint)','EXECUTE')
 or not has_function_privilege('authenticated','public.flutter_stage_preview_active_tariff_v1(jsonb,bigint)','EXECUTE')
 then raise exception 'incorrect grants'; end if;
 raise notice 'PASS: active tariff preview, historical preservation, free tier, stale prices, epoch, owner and grants';
end;
$$;
rollback;
