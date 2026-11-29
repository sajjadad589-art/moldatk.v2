begin;
insert into public.generators values ('11111111-1111-4111-8111-111111111111');
insert into public.profiles values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Owner',true,'generator_admin'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111','Collector',true,'employee');
insert into public.generator_sync_state values ('11111111-1111-4111-8111-111111111111',0);
insert into public.generator_settings(generator_id) values ('11111111-1111-4111-8111-111111111111');
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
do $$
declare g uuid:='11111111-1111-4111-8111-111111111111'; observed jsonb; command jsonb;
 result jsonb; caught boolean;
begin
 insert into public.generator_cashbox_entries(generator_id,source_id,occurred_at,amount)
 values(g,'original',clock_timestamp(),45000);
 observed:=moldatk_private.flutter_cashbox_observation_v1(0);
 command:=jsonb_build_object('requestId','aaaaaaaa-0000-4000-8000-aaaaaaaaaaaa',
 'expectedBalance',observed->'balance','expectedResetId',observed->'reset_id',
 'expectedLastSequence',observed->'lastSequence');
 -- Same net balance is not enough: a new pair of entries changes the sequence.
 insert into public.generator_cashbox_entries(generator_id,source_id,occurred_at,amount)
 values(g,'another',clock_timestamp(),1000),(g,'cancel',clock_timestamp(),-1000);
 caught:=false;
 begin
  perform moldatk_private.flutter_reset_cashbox_v1(command,0);
 exception when others then
  if sqlerrm<>'cashbox_changed' then raise; end if;
  caught:=true;
 end;
 if not caught or exists(select 1 from public.generator_cashbox_resets) then raise exception 'stale reset accepted'; end if;
 observed:=moldatk_private.flutter_cashbox_observation_v1(0);
 command:=command||jsonb_build_object('expectedLastSequence',observed->'lastSequence');
 result:=moldatk_private.flutter_reset_cashbox_v1(command,0);
 if result->>'previousBalance' is distinct from '45000' or result->>'balance' is distinct from '0'
 or (select count(*) from public.generator_cashbox_entries)<>3
 or (select count(*) from public.generator_cashbox_resets)<>1
 or not exists(select 1 from public.generator_settings where generator_id=g and wallet_reset_timestamp=(result->>'reset_at')::timestamptz)
 then raise exception 'reset mismatch'; end if;
 insert into public.generator_cashbox_entries(generator_id,source_id,occurred_at,amount)
 values(g,'new',clock_timestamp(),20000);
 result:=moldatk_private.flutter_reset_cashbox_v1(command,0);
 if result->>'replayed' is distinct from 'true'
 or (moldatk_private.flutter_cashbox_observation_v1(0)->>'balance') is distinct from '20000'
 or (select count(*) from public.generator_cashbox_resets)<>1 then raise exception 'replay reset new cash'; end if;
 caught:=false;
 begin
  perform moldatk_private.flutter_reset_cashbox_v1(command||'{"expectedBalance":1}',0);
 exception when others then
  if sqlerrm<>'cashbox_reset_request_conflict' then raise; end if;
  caught:=true;
 end;
 if not caught then raise exception 'changed replay accepted'; end if;
 perform set_config('fixture.actor','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
 caught:=false;
 begin
  perform moldatk_private.flutter_cashbox_observation_v1(0);
 exception when no_data_found then caught:=true;
 when insufficient_privilege then caught:=true;
 end;
 if not caught then raise exception 'collector accepted'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_reset_cashbox_v1(jsonb,bigint)','EXECUTE') then
 raise exception 'private reset callable'; end if;
 raise notice 'PASS: stale observation, immutable entries, exact retry, new collections preserved, changed request and collector denied';
end;
$$;
rollback;
