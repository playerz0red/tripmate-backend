begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(18);

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-4000-8000-000000000001', 'a@example.com', '{"display_name": "Анна"}'),
  ('bbbbbbbb-0000-4000-8000-000000000002', 'b@example.com', '{}');
insert into cities (id, name_ru, name_en, country_code, latitude, longitude, time_zone)
values ('c0000000-0000-4000-8000-000000000001', 'Тест', 'Test', 'IT', 41.9, 12.5, 'Europe/Rome');
insert into places (id, city_id, category, kind_ru, kind_en, name_ru, name_en, description_ru,
  description_en, address, latitude, longitude, rating, visit_min_minutes, visit_max_minutes, is_published)
select id, 'c0000000-0000-4000-8000-000000000001', 'food', 'Кафе', 'Cafe', name, name, '-', '-', '-',
  41.9, 12.5, 4.5, 30, 45, published
from (values ('d0000000-0000-4000-8000-000000000001'::uuid, 'Открытое', true),
             ('d0000000-0000-4000-8000-000000000002'::uuid, 'Черновик', false)) as v (id, name, published);

select is((select display_name from profiles where user_id = 'aaaaaaaa-0000-4000-8000-000000000001'),
  'Анна', 'профиль создан вместе с пользователем');

set local role anon;
select is((select count(*) from places where id::text like 'd0000000%'), 1::bigint, 'гость видит только опубликованное место');
select throws_ok('select * from trips', '42501', null, 'гость не читает поездки');
select throws_ok('delete from places', '42501', null, 'гость не меняет каталог');

set local role authenticated;
set local request.jwt.claims = '{"sub": "aaaaaaaa-0000-4000-8000-000000000001", "role": "authenticated"}';
create function pg_temp.save_trip(new_title text, edited timestamptz) returns text language sql as $$
  insert into public.trips (id, title, destination_name, country_code, latitude, longitude,
    time_zone, start_date, end_date, currency, edited_at)
  values ('e0000000-0000-4000-8000-000000000001', new_title, 'Рим', 'IT', 41.9, 12.5,
    'Europe/Rome', '2027-05-14', '2027-05-18', 'EUR', edited)
  on conflict (id) do update set title = excluded.title, edited_at = excluded.edited_at
  returning title
$$;
select is(pg_temp.save_trip('Первая', now() - interval '2 hours'), 'Первая', 'А создаёт поездку');
select is(pg_temp.save_trip('Первая', now() - interval '2 hours'), 'Первая', 'повтор запроса проходит');
select is((select count(*) from trips), 1::bigint, 'повтор не создаёт вторую поездку');
select is(pg_temp.save_trip('Новая', now() - interval '1 hour'), 'Новая', 'свежая правка сохраняется');
select is(pg_temp.save_trip('Старая', now() - interval '90 minutes'), 'Новая', 'запоздавшая правка возвращает версию сервера');
select throws_ok($$update trips set end_date = '2027-05-01', edited_at = now()$$, '23514', null, 'возвращение раньше вылета отклонено');
select throws_ok('delete from trips', '42501', null, 'физически удалить поездку нельзя');

set local request.jwt.claims = '{"sub": "bbbbbbbb-0000-4000-8000-000000000002", "role": "authenticated"}';
select is((select count(*) from trips), 0::bigint, 'Б не видит поездку А');
select throws_ok($$select pg_temp.save_trip('Взлом', now())$$, '42501', null, 'Б не может переписать поездку А');
select throws_ok($$insert into expenses (id, trip_id, title, category, amount, currency, exchange_rate,
    base_amount, spent_on, edited_at)
  values (gen_random_uuid(), 'e0000000-0000-4000-8000-000000000001', 'x', 'food', 1, 'EUR', 1, 1,
    '2027-05-14', now())$$, '23503', null, 'Б не может добавить трату в поездку А');
select is((select count(*) from profiles), 1::bigint, 'Б видит только свой профиль');

set local request.jwt.claims = '{"sub": "aaaaaaaa-0000-4000-8000-000000000001", "role": "authenticated"}';
update trips set deleted_at = '2000-01-01', edited_at = now();
select is((select count(*) from trips where deleted_at > now() - interval '1 minute'), 1::bigint,
  'удалённая поездка видна владельцу, время удаления ставит сервер');

reset role;
select private.purge_deleted();
select is((select count(*) from trips where id = 'e0000000-0000-4000-8000-000000000001'), 1::bigint, 'свежее удаление чистка не трогает');
delete from auth.users where id = 'aaaaaaaa-0000-4000-8000-000000000001';
select is((select count(*) from trips where id = 'e0000000-0000-4000-8000-000000000001'), 0::bigint, 'вместе с пользователем уходят его данные');

select * from finish();
rollback;
