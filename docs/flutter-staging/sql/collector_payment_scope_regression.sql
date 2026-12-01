-- Disposable fixture only. Load the base fixture and private schema first.
-- Create roster fixture, load the guard, then exercise permission boundaries.
create table public.generator_collectors(
  id uuid primary key, generator_id uuid not null, is_active boolean not null,
  permissions jsonb not null, assigned_line_id text,
  assigned_line_ids jsonb not null, assigned_all_lines boolean not null
);
\ir collector_payment_scope_v1.review.sql
begin;
insert into generators values
 ('11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222');
insert into profiles values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Collector',true,'employee');
insert into generator_collectors values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',
 true,'{"canCollectPayments":true}','a','["a"]',false);
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,line_id,payment_status,amount_due,amount_paid)
values
 ('11111111-1111-4111-8111-111111111111','allowed','a','A','','normal',5,0,'a','unpaid',50000,0),
 ('11111111-1111-4111-8111-111111111111','denied','b','B','','normal',5,0,'b','unpaid',50000,0),
 ('22222222-2222-4222-8222-222222222222','foreign','a','C','','normal',5,0,'a','unpaid',50000,0);
do $$
declare sid text; rejected boolean;
begin
 if moldatk_private.flutter_assert_collector_payment_scope_v1('allowed',0)
   is distinct from '11111111-1111-4111-8111-111111111111'::uuid then
   raise exception 'allowed scope mismatch';
 end if;
 foreach sid in array array['denied','foreign','missing'] loop
   rejected:=false;
   begin
     perform moldatk_private.flutter_assert_collector_payment_scope_v1(sid,0);
   exception when insufficient_privilege then rejected:=true; end;
   if not rejected then raise exception 'unauthorized subscriber accepted'; end if;
 end loop;
 update generator_collectors set permissions='{"canCollectPayments":"true"}';
 rejected:=false;
 begin
   perform moldatk_private.flutter_assert_collector_payment_scope_v1('allowed',0);
 exception when insufficient_privilege then rejected:=true; end;
 if not rejected then raise exception 'non-boolean permission accepted'; end if;
 if exists(select 1 from generator_payments) or exists(select 1 from generator_cashbox_entries)
   then raise exception 'scope guard wrote financial data'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_assert_collector_payment_scope_v1(text,bigint)','EXECUTE')
   then raise exception 'unexpected public execution'; end if;
 raise notice 'PASS: collector scope guard, tenant/line isolation, explicit permission, no financial writes';
end;
$$;
rollback;
drop function moldatk_private.flutter_assert_collector_payment_scope_v1(text,bigint);
drop table public.generator_collectors;
