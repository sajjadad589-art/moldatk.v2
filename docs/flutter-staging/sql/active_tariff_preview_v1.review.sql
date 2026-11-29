-- Disposable fixture only. Read-only active tariff edit preview.
begin;
create function moldatk_private.flutter_preview_active_tariff_v1(
 p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor uuid:=auth.uid(); gid uuid; e bigint; a jsonb;
 active public.generator_monthly_tariffs%rowtype;
 t jsonb; old_price jsonb; proposed jsonb; expected jsonb; rates jsonb:='{}';
 tier_id text; tier_type text; ids text[]:='{}'; types text[]:='{}';
 rate bigint; fee bigint; n bigint; current_invoices bigint; current_accounts bigint;
 paid bigint; unpaid bigint; fingerprint text;
begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
 if actor is null then raise exception 'not_authorized' using errcode='42501'; end if;
 select p.generator_id into strict gid from public.profiles p
 where p.id=actor and p.is_active and p.role='generator_admin' for share;
 if gid is null or public.is_generator_admin_for(gid) is distinct from true
 then raise exception 'not_authorized' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(gid::text,89144));
 select coalesce((select epoch from public.generator_sync_state where generator_id=gid),0) into e;
 if p_expected_epoch is distinct from e or
 (coalesce(nullif(current_setting('request.headers',true),''),'{}')::jsonb->>'x-moldatk-sync-epoch') is distinct from e::text
 then raise exception 'MOLDATK_STALE_SYNC_EPOCH'; end if;
 a:=public.get_my_subscription_access_state();
 if a->>'ok' is distinct from 'true' or a->>'accessActive' is distinct from 'true'
 or a#>>'{generator,id}' is distinct from gid::text
 then raise exception 'subscription_unavailable' using errcode='42501'; end if;
 if jsonb_typeof(p_command) is distinct from 'object'
 or not (p_command ?& array['expectedActiveMonth','expectedPrices','prices'])
 or exists(select 1 from jsonb_object_keys(p_command) k(key)
 where key not in ('expectedActiveMonth','expectedPrices','prices'))
 or jsonb_typeof(p_command->'prices') is distinct from 'object'
 or jsonb_typeof(p_command->'expectedPrices') is distinct from 'object'
 or coalesce(p_command->>'expectedActiveMonth','') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
 then raise exception 'invalid_active_tariff_command'; end if;
 select * into strict active from public.generator_monthly_tariffs
 where generator_id=gid and is_current_active for share;
 if active.id is distinct from p_command->>'expectedActiveMonth'
 then raise exception 'stale_tariff'; end if;
 if jsonb_typeof(active.tiers) is distinct from 'array'
 or jsonb_array_length(active.tiers) not between 1 and 50
 then raise exception 'invalid_active_tiers'; end if;
 for t in select value from jsonb_array_elements(active.tiers) loop
  tier_id:=t->>'id'; tier_type:=t->>'type';
  if coalesce(tier_id,'')='' or length(tier_id)>200 or tier_id=any(ids)
  or coalesce(tier_type,'') not in ('normal','commercial','golden','free','custom')
  or tier_type=any(types) then raise exception 'ambiguous_active_tiers'; end if;
  ids:=array_append(ids,tier_id); types:=array_append(types,tier_type);
  old_price:=jsonb_build_object('pricePerAmpere',t->'pricePerAmpere','fixedFee',t->'fixedFee');
  expected:=p_command->'expectedPrices'->tier_id;
  if expected is distinct from old_price then raise exception 'stale_tariff_price'; end if;
  proposed:=p_command->'prices'->tier_id;
  if jsonb_typeof(proposed) is distinct from 'object'
  or not (proposed ?& array['pricePerAmpere','fixedFee'])
  or exists(select 1 from jsonb_object_keys(proposed) k(key)
   where key not in ('pricePerAmpere','fixedFee'))
  or jsonb_typeof(proposed->'pricePerAmpere') is distinct from 'number'
  or jsonb_typeof(proposed->'fixedFee') is distinct from 'number'
  or coalesce(proposed->>'pricePerAmpere','') !~ '^[0-9]{1,9}$'
  or coalesce(proposed->>'fixedFee','') !~ '^[0-9]{1,9}$'
  then raise exception 'invalid_tier_price'; end if;
  rate:=(proposed->>'pricePerAmpere')::bigint; fee:=(proposed->>'fixedFee')::bigint;
  if (tier_type='free' and (rate<>0 or fee<>0)) or (tier_type<>'free' and rate<=0)
  then raise exception 'invalid_tier_price'; end if;
  rates:=rates||jsonb_build_object(tier_id,proposed);
 end loop;
 if exists(select 1 from jsonb_object_keys(p_command->'expectedPrices') k(key) where not (key=any(ids)))
 or rates is distinct from p_command->'prices' then raise exception 'unknown_tier_price'; end if;
 if rates=p_command->'expectedPrices' then raise exception 'no_tariff_change'; end if;
 -- No repricing policy is applied by this endpoint. Count impacted records only.
 select count(*) into n from public.generator_subscribers where generator_id=gid;
 select count(*),coalesce(sum(paid_amount),0),coalesce(sum(remaining_amount),0)
 into current_invoices,paid,unpaid from public.generator_invoices
 where generator_id=gid and month_id=active.id and status<>'cancelled';
 select count(*) into current_accounts from public.generator_monthly_accounts
 where generator_id=gid and month_id=active.id;
 fingerprint:=encode(sha256(convert_to(jsonb_build_array(to_jsonb(active),p_command,e)::text,'UTF8')),'hex');
 return jsonb_build_object('ok',true,'previewOnly',true,'generatorId',gid,'epoch',e,
 'activeMonth',active.id,'expectedPrices',p_command->'expectedPrices','prices',rates,
 'subscribers',n,'currentInvoices',current_invoices,'currentAccounts',current_accounts,
 'currentPaid',paid,'currentOutstanding',unpaid,'tariffFingerprint',fingerprint,
 'financialReviewRequired',n>0 or current_invoices>0 or current_accounts>0,
 'writeEnabled',false);
end;
$$;
revoke all on function moldatk_private.flutter_preview_active_tariff_v1(jsonb,bigint) from public,anon,authenticated,service_role;
commit;
