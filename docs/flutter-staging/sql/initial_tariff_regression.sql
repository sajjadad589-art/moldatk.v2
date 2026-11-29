begin;
insert into generators values ('11111111-1111-4111-8111-111111111111'),('22222222-2222-4222-8222-222222222222');
insert into profiles values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Owner',true,'generator_admin'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111','Collector',true,'employee'),
 ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','22222222-2222-4222-8222-222222222222','Other',true,'generator_admin');
insert into generator_sync_state values ('11111111-1111-4111-8111-111111111111',0),('22222222-2222-4222-8222-222222222222',0);
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
do $$
declare g uuid:='11111111-1111-4111-8111-111111111111'; other_g uuid:='22222222-2222-4222-8222-222222222222';
 c jsonb; r jsonb; caught boolean; m text:=to_char(clock_timestamp() at time zone 'Asia/Baghdad','YYYY-MM');
begin
 c:=jsonb_build_object('requestId','11111111-0000-4000-8000-111111111111','month',m,
 'prices',jsonb_build_object('normal',10000,'commercial',15000,'golden',20000));
 caught:=false;
 begin perform moldatk_private.flutter_initial_tariff_v1(jsonb_set(c,'{prices,normal}','0'),0);
 exception when others then if sqlerrm<>'invalid_initial_prices' then raise; end if; caught:=true; end;
 if not caught then raise exception 'zero paid price accepted'; end if;
 r:=moldatk_private.flutter_initial_tariff_v1(c,0);
 if r->>'invoicesCreated' is distinct from '0' or jsonb_array_length(r->'tiers')<>4
 or not exists(select 1 from generator_monthly_tariffs where generator_id=g and id=m and is_current_active)
 or not exists(select 1 from jsonb_array_elements(r->'tiers') t where t->>'type'='free' and t->>'pricePerAmpere'='0')
 or exists(select 1 from generator_invoices) or exists(select 1 from generator_cashbox_entries)
 then raise exception 'bootstrap mismatch'; end if;
 r:=moldatk_private.flutter_initial_tariff_v1(c,0);
 if r->>'replayed' is distinct from 'true' or (select count(*) from generator_audit_logs)<>1 then raise exception 'duplicate bootstrap'; end if;
 caught:=false;
 begin perform moldatk_private.flutter_initial_tariff_v1(jsonb_set(c,'{prices,normal}','11000'),0);
 exception when others then if sqlerrm<>'initial_tariff_request_conflict' then raise; end if; caught:=true; end;
 if not caught then raise exception 'modified replay accepted'; end if;
 caught:=false;
 begin perform moldatk_private.flutter_initial_tariff_v1(jsonb_set(c,'{requestId}','"22222222-0000-4000-8000-222222222222"'),0);
 exception when others then if sqlerrm<>'initial_tariff_requires_empty_generator' then raise; end if; caught:=true; end;
 if not caught then raise exception 'second bootstrap accepted'; end if;
 perform set_config('fixture.actor','cccccccc-cccc-4ccc-8ccc-cccccccccccc',true);
 -- A no-tariff legacy subscriber must not be assigned debt by bootstrap.
 insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,payment_status,amount_due,amount_paid)
 values(other_g,'legacy','1','Legacy','','normal',5,0,'unpaid',0,0);
 caught:=false;
 begin perform moldatk_private.flutter_initial_tariff_v1(c,0);
 exception when others then if sqlerrm<>'initial_tariff_requires_empty_generator' then raise; end if; caught:=true; end;
 if not caught or exists(select 1 from generator_monthly_tariffs where generator_id=other_g)
 then raise exception 'legacy bootstrap accepted'; end if;
 perform set_config('fixture.actor','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
 caught:=false;
 begin perform moldatk_private.flutter_initial_tariff_v1(c,0);
 exception when no_data_found then caught:=true; when insufficient_privilege then caught:=true; end;
 if not caught then raise exception 'collector accepted'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_initial_tariff_v1(jsonb,bigint)','EXECUTE') then raise exception 'private exposed'; end if;
 raise notice 'PASS: initial tariff, empty generator, no billing, exact replay, conflict, existing subscriber and owner checks';
end;
$$;
rollback;
