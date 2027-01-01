-- Kitty Car: full database structure, as live on 2027-01-01. Run once on an empty Supabase project.
create table public.kc_stores(id uuid primary key default gen_random_uuid(), name text not null, rev bigint not null default 0, created_at timestamptz not null default now());
create table public.kc_members(store_id uuid not null references public.kc_stores(id) on delete cascade, user_id uuid not null references auth.users(id) on delete cascade, role text not null default 'owner' check(role in('owner','staff')), name text not null default '', perms jsonb not null default '{}', active boolean not null default true, added_at timestamptz not null default now(), primary key(store_id,user_id));
create table public.kc_items(store_id uuid not null references public.kc_stores(id) on delete cascade, id text not null, data jsonb not null, primary key(store_id,id));
create table public.kc_events(store_id uuid not null references public.kc_stores(id) on delete cascade, n bigint not null, t text not null check(t in('buy','asm','sale','exp','adj')), d date not null, data jsonb not null, created_by uuid, created_at timestamptz not null default now(), primary key(store_id,n));
create table public.kc_log(id bigint generated always as identity primary key, store_id uuid not null references public.kc_stores(id) on delete cascade, rev bigint not null, ops jsonb not null, by_user uuid, at timestamptz not null default now());
create table public.kc_photos(id uuid primary key default gen_random_uuid(), store_id uuid not null references public.kc_stores(id) on delete cascade, thumb text not null check(length(thumb)<60000 and thumb ~ '^data:image/jpeg;base64,[A-Za-z0-9+/=]+$'), full_img text not null check(length(full_img)<700000 and full_img ~ '^data:image/jpeg;base64,[A-Za-z0-9+/=]+$'), created_by uuid, created_at timestamptz not null default now());
create table public.kc_backups(id bigint generated always as identity primary key, store_id uuid not null references public.kc_stores(id) on delete cascade, at timestamptz not null default now(), kind text not null, by_user uuid, items jsonb not null, ev jsonb not null);
create table public.kc_scans(id bigint generated always as identity primary key, store_id uuid not null references public.kc_stores(id) on delete cascade, by_user uuid, at timestamptz not null default now());
create index kc_members_user on public.kc_members(user_id);
create index kc_log_store on public.kc_log(store_id,rev);
create index kc_photos_store on public.kc_photos(store_id);
create index kc_backups_store on public.kc_backups(store_id,at desc);
create index kc_scans_store on public.kc_scans(store_id,at desc);
alter table public.kc_stores enable row level security;
revoke all on public.kc_stores from public, anon, authenticated, service_role;
alter table public.kc_members enable row level security;
revoke all on public.kc_members from public, anon, authenticated, service_role;
alter table public.kc_items enable row level security;
revoke all on public.kc_items from public, anon, authenticated, service_role;
alter table public.kc_events enable row level security;
revoke all on public.kc_events from public, anon, authenticated, service_role;
alter table public.kc_log enable row level security;
revoke all on public.kc_log from public, anon, authenticated, service_role;
alter table public.kc_photos enable row level security;
revoke all on public.kc_photos from public, anon, authenticated, service_role;
alter table public.kc_backups enable row level security;
revoke all on public.kc_backups from public, anon, authenticated, service_role;
alter table public.kc_scans enable row level security;
revoke all on public.kc_scans from public, anon, authenticated, service_role;

-- the page reaches the data only through these functions
set check_function_bodies=off;

CREATE OR REPLACE FUNCTION public.kc_apply(p_store uuid, p_rev bigint, p_ops jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r bigint; o jsonb; nd jsonb; own boolean; od jsonb; ot text; nt text; lv int; ob uuid; oa timestamptz; k text; ok boolean; begin
 select role='owner' into own from public.kc_members where store_id=p_store and user_id=u and active;
 if u is null or own is null then raise exception 'not allowed' using errcode='42501'; end if;
 if jsonb_typeof(p_ops)<>'array' or jsonb_array_length(p_ops)>2000 then raise exception 'bad ops'; end if;
 select rev into r from public.kc_stores where id=p_store for update;
 if r<>p_rev then return jsonb_build_object('conflict',true,'rev',r); end if;
 if not exists(select 1 from public.kc_backups where store_id=p_store and kind='auto' and (at at time zone 'Asia/Riyadh')::date=(now() at time zone 'Asia/Riyadh')::date) then perform public.kc_snapshot(p_store,'auto'); end if;
 for o in select * from jsonb_array_elements(p_ops) loop
  nd:=case when jsonb_typeof(o->'data')='object' then o->'data' end; od:=null; ot:=null; ob:=null; oa:=null;
  if o->>'k'='item' then
   if not own then
    select data into od from public.kc_items where store_id=p_store and id=o->>'id';
    foreach k in array array_remove(array[od->>'kind',nd->>'kind'],null) loop
     lv:=public.kc_lv(p_store,case when k='set' then 'prod' else 'stock' end);
     ok:=lv>=(case when od is null then 2 else 3 end) or (od is null and k='part' and public.kc_lv(p_store,'prod')>=2)
      or (od is not null and nd is not null and od=(nd-'id'));
     -- undo of something just added
     if not ok and nd is null and lv>=2 and exists(select 1 from (select by_user,at,ops from public.kc_log where store_id=p_store and by_user=u and at>now()-interval '10 minutes') g, jsonb_array_elements(g.ops) q where q->>'k'='item' and q->>'id'=o->>'id') and not exists(select 1 from public.kc_log g, jsonb_array_elements(g.ops) q where g.store_id=p_store and g.at<=now()-interval '10 minutes' and q->>'k'='item' and q->>'id'=o->>'id') then ok:=(select count(*)=0 from public.kc_events e where e.store_id=p_store and e.data::text like '%"'||(o->>'id')||'"%'); end if;
     if not ok then raise exception 'no permission' using errcode='42501'; end if;
    end loop;
   end if;
   if nd is not null then insert into public.kc_items values(p_store,o->>'id',nd-'id') on conflict(store_id,id) do update set data=excluded.data;
   else delete from public.kc_items where store_id=p_store and id=o->>'id'; end if;
  elsif o->>'k'='ev' then
   nt:=nd->>'t';
   if nd is not null and coalesce(nt,'') not in('sale','buy','asm','exp','adj') then raise exception 'bad op'; end if;
   if not own then
    select t,data,created_by,created_at into ot,od,ob,oa from public.kc_events where store_id=p_store and n=(o->>'n')::bigint;
    foreach k in array array_remove(array[ot,nt],null) loop
     lv:=public.kc_lv(p_store,case k when 'adj' then 'stock' else k end);
     ok:=lv>=(case when ot is null then 2 else 3 end)
      or (nd is null and lv>=2 and ob=u and oa>now()-interval '10 minutes')
      or (ot is null and k='buy' and nd->>'who'='رصيد افتتاحي' and public.kc_lv(p_store,'stock')>=2)
      or (ot='buy' and nd is null and od->>'who'='رصيد افتتاحي' and ob=u and oa>now()-interval '10 minutes')
      -- collecting a credit sale
      or (ot='sale' and nt='sale' and lv>=2 and od->>'pay'='credit' and not od?'pd' and (nd-'n'-'t'-'d'-'pd')=od and (nd->>'d')::date=(select d from public.kc_events where store_id=p_store and n=(o->>'n')::bigint));
     if k='adj' and (coalesce(nd?'c',false) or coalesce(od?'c',false)) and greatest(public.kc_lv(p_store,'buy'),public.kc_lv(p_store,'rep'))<1 then ok:=false; end if;
     if not coalesce(ok,false) then raise exception 'no permission' using errcode='42501'; end if;
    end loop;
   end if;
   if nd is not null then insert into public.kc_events(store_id,n,t,d,data,created_by) values(p_store,(o->>'n')::bigint,nt,(nd->>'d')::date,nd-'n'-'t'-'d',u) on conflict(store_id,n) do update set t=excluded.t,d=excluded.d,data=excluded.data;
   else delete from public.kc_events where store_id=p_store and n=(o->>'n')::bigint; end if;
  else raise exception 'bad op'; end if;
 end loop;
 update public.kc_stores set rev=r+1 where id=p_store;
 insert into public.kc_log(store_id,rev,ops,by_user) values(p_store,r+1,p_ops,u);
 return jsonb_build_object('rev',r+1); end $function$;
revoke all on function public.kc_apply(uuid,bigint,jsonb) from public, anon, authenticated, service_role;
grant execute on function public.kc_apply(uuid,bigint,jsonb) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_backup_add(p_store uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin perform public.kc_own(p_store); return public.kc_snapshot(p_store,'manual'); end $function$;
revoke all on function public.kc_backup_add(uuid) from public, anon, authenticated, service_role;
grant execute on function public.kc_backup_add(uuid) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_backup_get(p_store uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin perform public.kc_own(p_store);
 return (select jsonb_build_object('at',at,'items',items,'ev',ev) from public.kc_backups where store_id=p_store and id=p_id); end $function$;
revoke all on function public.kc_backup_get(uuid,bigint) from public, anon, authenticated, service_role;
grant execute on function public.kc_backup_get(uuid,bigint) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_backup_list(p_store uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin perform public.kc_own(p_store);
 return coalesce((select jsonb_agg(jsonb_build_object('id',b.id,'at',b.at,'kind',b.kind,'items',jsonb_array_length(b.items),'ev',jsonb_array_length(b.ev)) order by b.id desc) from public.kc_backups b where b.store_id=p_store),'[]'); end $function$;
revoke all on function public.kc_backup_list(uuid) from public, anon, authenticated, service_role;
grant execute on function public.kc_backup_list(uuid) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_load()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 with me as (select m.*,s.rev,s.name as store_name from public.kc_members m join public.kc_stores s on s.id=m.store_id where m.user_id=(select auth.uid()) and m.active order by s.created_at limit 1),
 l as (select me.*,public.kc_lv(store_id,'sale') sale,public.kc_lv(store_id,'buy') buy,public.kc_lv(store_id,'exp') exp,public.kc_lv(store_id,'rep') rep from me)
 select jsonb_build_object('store',l.store_id,'rev',l.rev,'role',l.role,'perms',l.perms,'me',l.name,
  'top',coalesce((select max(n) from public.kc_events e where e.store_id=l.store_id),0),
  'items',coalesce((select jsonb_agg(i.data||jsonb_build_object('id',i.id) order by i.data->>'name') from public.kc_items i where i.store_id=l.store_id),'[]'),
  'ev',coalesce((select jsonb_agg((case
    when e.t='buy' and l.buy<1 and l.rep<1 then (e.data-'who'-'ref'-'vat'-'docs')||jsonb_build_object('ship',0,'lines',(select jsonb_agg(x||'{"p":0}') from jsonb_array_elements(e.data->'lines') x))
    when e.t='adj' and e.data?'c' and l.buy<1 and l.rep<1 then e.data||'{"c":0,"o":0}'
    when e.t='sale' and l.sale<1 and l.rep<1 then (e.data-'who'-'pay'-'pd')||jsonb_build_object('disc',0,'lines',(select jsonb_agg(x||'{"p":0}') from jsonb_array_elements(e.data->'lines') x))
    else e.data end)||jsonb_build_object('n',e.n,'t',e.t,'d',e.d) order by e.d,e.n)
   from public.kc_events e where e.store_id=l.store_id and (e.t<>'exp' or l.exp>0 or l.rep>0)),'[]')) from l $function$;
revoke all on function public.kc_load() from public, anon, authenticated, service_role;
grant execute on function public.kc_load() to authenticated;

CREATE OR REPLACE FUNCTION public.kc_lv(p_store uuid, p_sec text)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select case when role='owner' then 3 else coalesce((perms->>p_sec)::int,0) end from public.kc_members where store_id=p_store and user_id=auth.uid() and active $function$;
revoke all on function public.kc_lv(uuid,text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.kc_own(p_store uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin
 if not exists(select 1 from public.kc_members where store_id=p_store and user_id=auth.uid() and active and (role='owner' or coalesce((perms->>'set')::int,0)>=3)) then raise exception 'not allowed' using errcode='42501'; end if; end $function$;
revoke all on function public.kc_own(uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.kc_photo_add(p_store uuid, p_thumb text, p_full text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare v uuid; begin
 if coalesce(greatest(public.kc_lv(p_store,'prod'),public.kc_lv(p_store,'stock'),public.kc_lv(p_store,'buy')),0)<2 then raise exception 'not allowed' using errcode='42501'; end if;
 if (select count(*) from public.kc_photos where store_id=p_store)>=1000 then raise exception 'too many photos'; end if;
 insert into public.kc_photos(store_id,thumb,full_img,created_by) values(p_store,p_thumb,p_full,auth.uid()) returning id into v; return v; end $function$;
revoke all on function public.kc_photo_add(uuid,text,text) from public, anon, authenticated, service_role;
grant execute on function public.kc_photo_add(uuid,text,text) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_photo_full(p_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select p.full_img from public.kc_photos p where p.id=p_id and exists(select 1 from public.kc_members m where m.store_id=p.store_id and m.user_id=(select auth.uid()) and m.active) $function$;
revoke all on function public.kc_photo_full(uuid) from public, anon, authenticated, service_role;
grant execute on function public.kc_photo_full(uuid) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_photo_put(p_store uuid, p_id uuid, p_thumb text, p_full text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin perform public.kc_own(p_store);
 if p_thumb !~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$' or p_full !~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$' or length(p_full)>2000000 then raise exception 'bad photo'; end if;
 if (select count(*) from public.kc_photos where store_id=p_store)>=1000 then raise exception 'too many photos'; end if;
 insert into public.kc_photos(id,store_id,thumb,full_img,created_by) values(p_id,p_store,p_thumb,p_full,auth.uid()) on conflict(id) do nothing; end $function$;
revoke all on function public.kc_photo_put(uuid,uuid,text,text) from public, anon, authenticated, service_role;
grant execute on function public.kc_photo_put(uuid,uuid,text,text) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_photos_get(p_ids uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_object_agg(p.id,p.thumb),'{}') from public.kc_photos p where p.id=any(p_ids) and exists(select 1 from public.kc_members m where m.store_id=p.store_id and m.user_id=(select auth.uid()) and m.active) $function$;
revoke all on function public.kc_photos_get(uuid[]) from public, anon, authenticated, service_role;
grant execute on function public.kc_photos_get(uuid[]) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_restore(p_store uuid, p_rev bigint, p_items jsonb, p_ev jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare r bigint; begin perform public.kc_own(p_store);
 if jsonb_typeof(p_items)<>'array' or jsonb_typeof(p_ev)<>'array' or jsonb_array_length(p_items)=0
  or exists(select 1 from jsonb_array_elements(p_items) i where coalesce(i->>'id','')='' or coalesce(i->>'name','')='' or coalesce(i->>'kind','') not in('buy','part','set'))
  or exists(select 1 from jsonb_array_elements(p_ev) e where coalesce(e->>'t','') not in('sale','buy','asm','exp','adj') or coalesce(e->>'n','') !~ '^\d+$' or coalesce(e->>'d','') !~ '^\d{4}-\d\d-\d\d$') then raise exception 'bad backup'; end if;
 select rev into r from public.kc_stores where id=p_store for update;
 if r<>p_rev then return jsonb_build_object('conflict',true,'rev',r); end if;
 perform public.kc_snapshot(p_store,'before');
 delete from public.kc_items where store_id=p_store and id not in(select i->>'id' from jsonb_array_elements(p_items) i);
 insert into public.kc_items select p_store,i->>'id',i-'id' from jsonb_array_elements(p_items) i on conflict(store_id,id) do update set data=excluded.data;
 delete from public.kc_events where store_id=p_store and n not in(select (e->>'n')::bigint from jsonb_array_elements(p_ev) e);
 insert into public.kc_events(store_id,n,t,d,data,created_by) select p_store,(e->>'n')::bigint,e->>'t',(e->>'d')::date,e-'n'-'t'-'d',auth.uid() from jsonb_array_elements(p_ev) e on conflict(store_id,n) do update set t=excluded.t,d=excluded.d,data=excluded.data;
 update public.kc_stores set rev=r+1 where id=p_store;
 insert into public.kc_log(store_id,rev,ops,by_user) values(p_store,r+1,'[{"k":"restore"}]',auth.uid());
 return jsonb_build_object('rev',r+1); end $function$;
revoke all on function public.kc_restore(uuid,bigint,jsonb,jsonb) from public, anon, authenticated, service_role;
grant execute on function public.kc_restore(uuid,bigint,jsonb,jsonb) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_rev()
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select s.rev from public.kc_members m join public.kc_stores s on s.id=m.store_id where m.user_id=(select auth.uid()) and m.active order by s.created_at limit 1 $function$;
revoke all on function public.kc_rev() from public, anon, authenticated, service_role;
grant execute on function public.kc_rev() to authenticated;

CREATE OR REPLACE FUNCTION public.kc_scan_start(p_store uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin
 if coalesce(public.kc_lv(p_store,'buy'),0)<2 then raise exception 'not allowed' using errcode='42501'; end if;
 perform 1 from public.kc_stores where id=p_store for update;
 if (select count(*) from public.kc_scans where store_id=p_store and at>now()-interval '1 day')>=100 then return false; end if;
 insert into public.kc_scans(store_id,by_user) values(p_store,auth.uid()); return true; end $function$;
revoke all on function public.kc_scan_start(uuid) from public, anon, authenticated, service_role;
grant execute on function public.kc_scan_start(uuid) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_snapshot(p_store uuid, p_kind text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare v bigint; begin
 insert into public.kc_backups(store_id,kind,by_user,items,ev) select p_store,p_kind,auth.uid(),
  coalesce((select jsonb_agg(data||jsonb_build_object('id',id) order by id) from public.kc_items where store_id=p_store),'[]'),
  coalesce((select jsonb_agg(data||jsonb_build_object('n',n,'t',t,'d',d) order by n) from public.kc_events where store_id=p_store),'[]') returning id into v;
 delete from public.kc_backups where store_id=p_store and kind=p_kind and id not in(select id from public.kc_backups where store_id=p_store and kind=p_kind order by id desc limit 30);
 return v; end $function$;
revoke all on function public.kc_snapshot(uuid,text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.kc_uid(p_email text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select id from auth.users where lower(email)=lower(p_email) limit 1 $function$;
revoke all on function public.kc_uid(text) from public, anon, authenticated, service_role;
grant execute on function public.kc_uid(text) to service_role;

CREATE OR REPLACE FUNCTION public.kc_user_del(p_store uuid, p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin perform public.kc_own(p_store);
 if p_user=auth.uid() then raise exception 'not yourself' using errcode='42501'; end if;
 delete from public.kc_members where store_id=p_store and user_id=p_user and role<>'owner';
 update public.kc_stores set rev=rev+1 where id=p_store; end $function$;
revoke all on function public.kc_user_del(uuid,uuid) from public, anon, authenticated, service_role;
grant execute on function public.kc_user_del(uuid,uuid) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_user_save(p_store uuid, p_user uuid, p_name text, p_perms jsonb, p_active boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare c jsonb; begin perform public.kc_own(p_store);
 if exists(select 1 from public.kc_members where store_id=p_store and user_id=p_user and role='owner') then raise exception 'owner is fixed' using errcode='42501'; end if;
 if p_user=auth.uid() then raise exception 'not yourself' using errcode='42501'; end if;
 select jsonb_object_agg(s,least(3,greatest(0,coalesce((p_perms->>s)::int,0)))) into c from unnest(array['sale','prod','stock','asm','buy','exp','rep','set']) s;
 insert into public.kc_members(store_id,user_id,role,name,perms,active) values(p_store,p_user,'staff',left(p_name,80),c,p_active) on conflict(store_id,user_id) do update set name=excluded.name,perms=excluded.perms,active=excluded.active;
 update public.kc_stores set rev=rev+1 where id=p_store; end $function$;
revoke all on function public.kc_user_save(uuid,uuid,text,jsonb,boolean) from public, anon, authenticated, service_role;
grant execute on function public.kc_user_save(uuid,uuid,text,jsonb,boolean) to authenticated;

CREATE OR REPLACE FUNCTION public.kc_users(p_store uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin perform public.kc_own(p_store);
 return (select jsonb_agg(jsonb_build_object('id',m.user_id,'email',u.email,'name',m.name,'role',m.role,'self',m.user_id=auth.uid(),'perms',m.perms,'active',m.active,'seen',u.last_sign_in_at,'made',coalesce(u.raw_app_meta_data->>'kc_store','')=p_store::text) order by m.role<>'owner',m.added_at) from public.kc_members m join auth.users u on u.id=m.user_id where m.store_id=p_store); end $function$;
revoke all on function public.kc_users(uuid) from public, anon, authenticated, service_role;
grant execute on function public.kc_users(uuid) to authenticated;

