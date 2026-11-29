begin;
do $$
declare p jsonb; v bigint; caught boolean;
begin
 p:=moldatk_private.flutter_paid_tariff_projection_v1(50000,40000,10000,60000);
 if p->>'proposedOutstanding' is distinct from '20000'
 or p->>'recordedPaid' is distinct from '40000'
 or p->>'chargeDifference' is distinct from '10000'
 or p->>'excessPaid' is distinct from '0' then raise exception 'increase mismatch'; end if;
 p:=moldatk_private.flutter_paid_tariff_projection_v1(50000,40000,10000,45000);
 if p->>'proposedOutstanding' is distinct from '5000' or p->>'requiresCreditPolicy' is distinct from 'false'
 then raise exception 'decrease mismatch'; end if;
 p:=moldatk_private.flutter_paid_tariff_projection_v1(50000,40000,10000,30000);
 if p->>'proposedOutstanding' is distinct from '0'
 or p->>'excessPaid' is distinct from '10000'
 or p->>'requiresCreditPolicy' is distinct from 'true'
 or p->>'writeEnabled' is distinct from 'false' then raise exception 'excess mismatch'; end if;
 foreach v in array array[0,30000,40000,50000,60000]::bigint[] loop
  p:=moldatk_private.flutter_paid_tariff_projection_v1(50000,40000,10000,v);
  if (p->>'recordedPaid')::bigint+(p->>'proposedOutstanding')::bigint-(p->>'excessPaid')::bigint<>v
  or p->>'recordedPaid' is distinct from '40000' then raise exception 'cash conservation failed'; end if;
 end loop;
 caught:=false;
 begin perform moldatk_private.flutter_paid_tariff_projection_v1(50000,40000,5000,30000);
 exception when others then if sqlerrm<>'unreconciled_paid_invoice' then raise; end if; caught:=true; end;
 if not caught then raise exception 'inconsistent ledger accepted'; end if;
 foreach v in array array[-1,1000000000001]::bigint[] loop
  caught:=false;
  begin perform moldatk_private.flutter_paid_tariff_projection_v1(50000,40000,10000,v);
  exception when others then if sqlerrm<>'unreconciled_paid_invoice' then raise; end if; caught:=true; end;
  if not caught then raise exception 'invalid charge accepted'; end if;
 end loop;
 foreach v in array array[-1,0,50001]::bigint[] loop
  caught:=false;
  begin perform moldatk_private.flutter_paid_tariff_projection_v1(50000,v,50000-v,30000);
  exception when others then if sqlerrm<>'unreconciled_paid_invoice' then raise; end if; caught:=true; end;
  if not caught then raise exception 'invalid paid amount accepted'; end if;
 end loop;
 caught:=false;
 begin perform moldatk_private.flutter_paid_tariff_projection_v1(50000,40000,10000,null);
 exception when others then if sqlerrm<>'unreconciled_paid_invoice' then raise; end if; caught:=true; end;
 if not caught then raise exception 'null amount accepted'; end if;
 if has_function_privilege('authenticated','moldatk_private.flutter_paid_tariff_projection_v1(bigint,bigint,bigint,bigint)','EXECUTE')
 or has_function_privilege('anon','moldatk_private.flutter_paid_tariff_projection_v1(bigint,bigint,bigint,bigint)','EXECUTE')
 or has_function_privilege('service_role','moldatk_private.flutter_paid_tariff_projection_v1(bigint,bigint,bigint,bigint)','EXECUTE')
 then raise exception 'private projection exposed'; end if;
 raise notice 'PASS: paid tariff arithmetic, cash conservation, invalid inputs, private boundary';
end;
$$;
rollback;
