-- SOLARPUNK COMMONS: competency character system
-- Run once in Supabase SQL Editor after the existing database/admin setup scripts.

alter table public.profiles
  add column if not exists competency_promoter integer not null default 0,
  add column if not exists competency_initiator integer not null default 0,
  add column if not exists competency_contributor integer not null default 0,
  add column if not exists competency_maker integer not null default 0,
  add column if not exists competency_teacher integer not null default 0,
  add column if not exists starter_points_allocated boolean not null default false;

create table if not exists public.competency_awards (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  competency text not null check (competency in ('promoter','initiator','contributor','maker','teacher')),
  points integer not null check (points > 0 and points <= 100),
  reason text not null check (length(trim(reason)) between 3 and 500),
  awarded_by uuid references auth.users(id) on delete set null,
  award_type text not null default 'admin' check (award_type in ('initial','admin')),
  created_at timestamptz not null default now()
);
create index if not exists competency_awards_profile_created_idx on public.competency_awards(profile_id, created_at desc);
alter table public.competency_awards enable row level security;
drop policy if exists "Competency awards are publicly readable" on public.competency_awards;
create policy "Competency awards are publicly readable" on public.competency_awards for select to anon, authenticated using (true);
-- No client insert/update/delete policies: all awards are written by trusted database functions.

-- Give existing members a balanced 10-point starting character once, so the
-- new system does not leave current Commons members at zero.
update public.profiles
set competency_promoter=2, competency_initiator=2, competency_contributor=2,
    competency_maker=2, competency_teacher=2, starter_points_allocated=true
where starter_points_allocated=false
  and competency_promoter=0 and competency_initiator=0 and competency_contributor=0
  and competency_maker=0 and competency_teacher=0;
insert into public.competency_awards(profile_id,competency,points,reason,award_type)
select p.id, v.competency, 2, 'Initial character allocation', 'initial'
from public.profiles p
cross join (values ('promoter'),('initiator'),('contributor'),('maker'),('teacher')) as v(competency)
where p.starter_points_allocated=true
  and not exists(select 1 from public.competency_awards a where a.profile_id=p.id and a.award_type='initial');

-- Prevent members from editing their own competency scores or admin status
-- through the otherwise-permitted profile update policy.
create or replace function public.protect_profile_system_fields()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is not null and not exists(select 1 from public.profiles where id=auth.uid() and is_admin=true) then
    new.competency_promoter := old.competency_promoter;
    new.competency_initiator := old.competency_initiator;
    new.competency_contributor := old.competency_contributor;
    new.competency_maker := old.competency_maker;
    new.competency_teacher := old.competency_teacher;
    new.starter_points_allocated := old.starter_points_allocated;
    new.is_admin := old.is_admin;
  end if;
  return new;
end; $$;
drop trigger if exists protect_profile_system_fields on public.profiles;
create trigger protect_profile_system_fields before update on public.profiles
for each row execute function public.protect_profile_system_fields();

-- Replace the signup trigger function so the initial character allocation is stored once.
create or replace function public.create_profile_for_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  vals integer[];
  keys text[] := array['promoter','initiator','contributor','maker','teacher'];
  i integer;
  total integer;
begin
  vals := array[
    greatest(0, least(10, coalesce((new.raw_user_meta_data->>'competency_promoter')::integer,2))),
    greatest(0, least(10, coalesce((new.raw_user_meta_data->>'competency_initiator')::integer,2))),
    greatest(0, least(10, coalesce((new.raw_user_meta_data->>'competency_contributor')::integer,2))),
    greatest(0, least(10, coalesce((new.raw_user_meta_data->>'competency_maker')::integer,2))),
    greatest(0, least(10, coalesce((new.raw_user_meta_data->>'competency_teacher')::integer,2)))
  ];
  select coalesce(sum(x),0) into total from unnest(vals) x;
  if total <> 10 then vals := array[2,2,2,2,2]; end if;

  insert into public.profiles(
    id,name,location,location_lat,location_lng,introduction,interests,contribution,
    competency_promoter,competency_initiator,competency_contributor,competency_maker,competency_teacher,starter_points_allocated
  ) values (
    new.id,
    nullif(new.raw_user_meta_data->>'name',''),
    nullif(new.raw_user_meta_data->>'location',''),
    nullif(new.raw_user_meta_data->>'location_lat','')::double precision,
    nullif(new.raw_user_meta_data->>'location_lng','')::double precision,
    nullif(new.raw_user_meta_data->>'introduction',''),
    coalesce(array(select jsonb_array_elements_text(coalesce(new.raw_user_meta_data->'interests','[]'::jsonb))),'{}'::text[]),
    nullif(new.raw_user_meta_data->>'contribution',''), vals[1],vals[2],vals[3],vals[4],vals[5],true
  ) on conflict(id) do nothing;

  if not exists(select 1 from public.competency_awards where profile_id=new.id and award_type='initial') then
    for i in 1..5 loop
      if vals[i] > 0 then
        insert into public.competency_awards(profile_id,competency,points,reason,award_type)
        values(new.id,keys[i],vals[i],'Initial character allocation','initial');
      end if;
    end loop;
  end if;
  return new;
end; $$;

-- Admin-only award function. SECURITY DEFINER allows a single controlled write path.
create or replace function public.award_competency_points(
  target_profile uuid, competency_key text, points_to_add integer, award_reason text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare new_award uuid;
begin
  if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and is_admin=true) then
    raise exception 'Administrator access required';
  end if;
  if competency_key not in ('promoter','initiator','contributor','maker','teacher') then raise exception 'Unknown competency'; end if;
  if points_to_add is null or points_to_add < 1 or points_to_add > 100 then raise exception 'Points must be between 1 and 100'; end if;
  if award_reason is null or length(trim(award_reason)) < 3 or length(trim(award_reason)) > 500 then raise exception 'Please provide a reason (3–500 characters)'; end if;
  if not exists(select 1 from public.profiles where id=target_profile) then raise exception 'Member not found'; end if;

  insert into public.competency_awards(profile_id,competency,points,reason,awarded_by,award_type)
  values(target_profile,competency_key,points_to_add,trim(award_reason),auth.uid(),'admin') returning id into new_award;

  update public.profiles set
    competency_promoter = competency_promoter + case when competency_key='promoter' then points_to_add else 0 end,
    competency_initiator = competency_initiator + case when competency_key='initiator' then points_to_add else 0 end,
    competency_contributor = competency_contributor + case when competency_key='contributor' then points_to_add else 0 end,
    competency_maker = competency_maker + case when competency_key='maker' then points_to_add else 0 end,
    competency_teacher = competency_teacher + case when competency_key='teacher' then points_to_add else 0 end
  where id=target_profile;
  return new_award;
end; $$;
revoke all on function public.award_competency_points(uuid,text,integer,text) from public;
grant execute on function public.award_competency_points(uuid,text,integer,text) to authenticated;
