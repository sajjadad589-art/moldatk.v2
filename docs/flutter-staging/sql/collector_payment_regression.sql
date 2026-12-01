begin;
insert into generators values ('11111111-1111-4111-8111-111111111111'),('22222222-2222-4222-8222-222222222222');
insert into profiles values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Fixture owner',true,'generator_admin'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111','Fixture collector',true,'employee');
insert into generator_collectors values
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111',
 true,'{"canCollectPayments":true}','line-a','["line-a"]',false);
insert into generator_sync_state values ('11111111-1111-4111-8111-111111111111',0);
insert into generator_lines(generator_id,id,name) values
 ('11111111-1111-4111-8111-111111111111','line-a','A'),
 ('22222222-2222-4222-8222-222222222222','foreign','B');
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers) values
 ('11111111-1111-4111-8111-111111111111','2026-10','October',false,
 '[{"id":"normal","type":"normal","pricePerAmpere":10000,"fixedFee":5000}]'),
 ('11111111-1111-4111-8111-111111111111','2026-11','November',true,
 '[{"id":"normal","type":"normal","pricePerAmpere":15000,"fixedFee":0},{"id":"free","type":"free","pricePerAmpere":0,"fixedFee":0}]');
update generator_monthly_tariffs set created_at=(id||'-01T00:00:00Z')::timestamptz;
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);

do $$
declare sid text; command jsonb; response jsonb; ledger jsonb; caught boolean;
begin
 response:=moldatk_private.flutter_create_subscriber_v1(
 '{"requestId":"11111111-0000-4000-8000-111111111111","fullName":"Fixture","code":null,"phone":"","tierId":"normal","lineId":"line-a","amperes":10,"discountAmperes":2,"debtMode":"prior","priorMonth":"2026-10","expectedCurrentMonth":"2026-11","expectedDebtIqd":85000}',0);
 sid:=response->>'subscriberId';
 select jsonb_agg(jsonb_build_object('id',id,'month',month_id,'status',status,'total',total_amount,'paid',paid_amount,'remaining',remaining_amount) order by month_id,id)
 into ledger from generator_invoices where subscriber_id=sid;
 command:=jsonb_build_object('requestId','99999999-0000-4000-8000-999999999999','subscriberId',sid,
 'expectedUpdatedAt',(select updated_at from generator_subscribers where id=sid),'expectedMonth','2026-11','expectedLedger',ledger,'amountIqd',45000);
 perform set_config('fixture.actor','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
 caught:=false;
 begin
   perform moldatk_private.flutter_collect_payment_v1(command,0);
 exception when no_data_found or insufficient_privilege then caught:=true; end;
 if not caught then raise exception 'owner endpoint accepted collector'; end if;
 update generator_collectors set assigned_line_id='other',assigned_line_ids='["other"]';
 caught:=false;
 begin
   perform moldatk_private.flutter_collect_collector_payment_v1(command,0);
 exception when insufficient_privilege then caught:=true; end;
 if not caught or exists(select 1 from generator_payments)
   then raise exception 'unassigned collector wrote payment'; end if;
 update generator_collectors set assigned_line_id='line-a',assigned_line_ids='["line-a"]';
 response:=moldatk_private.flutter_collector_payment_status_v1(command,0);
 if response->>'state' is distinct from 'unconfirmed' then raise exception 'unexpected prior payment'; end if;
 response:=moldatk_private.flutter_collect_collector_payment_v1(command,0);
 if response->>'debtAfter' is distinct from '40000'
   or response->'printData'->>'collectorName' is distinct from 'Fixture collector'
   or not exists(select 1 from generator_payments where subscriber_id=sid and amount=45000 and collector_name='Fixture collector')
   or not exists(select 1 from generator_invoices where subscriber_id=sid and month_id='2026-10' and paid_amount=45000 and remaining_amount=40000)
   then raise exception 'collector payment mismatch'; end if;
 response:=moldatk_private.flutter_collector_payment_status_v1(command,0);
 if response->>'state' is distinct from 'committed' then raise exception 'collector status mismatch'; end if;
 response:=moldatk_private.flutter_collect_collector_payment_v1(command,0);
 if response->>'replayed' is distinct from 'true'
   or (select count(*) from generator_payments)<>1
   or (select count(*) from generator_payment_allocations)<>1
   or (select count(*) from generator_cashbox_entries)<>1
   or (select sum(amount) from generator_cashbox_entries)<>45000
   then raise exception 'collector replay duplicated cash'; end if;
 update generator_collectors set permissions='{"canCollectPayments":false}';
 caught:=false;
 begin
   perform moldatk_private.flutter_collect_collector_payment_v1(command,0);
 exception when insufficient_privilege then caught:=true; end;
 if not caught then raise exception 'revoked collector replay accepted'; end if;
 caught:=false;
 begin
   perform moldatk_private.flutter_collector_payment_status_v1(command,0);
 exception when insufficient_privilege then caught:=true; end;
 if not caught then raise exception 'revoked collector status accepted'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_collect_collector_payment_v1(jsonb,bigint)','EXECUTE')
   or has_function_privilege('authenticated','moldatk_private.flutter_collect_payment_v1_core(jsonb,bigint,boolean)','EXECUTE')
   or has_function_privilege('authenticated','moldatk_private.flutter_collector_payment_status_v1(jsonb,bigint)','EXECUTE')
   then raise exception 'unexpected collector RPC access'; end if;
 raise notice 'PASS: collector assigned payment, receipt identity, allocations, cashbox, idempotency and revocation';
end;
$$;
rollback;
