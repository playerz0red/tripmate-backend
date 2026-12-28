alter default privileges for role postgres in schema public
  revoke all on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on functions from anon, authenticated, service_role;

create schema private;

create function private.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := clock_timestamp();
  return new;
end $$;

create table public.cities (
  id             uuid primary key default gen_random_uuid(),
  name_ru        text not null,
  name_en        text not null,
  country_code   char(2) not null check (country_code ~ '^[A-Z]{2}$'),
  latitude       double precision not null check (latitude between -90 and 90),
  longitude      double precision not null check (longitude between -180 and 180),
  time_zone      text not null,
  map_path       text,
  map_size_bytes bigint check (map_size_bytes > 0),
  map_sha256     text check (map_sha256 ~ '^[0-9a-f]{64}$'),
  map_version    int check (map_version > 0),
  updated_at     timestamptz not null default now(),
  check (num_nonnulls(map_path, map_size_bytes, map_sha256, map_version) in (0, 4))
);

create table public.places (
  id                uuid primary key default gen_random_uuid(),
  city_id           uuid not null references public.cities (id),
  category          text not null check (category in ('attraction', 'food', 'museum')),
  kind_ru           text not null,
  kind_en           text not null,
  name_ru           text not null,
  name_en           text not null,
  description_ru    text not null,
  description_en    text not null,
  address           text not null,
  latitude          double precision not null check (latitude between -90 and 90),
  longitude         double precision not null check (longitude between -180 and 180),
  rating            numeric(2,1) not null check (rating between 0 and 5),
  reviews_count     int not null default 0 check (reviews_count >= 0),
  ticket_price      numeric(14,3) check (ticket_price >= 0),
  ticket_currency   char(3) check (ticket_currency ~ '^[A-Z]{3}$'),
  visit_min_minutes int not null check (visit_min_minutes > 0),
  visit_max_minutes int not null,
  is_published      boolean not null default false,
  updated_at        timestamptz not null default now(),
  check (visit_max_minutes >= visit_min_minutes),
  check ((ticket_price is null) = (ticket_currency is null))
);
create index on public.places (city_id, category);

create table public.place_photos (
  id         uuid primary key default gen_random_uuid(),
  place_id   uuid not null,
  position   int not null check (position > 0),
  full_path  text not null,
  thumb_path text not null,
  width      int not null check (width > 0),
  height     int not null check (height > 0),
  author     text not null,
  license    text not null,
  source_url text not null,
  unique (place_id, position),
  constraint place_photos_place_id_fkey
    foreign key (place_id) references public.places (id) on delete cascade
);

create table public.place_hours (
  id        uuid primary key default gen_random_uuid(),
  place_id  uuid not null,
  weekday   int not null check (weekday between 1 and 7),
  opens_at  time not null,
  closes_at time not null,
  unique (place_id, weekday, opens_at),
  constraint place_hours_place_id_fkey
    foreign key (place_id) references public.places (id) on delete cascade
);

create trigger touch before update on public.cities
  for each row execute function private.touch_updated_at();
create trigger touch before update on public.places
  for each row execute function private.touch_updated_at();

revoke execute on all functions in schema private from public;

alter table public.cities       enable row level security;
alter table public.places       enable row level security;
alter table public.place_photos enable row level security;
alter table public.place_hours  enable row level security;

revoke all on public.cities, public.places, public.place_photos, public.place_hours
  from anon, authenticated;
grant select on public.cities, public.places, public.place_photos, public.place_hours
  to anon, authenticated;

create policy "everyone reads cities" on public.cities
  for select to anon, authenticated using (true);
create policy "everyone reads published places" on public.places
  for select to anon, authenticated using (is_published);
create policy "photos of published places" on public.place_photos
  for select to anon, authenticated
  using (exists (select 1 from public.places p where p.id = place_id));
create policy "hours of published places" on public.place_hours
  for select to anon, authenticated
  using (exists (select 1 from public.places p where p.id = place_id));

create extension if not exists pg_graphql;
comment on schema public is e'@graphql({"inflect_names": true, "introspection": true})';
comment on table public.cities       is e'@graphql({"name": "City"})';
comment on table public.places       is e'@graphql({"name": "Place"})';
comment on table public.place_photos is e'@graphql({"name": "PlacePhoto"})';
comment on table public.place_hours  is e'@graphql({"name": "PlaceHours"})';
comment on constraint place_photos_place_id_fkey on public.place_photos
  is e'@graphql({"foreign_name": "place", "local_name": "photos"})';
comment on constraint place_hours_place_id_fkey on public.place_hours
  is e'@graphql({"foreign_name": "place", "local_name": "hours"})';
