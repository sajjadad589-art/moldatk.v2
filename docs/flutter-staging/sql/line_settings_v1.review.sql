-- REVIEW CANDIDATE: create or edit line metadata without financial mutations.
-- Rename and deletion are intentionally excluded pending dependency review.
begin;
create table moldatk_private.flutter_line_settings_requests(
 generator_id uuid not null references public.generators(id) on delete cascade,
 actor_id uuid not null, request_id uuid not null, epoch bigint not null,
 fingerprint text not null, receipt jsonb not null,
 primary key(generator_id,actor_id,request_id)
);
alter table moldatk_private.flutter_line_settings_requests enable row level security;
revoke all on moldatk_private.flutter_line_settings_requests from public,anon,authenticated,service_role;

create function moldatk_private.flutter_save_line_settings_v1(
 p_command jsonb,p_expected_epoch bigint
) returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); gid uuid; actor_name text; e bigint; a jsonb;
 rid uuid; digest text; mode text; lid text; label text; zone_name text; tech text;
 capacity integer; live_load bigint; ordinal integer; existing public.generator_lines%rowtype;
 prior moldatk_private.flutter_line_settings_requests%rowtype; result jsonb;
begin
 if actor is null then raise exception 'not_authorized' using errcode='42501'; end if;
 select p.generator_id,p.full_name into strict gid,actor_name from public.profiles p
 where p.id=actor and p.is_active and p.role='generator_admin' for share;
 if gid is null or public.is_generator_admin_for(gid) is distinct from true then
  raise exception 'not_authorized' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(gid::text,89144));
 select coalesce((select epoch from public.generator_sync_state where generator_id=gid),0) into e;
 if p_expected_epoch is distinct from e or
 (coalesce(nullif(current_setting('request.headers',true),''),'{}')::jsonb->>'x-moldatk-sync-epoch') is distinct from e::text
 then raise exception 'MOLDATK_STALE_SYNC_EPOCH'; end if;
 a:=public.get_my_subscription_access_state();
 if a->>'ok' is distinct from 'true' or a->>'accessActive' is distinct from 'true'
 or a#>>'{generator,id}' is distinct from gid::text then
  raise exception 'subscription_unavailable' using errcode='42501'; end if;
 if jsonb_typeof(p_command) is distinct from 'object'
 or coalesce(p_command->>'requestId','') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or coalesce(p_command->>'mode','') not in ('create','edit')
 or jsonb_typeof(p_command->'name') is distinct from 'string'
 or jsonb_typeof(p_command->'zone') is distinct from 'string'
 or jsonb_typeof(p_command->'technician') is distinct from 'string'
 or jsonb_typeof(p_command->'capacity') is distinct from 'number'
 or coalesce(p_command->>'capacity','') !~ '^[0-9]{1,6}$'
 or not (p_command ?& array['requestId','mode','lineId','name','zone','technician','capacity','expectedUpdatedAt'])
 or exists(select 1 from jsonb_object_keys(p_command) k(key)
 where key not in ('requestId','mode','lineId','name','zone','technician','capacity','expectedUpdatedAt'))
 then raise exception 'invalid_line_settings'; end if;
 rid:=(p_command->>'requestId')::uuid; mode:=p_command->>'mode';
 label:=trim(p_command->>'name'); zone_name:=trim(p_command->>'zone');
 tech:=trim(p_command->>'technician'); capacity:=(p_command->>'capacity')::integer;
 if label='' or length(label)>100 or length(zone_name)>200 or length(tech)>100 or capacity<=0 then
  raise exception 'invalid_line_metadata'; end if;
 if mode='create' then
  if p_command->'lineId' is distinct from 'null'::jsonb or p_command->'expectedUpdatedAt' is distinct from 'null'::jsonb then
   raise exception 'invalid_create_line'; end if;
  lid:='flutter-line-'||rid::text;
 else
  if jsonb_typeof(p_command->'lineId') is distinct from 'string'
  or jsonb_typeof(p_command->'expectedUpdatedAt') is distinct from 'string'
  or trim(p_command->>'lineId')='' then raise exception 'invalid_edit_line'; end if;
  lid:=p_command->>'lineId';
 end if;
 digest:=encode(sha256(convert_to(p_command::text,'UTF8')),'hex');
 select * into prior from moldatk_private.flutter_line_settings_requests
 where generator_id=gid and actor_id=actor and request_id=rid;
 if found then
  if prior.epoch<>e or prior.fingerprint<>digest or not exists(
   select 1 from public.generator_lines where generator_id=gid and id=lid
  ) then raise exception 'line_request_conflict'; end if;
  return prior.receipt||jsonb_build_object('replayed',true);
 end if;
 if mode='create' then
  if exists(select 1 from public.generator_lines where generator_id=gid and lower(trim(name))=lower(label)) then
   raise exception 'duplicate_line_name'; end if;
  select coalesce(max(sort_order),0)+1 into ordinal from public.generator_lines where generator_id=gid;
  insert into public.generator_lines(generator_id,id,name,zone,technician_name,
  max_capacity_amperes,subscribers_count,current_load_amperes,sort_order,updated_at)
  values(gid,lid,label,zone_name,tech,capacity,0,0,ordinal,clock_timestamp())
  returning * into existing;
 else
  select * into strict existing from public.generator_lines where generator_id=gid and id=lid for update;
  if existing.updated_at is distinct from (p_command->>'expectedUpdatedAt')::timestamptz then
   raise exception 'line_changed'; end if;
  if existing.name is distinct from label then raise exception 'line_rename_requires_review'; end if;
  select coalesce(sum(amperes),0) into live_load from public.generator_subscribers where generator_id=gid and line_id=lid;
  if capacity<greatest(live_load,coalesce(existing.current_load_amperes,0)) then
   raise exception 'capacity_below_existing_load'; end if;
  update public.generator_lines set zone=zone_name,technician_name=tech,
  max_capacity_amperes=capacity,updated_at=clock_timestamp()
  where generator_id=gid and id=lid returning * into existing;
 end if;
 insert into public.generator_audit_logs(id,generator_id,category,title,details,entity_id,entity_name,actor_name)
 values('flutter-line-settings-'||rid::text,gid,'update','إعداد الكابينة',
 'تعديل إداري دون تغيير الحسابات المالية',lid,label,actor_name);
 result:=jsonb_build_object('ok',true,'requestId',rid,'generatorId',gid,'lineId',lid,
 'name',existing.name,'zone',existing.zone,'technician',existing.technician_name,
 'capacity',existing.max_capacity_amperes,'updatedAt',existing.updated_at,'replayed',false);
 insert into moldatk_private.flutter_line_settings_requests values(gid,actor,rid,e,digest,result);
 return result;
end;
$$;
revoke all on function moldatk_private.flutter_save_line_settings_v1(jsonb,bigint)
 from public,anon,authenticated,service_role;
commit;
