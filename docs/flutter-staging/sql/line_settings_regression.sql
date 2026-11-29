begin;
insert into public.generators values ('11111111-1111-4111-8111-111111111111');
insert into public.profiles values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','Owner',true,'generator_admin'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111','Collector',true,'employee');
insert into public.generator_sync_state values ('11111111-1111-4111-8111-111111111111',0);
select set_config('fixture.actor','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
select set_config('fixture.access','active',true);
select set_config('request.headers','{"x-moldatk-sync-epoch":"0"}',true);
do $$
declare g uuid:='11111111-1111-4111-8111-111111111111'; result jsonb; command jsonb; edit jsonb; lid text; caught boolean;
begin
 command:='{"requestId":"aaaaaaaa-0000-4000-8000-aaaaaaaaaaaa","mode":"create","lineId":null,"name":"Line A","zone":"Zone","technician":"Tech","capacity":100,"expectedUpdatedAt":null}';
 result:=moldatk_private.flutter_save_line_settings_v1(command,0);
 lid:=result->>'lineId';
 if result->>'capacity' is distinct from '100' or (select count(*) from public.generator_lines)<>1
 or (select count(*) from public.generator_audit_logs)<>1 then raise exception 'create line failed'; end if;
 if (moldatk_private.flutter_save_line_settings_v1(command,0)->>'replayed') is distinct from 'true'
 or (select count(*) from public.generator_lines)<>1 then raise exception 'duplicate replay'; end if;
 caught:=false;
 begin
  perform moldatk_private.flutter_save_line_settings_v1(command||'{"requestId":"bbbbbbbb-0000-4000-8000-bbbbbbbbbbbb"}',0);
 exception when others then
  if sqlerrm<>'duplicate_line_name' then raise; end if;
  caught:=true;
 end;
 if not caught then raise exception 'duplicate name allowed'; end if;
 edit:=jsonb_build_object('requestId','cccccccc-0000-4000-8000-cccccccccccc','mode','edit','lineId',lid,
 'name','Line A','zone','New Zone','technician','New Tech','capacity',80,'expectedUpdatedAt',result->>'updatedAt');
 update public.generator_lines set current_load_amperes=90 where generator_id=g and id=lid;
 caught:=false;
 begin
  perform moldatk_private.flutter_save_line_settings_v1(edit,0);
 exception when others then
  if sqlerrm<>'capacity_below_existing_load' then raise; end if;
  caught:=true;
 end;
 if not caught then raise exception 'unsafe capacity accepted'; end if;
 result:=moldatk_private.flutter_save_line_settings_v1(edit||'{"capacity":120}',0);
 if result->>'capacity' is distinct from '120'
 or not exists(select 1 from public.generator_lines where generator_id=g and id=lid and current_load_amperes=90 and zone='New Zone')
 or exists(select 1 from public.generator_invoices)
 or exists(select 1 from public.generator_payments) then raise exception 'edit failed'; end if;
 caught:=false;
 begin
  perform moldatk_private.flutter_save_line_settings_v1(edit||'{"requestId":"dddddddd-0000-4000-8000-dddddddddddd","capacity":150}',0);
 exception when others then
  if sqlerrm<>'line_changed' then raise; end if;
  caught:=true;
 end;
 if not caught then raise exception 'stale edit allowed'; end if;
 perform set_config('fixture.actor','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
 caught:=false;
 begin
  perform moldatk_private.flutter_save_line_settings_v1(command,0);
 exception when no_data_found then caught:=true;
 when insufficient_privilege then caught:=true;
 end;
 if not caught or has_function_privilege('authenticated','moldatk_private.flutter_save_line_settings_v1(jsonb,bigint)','EXECUTE') then
 raise exception 'authorization failure'; end if;
 raise notice 'PASS: line create, replay, duplicate name, capacity, stale edit, collector denied';
end;
$$;
rollback;
