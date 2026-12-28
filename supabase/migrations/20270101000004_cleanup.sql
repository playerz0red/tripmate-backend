create extension if not exists pg_cron with schema pg_catalog;
grant usage on schema cron to postgres;
grant all privileges on all tables in schema cron to postgres;

create function private.purge_deleted() returns void
language sql set search_path = '' as $$
  delete from public.trips           where deleted_at < now() - interval '30 days';
  delete from public.itinerary_items where deleted_at < now() - interval '30 days';
  delete from public.expenses        where deleted_at < now() - interval '30 days';
  delete from public.saved_places    where deleted_at < now() - interval '30 days';
  delete from public.collections     where deleted_at < now() - interval '30 days';
$$;
revoke execute on all functions in schema private from public;

select cron.schedule('purge-deleted', '0 3 * * *', 'select private.purge_deleted()');
