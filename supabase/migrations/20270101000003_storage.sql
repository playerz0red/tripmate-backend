insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('catalog',    'catalog',    true,  1048576,  array['image/jpeg']),
  ('maps',       'maps',       true,  52428800, null),
  ('user-media', 'user-media', false, 5242880,  array['image/jpeg']);

create function private.is_own_file(bucket text, path text) returns boolean
language sql stable set search_path = '' as $$
  select bucket = 'user-media'
     and array_length(storage.foldername(path), 1) = 2
     and (storage.foldername(path))[1] = (select auth.uid())::text
     and (storage.foldername(path))[2] in ('covers', 'avatars', 'receipts')
$$;
revoke execute on all functions in schema private from public;
grant usage on schema private to authenticated;
grant execute on function private.is_own_file(text, text) to authenticated;

create policy "owner reads files" on storage.objects
  for select to authenticated using (private.is_own_file(bucket_id, name));
create policy "owner uploads files" on storage.objects
  for insert to authenticated with check (private.is_own_file(bucket_id, name));
create policy "owner replaces files" on storage.objects
  for update to authenticated using (private.is_own_file(bucket_id, name))
  with check (private.is_own_file(bucket_id, name));
create policy "owner deletes files" on storage.objects
  for delete to authenticated using (private.is_own_file(bucket_id, name));
