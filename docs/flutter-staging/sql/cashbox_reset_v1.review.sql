-- REVIEW CANDIDATE ONLY. Atomic, owner-scoped reset with a frozen observation.
begin;
create table moldatk_private.flutter_cashbox_reset_requests(
 generator_id uuid not null references public.generators(id) on delete cascade,
 actor_id uuid not null, request_id uuid not null, epoch bigint not null,
 fingerprint text not null, receipt jsonb not null,
 primary key(generator_id,actor_id,request_id),
 unique(generator_id,request_id)
);
alter table moldatk_private.flutter_cashbox_reset_requests enable row level security;
revoke all on moldatk_private.flutter_cashbox_reset_requests from public,anon,authenticated,service_role;

create function moldatk_private.flutter_cashbox_observation_v1(p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); gid uuid; e bigint; a jsonb;
 marker public.generator_cashbox_resets%rowtype;
 balance_now bigint; sequence_now bigint;
begin
 if actor is null then raise exception 'not_authorized' using errcode='42501'; end if;
 select generator_id into strict gid from public.profiles
 where id=actor and is_active and role='generator_admin' for share;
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
 perform pg_advisory_xact_lock(hashtextextended(gid::text,71632));
 select * into marker from public.generator_cashbox_resets where generator_id=gid
 order by reset_at desc,request_id desc limit 1;
 select coalesce(max(sequence),0) into sequence_now from public.generator_cashbox_entries where generator_id=gid;
 select greatest(coalesce(sum(amount),0),0) into balance_now from public.generator_cashbox_entries
 where generator_id=gid and (marker.request_id is null or
  (sequence>marker.baseline_sequence and occurred_at>marker.reset_at));
 return jsonb_build_object('ok',true,'generatorId',gid,'epoch',e,
 'balance',balance_now,'reset_id',marker.request_id,'reset_at',marker.reset_at,
 'lastSequence',sequence_now);
end;
$$;
revoke all on function moldatk_private.flutter_cashbox_observation_v1(bigint) from public,anon,authenticated,service_role;

create function moldatk_private.flutter_reset_cashbox_v1(p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare observation jsonb; actor uuid:=auth.uid(); gid uuid; rid uuid; digest text;
 previous moldatk_private.flutter_cashbox_reset_requests%rowtype;
 reset_time timestamptz; baseline bigint; result jsonb;
begin
 -- Observation obtains both locks in the same order as reversal and checks access.
 observation:=moldatk_private.flutter_cashbox_observation_v1(p_expected_epoch);
 gid:=(observation->>'generatorId')::uuid;
 if jsonb_typeof(p_command) is distinct from 'object'
 or coalesce(p_command->>'requestId','') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or not (p_command ?& array['requestId','expectedBalance','expectedResetId','expectedLastSequence'])
 or exists(select 1 from jsonb_object_keys(p_command) k(key) where key not in
 ('requestId','expectedBalance','expectedResetId','expectedLastSequence'))
 or jsonb_typeof(p_command->'expectedBalance') is distinct from 'number'
 or jsonb_typeof(p_command->'expectedLastSequence') is distinct from 'number'
 or coalesce(p_command->>'expectedBalance','') !~ '^[0-9]+$'
 or coalesce(p_command->>'expectedLastSequence','') !~ '^[0-9]+$'
 or jsonb_typeof(p_command->'expectedResetId') not in ('string','null')
 then raise exception 'invalid_cashbox_reset_command'; end if;
 rid:=(p_command->>'requestId')::uuid;
 digest:=encode(sha256(convert_to(p_command::text,'UTF8')),'hex');
 select * into previous from moldatk_private.flutter_cashbox_reset_requests
 where generator_id=gid and request_id=rid;
 if found then
  if previous.actor_id<>actor or previous.epoch<>p_expected_epoch or previous.fingerprint<>digest then
   raise exception 'cashbox_reset_request_conflict'; end if;
  return previous.receipt||jsonb_build_object('replayed',true);
 end if;
 if p_command->'expectedBalance' is distinct from observation->'balance'
 or p_command->'expectedResetId' is distinct from observation->'reset_id'
 or p_command->'expectedLastSequence' is distinct from observation->'lastSequence'
 then raise exception 'cashbox_changed'; end if;
 if (observation->>'balance')::bigint<=0 then raise exception 'cashbox_empty'; end if;
 baseline:=(observation->>'lastSequence')::bigint;
 reset_time:=clock_timestamp();
 -- A future-dated cash event would be excluded by timestamp semantics.
 if exists(select 1 from public.generator_cashbox_entries
 where generator_id=gid and occurred_at>reset_time) then
  raise exception 'cashbox_future_event_requires_review'; end if;
 insert into public.generator_cashbox_resets(generator_id,request_id,reset_at,baseline_sequence,reset_by)
 values(gid,rid,reset_time,baseline,actor);
 update public.generator_settings set wallet_reset_timestamp=reset_time where generator_id=gid;
 if not found then raise exception 'cashbox_settings_missing'; end if;
 result:=jsonb_build_object('ok',true,'generatorId',gid,'requestId',rid,
 'epoch',p_expected_epoch,'previousBalance',observation->'balance',
 'reset_id',rid,'reset_at',reset_time,'baselineSequence',baseline,
 'balance',0,'replayed',false);
 insert into moldatk_private.flutter_cashbox_reset_requests values(gid,actor,rid,p_expected_epoch,digest,result);
 return result;
end;
$$;
revoke all on function moldatk_private.flutter_reset_cashbox_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
