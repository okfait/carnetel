-- Carnetel: baza de date (se ruleaza o singura data in Supabase > SQL Editor)
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.docs(
  col text not null, id text not null, data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(), primary key(col,id));
alter table public.docs enable row level security;
drop policy if exists "citire" on public.docs;
create policy "citire" on public.docs for select to anon, authenticated using (true);
revoke insert, update, delete, truncate on public.docs from anon, authenticated;
grant select on public.docs to anon, authenticated;

create table if not exists public.cfg(k text primary key, v text not null);
alter table public.cfg enable row level security;
revoke all on public.cfg from anon, authenticated;
create table if not exists public.pin_fails(ts timestamptz not null default now());
alter table public.pin_fails enable row level security;
revoke all on public.pin_fails from anon, authenticated;

create or replace function public._pin(p text) returns text language plpgsql security definer set search_path=public,extensions as $$
declare h text;
begin
  delete from pin_fails where ts < now() - interval '1 day';
  if (select count(*) from pin_fails where ts > now() - interval '15 minutes') >= 10 then return 'blocat'; end if;
  select v into h from cfg where k='pin';
  if h is null or p is null or crypt(p,h) <> h then insert into pin_fails default values; return 'pin'; end if;
  return 'ok';
end $$;
revoke execute on function public._pin(text) from public, anon, authenticated;

create or replace function public.has_pin() returns boolean language sql security definer set search_path=public as $$
  select exists(select 1 from cfg where k='pin') $$;

create or replace function public.admin_init_pin(n text) returns text language plpgsql security definer set search_path=public,extensions as $$
begin
  if exists(select 1 from cfg where k='pin') then return 'exista'; end if;
  if n is null or n !~ '^[0-9]{4,12}$' then return 'scurt'; end if;
  insert into cfg values('pin', crypt(n, gen_salt('bf'))); return 'ok';
end $$;

create or replace function public.admin_check(p text) returns text language plpgsql security definer set search_path=public as $$
begin return _pin(p); end $$;

create or replace function public.admin_set_pin(p text, n text) returns text language plpgsql security definer set search_path=public,extensions as $$
declare r text;
begin
  r := _pin(p); if r <> 'ok' then return r; end if;
  if n is null or n !~ '^[0-9]{4,12}$' then return 'scurt'; end if;
  update cfg set v = crypt(n, gen_salt('bf')) where k='pin'; return 'ok';
end $$;

create or replace function public.admin_put(p text, c text, i text, d jsonb) returns text language plpgsql security definer set search_path=public as $$
declare r text;
begin
  r := _pin(p); if r <> 'ok' then return r; end if;
  if c not in ('classes','subjects','students','grades','absences','conduct','purtare','orar','teme','mesaje','settings') then return 'col'; end if;
  if i is null or length(i) < 1 or length(i) > 80 then return 'id'; end if;
  insert into docs(col,id,data) values(c,i,d)
    on conflict (col,id) do update set data = excluded.data, updated_at = now();
  return 'ok';
end $$;

create or replace function public.admin_del(p text, c text, i text) returns text language plpgsql security definer set search_path=public as $$
declare r text;
begin
  r := _pin(p); if r <> 'ok' then return r; end if;
  delete from docs where col=c and id=i; return 'ok';
end $$;

-- elevul poate doar: bifa la teme si mesaje catre profesor
create or replace function public.elev_tema(t text, k text, v boolean) returns text language plpgsql security definer set search_path=public as $$
begin
  if not exists(select 1 from docs where col='students' and id=k) then return 'elev'; end if;
  update docs set data = jsonb_set(data, '{done}', coalesce(data->'done','{}'::jsonb) || jsonb_build_object(k, coalesce(v,false))), updated_at = now()
    where col='teme' and id=t;
  return 'ok';
end $$;

create or replace function public.elev_msg(i text, d jsonb) returns text language plpgsql security definer set search_path=public as $$
begin
  if i is null or length(i) < 1 or length(i) > 80 then return 'id'; end if;
  if exists(select 1 from docs where col='mesaje' and id=i) then return 'exista'; end if;
  if length(coalesce(d->>'text','')) < 1 or length(d->>'text') > 2000 or length(coalesce(d->>'from','')) > 80 then return 'text'; end if;
  if not exists(select 1 from docs where col='students' and id=d->>'studentId' and data->>'classId' = d->>'classId') then return 'elev'; end if;
  insert into docs(col,id,data) values('mesaje', i, jsonb_build_object(
    'classId', d->>'classId', 'studentId', d->>'studentId', 'from', d->>'from', 'text', d->>'text',
    'ts', (extract(epoch from now())*1000)::bigint));
  return 'ok';
end $$;

grant execute on function public.has_pin(), public.admin_init_pin(text), public.admin_check(text),
  public.admin_set_pin(text,text), public.admin_put(text,text,text,jsonb), public.admin_del(text,text,text),
  public.elev_tema(text,text,boolean), public.elev_msg(text,jsonb) to anon, authenticated;

do $$ begin
  alter publication supabase_realtime add table public.docs;
exception when duplicate_object then null; end $$;
