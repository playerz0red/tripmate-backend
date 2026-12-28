update public.cities
set map_path = 'rome-v1.pmtiles',
    map_size_bytes = 22674292,
    map_sha256 = '6d74faee5d48c36f901716ac8cfbb618e016434ee14b7b2e357901cb70d61373',
    map_version = 1
where id = '00000000-0000-4000-8000-000000000001';

comment on schema public is e'@graphql({"inflect_names": true})';
