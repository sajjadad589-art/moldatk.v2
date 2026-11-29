-- Fixture only; installed after private edit candidate.
begin;
do $$ begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
end $$;
create function public.flutter_stage_edit_empty_active_tariff_v1(p_command jsonb,p_expected_epoch bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
 return moldatk_private.flutter_edit_empty_active_tariff_v1(p_command,p_expected_epoch);
exception when no_data_found then
 raise exception 'operation_not_authorized_or_unavailable' using errcode='42501';
end;
$$;
revoke all on function public.flutter_stage_edit_empty_active_tariff_v1(jsonb,bigint) from public,anon,authenticated,service_role;
grant execute on function public.flutter_stage_edit_empty_active_tariff_v1(jsonb,bigint) to authenticated;
commit;
