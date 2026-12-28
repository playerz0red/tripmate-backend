create table public.profiles (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '',
  avatar_path  text,
  currency     char(3) not null default 'EUR' check (currency ~ '^[A-Z]{3}$'),
  edited_at    timestamptz not null,
  updated_at   timestamptz not null default now()
);

create table public.trips (
  id               uuid primary key,
  user_id          uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title            text not null check (title <> ''),
  destination_name text not null,
  country_code     char(2) not null check (country_code ~ '^[A-Z]{2}$'),
  latitude         double precision not null check (latitude between -90 and 90),
  longitude        double precision not null check (longitude between -180 and 180),
  time_zone        text not null,
  city_id          uuid references public.cities (id),
  start_date       date not null,
  end_date         date not null,
  budget_amount    numeric(14,3) not null default 0 check (budget_amount >= 0),
  currency         char(3) not null check (currency ~ '^[A-Z]{3}$'),
  cover_path       text,
  edited_at        timestamptz not null,
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz,
  check (end_date >= start_date),
  unique (id, user_id)
);

create table public.itinerary_items (
  id               uuid primary key,
  user_id          uuid not null default auth.uid() references auth.users (id) on delete cascade,
  trip_id          uuid not null,
  place_id         uuid not null references public.places (id),
  day              date not null,
  start_time       time not null,
  duration_minutes int not null check (duration_minutes > 0),
  position         double precision not null,
  edited_at        timestamptz not null,
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz,
  foreign key (trip_id, user_id) references public.trips (id, user_id) on delete cascade
);

create table public.expenses (
  id            uuid primary key,
  user_id       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  trip_id       uuid not null,
  title         text not null,
  category      text not null check (category in
    ('accommodation', 'food', 'transport', 'activities', 'shopping', 'other')),
  amount        numeric(14,3) not null check (amount > 0),
  currency      char(3) not null check (currency ~ '^[A-Z]{3}$'),
  exchange_rate numeric(18,8) not null check (exchange_rate > 0),
  base_amount   numeric(14,3) not null check (base_amount >= 0),
  spent_on      date not null,
  receipt_path  text,
  edited_at     timestamptz not null,
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz,
  foreign key (trip_id, user_id) references public.trips (id, user_id) on delete cascade
);

create table public.collections (
  id         uuid primary key,
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title      text not null check (title <> ''),
  edited_at  timestamptz not null,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (id, user_id)
);

create table public.saved_places (
  user_id       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  place_id      uuid not null references public.places (id),
  collection_id uuid,
  edited_at     timestamptz not null,
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz,
  primary key (user_id, place_id),
  foreign key (collection_id, user_id) references public.collections (id, user_id)
    on delete set null (collection_id)
);

create index on public.itinerary_items (trip_id, user_id);
create index on public.itinerary_items (place_id);
create index on public.expenses (trip_id, user_id);
create index on public.saved_places (place_id);
create index on public.saved_places (collection_id, user_id);
create index on public.trips (city_id);

create function private.apply_sync_rules() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.edited_at := least(new.edited_at, now());

  if tg_op = 'INSERT' then
    new.user_id := coalesce(auth.uid(), new.user_id);
  else
    if new.edited_at <= old.edited_at and pg_trigger_depth() = 1 then
      return old;
    end if;
    new.user_id := old.user_id;
  end if;

  new.updated_at := clock_timestamp();
  return new;
end $$;

create function private.stamp_deleted_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.deleted_at is not null then
    if tg_op = 'UPDATE' and old.deleted_at is not null then
      new.deleted_at := old.deleted_at;
    else
      new.deleted_at := now();
    end if;
  end if;
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['profiles', 'trips', 'itinerary_items',
                           'expenses', 'collections', 'saved_places'] loop
    execute format('create index on public.%I (user_id, updated_at)', t);
    execute format('create trigger a_sync before insert or update on public.%I
      for each row execute function private.apply_sync_rules()', t);
    if t <> 'profiles' then
      execute format('create trigger b_deleted before insert or update on public.%I
        for each row execute function private.stamp_deleted_at()', t);
    end if;

    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format('create policy "owner reads" on public.%I
      for select to authenticated using ((select auth.uid()) = user_id)', t);
    execute format('create policy "owner creates" on public.%I
      for insert to authenticated with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "owner changes" on public.%I
      for update to authenticated using ((select auth.uid()) = user_id)
      with check ((select auth.uid()) = user_id)', t);
  end loop;
end $$;

create function private.create_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (user_id, display_name, edited_at)
  values (new.id, left(coalesce(new.raw_user_meta_data ->> 'display_name', ''), 100), 'epoch');
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.create_profile();

revoke execute on all functions in schema private from public;
