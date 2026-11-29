-- Disposable fixture only. Never install on hosted or production databases.
begin;
do $$ begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
end $$;
create function public.flutter_stage_preview_unpaid_active_tariff_v1(p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
 -- The per-subscriber plan is private; clients need only aggregate totals and fingerprint.
 return moldatk_private.flutter_preview_unpaid_active_tariff_v1(p_command,p_expected_epoch)-'plan';
exception when no_data_found then
 raise exception 'operation_not_authorized_or_unavailable' using errcode='42501';
end;
$$;
create function public.flutter_stage_edit_unpaid_active_tariff_v1(p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
 return moldatk_private.flutter_edit_unpaid_active_tariff_v1(p_command,p_expected_epoch);
exception when no_data_found then
 raise exception 'operation_not_authorized_or_unavailable' using errcode='42501';
end;
$$;
revoke all on function public.flutter_stage_preview_unpaid_active_tariff_v1(jsonb,bigint) from public,anon,authenticated,service_role;
revoke all on function public.flutter_stage_edit_unpaid_active_tariff_v1(jsonb,bigint) from public,anon,authenticated,service_role;
grant execute on function public.flutter_stage_preview_unpaid_active_tariff_v1(jsonb,bigint) to authenticated;
grant execute on function public.flutter_stage_edit_unpaid_active_tariff_v1(jsonb,bigint) to authenticated;
commit;
