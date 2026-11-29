begin;
insert into generators values ('11111111-1111-4111-8111-111111111111');
insert into profiles values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Owner',true,'generator_admin');
insert into generator_sync_state values ('11111111-1111-4111-8111-111111111111',0);
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers) values
 ('11111111-1111-4111-8111-111111111111','2026-11','November',true,
 '[{"id":"n","type":"normal","pricePerAmpere":8000,"fixedFee":0,"nameAr":"نهاري"},{"id":"f","type":"free","pricePerAmpere":0,"fixedFee":0}]'),
 ('11111111-1111-4111-8111-111111111111','2026-10','October',false,'[]');
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
do $$
declare g uuid:='11111111-1111-4111-8111-111111111111'; c jsonb; p jsonb; cmd jsonb; r jsonb;
 caught boolean; old_row jsonb;
begin
 c:='{"expectedActiveMonth":"2026-11","expectedPrices":{"n":{"pricePerAmpere":8000,"fixedFee":0},"f":{"pricePerAmpere":0,"fixedFee":0}},"prices":{"n":{"pricePerAmpere":10000,"fixedFee":0},"f":{"pricePerAmpere":0,"fixedFee":0}}}';
 p:=moldatk_private.flutter_preview_active_tariff_v1(c,0);
 cmd:=jsonb_build_object('requestId','11111111-0000-4000-8000-111111111111','previewCommand',c,'tariffFingerprint',p->'tariffFingerprint');
 select to_jsonb(t) into old_row from generator_monthly_tariffs t where id='2026-10';
 caught:=false;
 begin perform moldatk_private.flutter_edit_empty_active_tariff_v1(jsonb_set(cmd,'{tariffFingerprint}',to_jsonb(repeat('0',64))),0);
 exception when others then if sqlerrm<>'stale_tariff_preview' then raise; end if; caught:=true; end;
 if not caught then raise exception 'stale preview accepted'; end if;
 r:=moldatk_private.flutter_edit_empty_active_tariff_v1(cmd,0);
 if r->>'invoicesChanged' is distinct from '0' or r->>'replayed' is distinct from 'false'
 or not exists(select 1 from generator_monthly_tariffs t where id='2026-11' and tiers->0->>'pricePerAmpere'='10000' and tiers->0->>'nameAr'='نهاري')
 or old_row is distinct from (select to_jsonb(t) from generator_monthly_tariffs t where id='2026-10')
 or exists(select 1 from generator_invoices) or exists(select 1 from generator_cashbox_entries)
 then raise exception 'edit mismatch'; end if;
 r:=moldatk_private.flutter_edit_empty_active_tariff_v1(cmd,0);
 if r->>'replayed' is distinct from 'true' or (select count(*) from generator_audit_logs)<>1
 then raise exception 'duplicate edit'; end if;
 caught:=false;
 begin perform moldatk_private.flutter_edit_empty_active_tariff_v1(jsonb_set(cmd,'{tariffFingerprint}',to_jsonb(repeat('0',64))),0);
 exception when others then if sqlerrm<>'active_tariff_edit_conflict' then raise; end if; caught:=true; end;
 if not caught then raise exception 'modified replay accepted'; end if;
 c:=jsonb_set(jsonb_set(c,'{expectedPrices,n,pricePerAmpere}','10000'),'{prices,n,pricePerAmpere}','12000');
 p:=moldatk_private.flutter_preview_active_tariff_v1(c,0);
 cmd:=jsonb_build_object('requestId','22222222-0000-4000-8000-222222222222','previewCommand',c,'tariffFingerprint',p->'tariffFingerprint');
 insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,payment_status,amount_due,amount_paid)
 values(g,'s','1','Fixture','','normal',5,0,'unpaid',0,0);
 caught:=false;
 begin perform moldatk_private.flutter_edit_empty_active_tariff_v1(cmd,0);
 exception when others then if sqlerrm<>'active_tariff_requires_financial_review' then raise; end if; caught:=true; end;
 if not caught then raise exception 'populated account edit accepted'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_edit_empty_active_tariff_v1(jsonb,bigint)','EXECUTE')
 then raise exception 'private edit exposed'; end if;
 raise notice 'PASS: empty active tariff edit, stale preview, historical preservation, replay, populated account block';
end;
$$;
rollback;
