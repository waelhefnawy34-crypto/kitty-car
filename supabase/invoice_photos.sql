-- photographed purchase invoices: kept in kc_photos, listed in the purchase's own data as "docs"
create table if not exists public.kc_scans(id bigint generated always as identity primary key, store_id uuid not null references public.kc_stores(id) on delete cascade, by_user uuid, at timestamptz not null default now());
create index if not exists kc_scans_store on public.kc_scans(store_id,at desc);
alter table public.kc_scans enable row level security;
revoke all on public.kc_scans from anon, authenticated, service_role;
-- called before each paid reading: the caller must be allowed to add purchases, at most 100 readings a day
create or replace function public.kc_scan_start(p_store uuid) returns boolean language plpgsql security definer set search_path to '' as $$ begin
 if coalesce(public.kc_lv(p_store,'buy'),0)<2 then raise exception 'not allowed' using errcode='42501'; end if;
 perform 1 from public.kc_stores where id=p_store for update;
 if (select count(*) from public.kc_scans where store_id=p_store and at>now()-interval '1 day')>=100 then return false; end if;
 insert into public.kc_scans(store_id,by_user) values(p_store,auth.uid()); return true; end $$;
revoke all on function public.kc_scan_start(uuid) from public,anon,authenticated,service_role;
grant execute on function public.kc_scan_start(uuid) to authenticated;
do $$ declare a text; b text; begin
 a:=pg_get_functiondef('public.kc_photo_add(uuid,text,text)'::regprocedure);
 b:=replace(a,'public.kc_lv(p_store,''stock'')','public.kc_lv(p_store,''stock''),public.kc_lv(p_store,''buy'')');
 if a=b then raise exception 'kc_photo_add not as expected'; end if; execute b;
 -- the invoice photo shows supplier and prices: hidden together with them
 a:=pg_get_functiondef('public.kc_load()'::regprocedure);
 b:=replace(a,'(e.data-''who''-''ref''-''vat'')','(e.data-''who''-''ref''-''vat''-''docs'')');
 if a=b then raise exception 'kc_load not as expected'; end if; execute b;
end $$;
