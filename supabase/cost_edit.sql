-- Unit cost edits are stock entries with a cost (c) and the old cost (o).
-- Members without purchases and without reports never receive them, and cannot write them.
do $$ declare a text; b text; begin
 a:=pg_get_functiondef('public.kc_load()'::regprocedure);
 b:=replace(a,'    when e.t=''sale'' and l.sale<1','    when e.t=''adj'' and e.data?''c'' and l.buy<1 and l.rep<1 then e.data||''{"c":0,"o":0}''
    when e.t=''sale'' and l.sale<1');
 if a=b then raise exception 'kc_load not as expected'; end if; execute b;
 a:=pg_get_functiondef('public.kc_apply(uuid,bigint,jsonb)'::regprocedure);
 b:=replace(a,'     if not coalesce(ok,false) then','     if k=''adj'' and (coalesce(nd?''c'',false) or coalesce(od?''c'',false)) and greatest(public.kc_lv(p_store,''buy''),public.kc_lv(p_store,''rep''))<1 then ok:=false; end if;
     if not coalesce(ok,false) then');
 if a=b then raise exception 'kc_apply not as expected'; end if; execute b;
end $$;
