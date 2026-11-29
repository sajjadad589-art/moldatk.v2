-- Disposable fixture only. Mathematical projection, never an adjustment write.
begin;
create function moldatk_private.flutter_paid_tariff_projection_v1(
 p_original bigint,p_paid bigint,p_remaining bigint,p_proposed bigint)
returns jsonb language plpgsql immutable security invoker set search_path='' as $$
declare outstanding bigint; excess bigint;
begin
 if current_database()<>'moldatk_fixture' then raise exception 'fixture_only'; end if;
 if p_original is null or p_paid is null or p_remaining is null or p_proposed is null
 or p_original not between 0 and 1000000000000
 or p_proposed not between 0 and 1000000000000
 or p_paid<=0 or p_paid>p_original
 or p_remaining<>p_original-p_paid then raise exception 'unreconciled_paid_invoice'; end if;
 outstanding:=greatest(p_proposed-p_paid,0);
 excess:=greatest(p_paid-p_proposed,0);
 return jsonb_build_object('originalCharge',p_original,'recordedPaid',p_paid,
 'originalOutstanding',p_remaining,'proposedCharge',p_proposed,
 'chargeDifference',p_proposed-p_original,'proposedOutstanding',outstanding,
 'excessPaid',excess,'requiresCreditPolicy',excess>0,'writeEnabled',false);
end;
$$;
revoke all on function moldatk_private.flutter_paid_tariff_projection_v1(bigint,bigint,bigint,bigint) from public,anon,authenticated,service_role;
commit;
