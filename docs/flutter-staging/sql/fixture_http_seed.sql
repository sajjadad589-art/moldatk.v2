-- Synthetic HTTP fixture, executed only after private SQL and role regressions.
do $$ begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
end $$;
create role fixture_http login noinherit password 'fixture_http_only';
grant anon,authenticated to fixture_http;
grant usage on schema public to anon,authenticated;
insert into generators values ('33333333-3333-4333-8333-333333333333'),('44444444-4444-4444-8444-444444444444');
insert into profiles values
 ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','33333333-3333-4333-8333-333333333333','HTTP owner',true,'generator_admin'),
 ('dddddddd-dddd-4ddd-8ddd-dddddddddddd','33333333-3333-4333-8333-333333333333','HTTP collector',true,'employee'),
 ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','44444444-4444-4444-8444-444444444444','Foreign owner',true,'generator_admin');
insert into generator_collectors values
 ('dddddddd-dddd-4ddd-8ddd-dddddddddddd','33333333-3333-4333-8333-333333333333',
 true,'{"canCollectPayments":true,"canPrintReceipts":true}','http-a','["http-a"]',false);
insert into generator_sync_state values ('33333333-3333-4333-8333-333333333333',0),('44444444-4444-4444-8444-444444444444',0);
insert into generator_lines(generator_id,id,name) values
 ('33333333-3333-4333-8333-333333333333','http-a','A'),
 ('33333333-3333-4333-8333-333333333333','http-b','B');
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers,created_at) values
 ('33333333-3333-4333-8333-333333333333','2026-10','October',false,
 '[{"id":"normal","type":"normal","pricePerAmpere":10000,"fixedFee":5000}]','2026-10-01T00:00:00Z'),
 ('33333333-3333-4333-8333-333333333333','2026-11','November',true,
 '[{"id":"normal","type":"normal","pricePerAmpere":15000,"fixedFee":0}]','2026-11-01T00:00:00Z');

-- Separate empty generator already has an owner and epoch; add a tariff for the HTTP edit test.
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers,created_at)
values ('44444444-4444-4444-8444-444444444444','2026-11','November',true,
 '[{"id":"normal","type":"normal","pricePerAmpere":15000,"fixedFee":0}]','2026-11-01T00:00:00Z');

-- Independent populated, unpaid generator for active tariff repricing over HTTP.
insert into generators values ('55555555-5555-4555-8555-555555555555');
insert into profiles values ('ffffffff-ffff-4fff-8fff-ffffffffffff','55555555-5555-4555-8555-555555555555','Unpaid owner',true,'generator_admin');
insert into generator_sync_state values ('55555555-5555-4555-8555-555555555555',0);
insert into generator_monthly_tariffs(generator_id,id,month_name_ar,is_current_active,tiers,created_at)
values ('55555555-5555-4555-8555-555555555555','2026-11','November',true,
 '[{"id":"normal","type":"normal","pricePerAmpere":15000,"fixedFee":0}]','2026-11-01T00:00:00Z');
insert into generator_subscribers(generator_id,id,code,full_name,phone,tier,amperes,ampere_discount,payment_status,amount_due,amount_paid)
values ('55555555-5555-4555-8555-555555555555','unpaid-s','1','Unpaid fixture','','normal',5,0,'unpaid',75000,0);
insert into generator_invoices(generator_id,id,subscriber_id,month_id,month_name_ar,issue_date,amperes,tier,price_per_ampere,fixed_fee,total_amount,paid_amount,remaining_amount,status)
values ('55555555-5555-4555-8555-555555555555','unpaid-i','unpaid-s','2026-11','November','2026-11-01',5,'normal',15000,0,75000,0,75000,'unpaid');
