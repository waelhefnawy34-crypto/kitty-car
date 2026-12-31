-- settings (backups and users) become a permission, "set": 0 hidden, 3 full. The owner's own account stays out of reach
create or replace function public.kc_own(p_store uuid) returns void language plpgsql stable security definer set search_path to '' as $$ begin
 if not exists(select 1 from public.kc_members where store_id=p_store and user_id=auth.uid() and active and (role='owner' or coalesce((perms->>'set')::int,0)>=3)) then raise exception 'not allowed' using errcode='42501'; end if; end $$;
do $$ declare a text; b text; begin
 a:=pg_get_functiondef('public.kc_user_save(uuid,uuid,text,jsonb,boolean)'::regprocedure);
 b:=replace(replace(a,'''exp'',''rep'']','''exp'',''rep'',''set'']'),' select jsonb_object_agg(',' if p_user=auth.uid() then raise exception ''not yourself'' using errcode=''42501''; end if;
 select jsonb_object_agg(');
 if b not like '%''rep'',''set'']%' or b not like '%not yourself%' then raise exception 'kc_user_save not as expected'; end if; execute b;
 a:=pg_get_functiondef('public.kc_user_del(uuid,uuid)'::regprocedure);
 b:=replace(a,' delete from public.kc_members',' if p_user=auth.uid() then raise exception ''not yourself'' using errcode=''42501''; end if;
 delete from public.kc_members');
 if a=b then raise exception 'kc_user_del not as expected'; end if; execute b;
 a:=pg_get_functiondef('public.kc_users(uuid)'::regprocedure);
 b:=replace(a,'''role'',m.role,','''role'',m.role,''self'',m.user_id=auth.uid(),');
 if a=b then raise exception 'kc_users not as expected'; end if; execute b;
end $$;
-- everyone who already holds the full manager role gets it
update public.kc_members set perms=perms||'{"set":3}' where role='staff' and perms@>'{"sale":3,"prod":3,"stock":3,"asm":3,"buy":3,"exp":3,"rep":1}';
