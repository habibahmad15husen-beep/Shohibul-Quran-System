-- SQS: izinkan satu perangkat menerima notifikasi untuk beberapa akun.
-- Jalankan sekali di Supabase SQL Editor sebelum memperbarui index.html.
begin;

do $$
declare
  r record;
begin
  -- Hapus UNIQUE khusus endpoint (bukan primary key), karena satu endpoint
  -- sekarang boleh dimiliki oleh lebih dari satu akun.
  for r in
    select c.conname
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'push_subscriptions'
      and c.contype = 'u'
      and (
        select array_agg(a.attname order by k.ordinality)
        from unnest(c.conkey) with ordinality as k(attnum, ordinality)
        join pg_attribute a on a.attrelid = t.oid and a.attnum = k.attnum
      ) = array['endpoint']::name[]
  loop
    execute format('alter table public.push_subscriptions drop constraint %I', r.conname);
  end loop;
end $$;

do $$
declare
  r record;
begin
  -- Tangani juga UNIQUE INDEX endpoint yang dibuat tanpa constraint.
  for r in
    select ns.nspname as schema_name, idx.relname as index_name
    from pg_index i
    join pg_class tbl on tbl.oid = i.indrelid
    join pg_namespace ns on ns.oid = tbl.relnamespace
    join pg_class idx on idx.oid = i.indexrelid
    join pg_attribute a on a.attrelid = tbl.oid and a.attnum = i.indkey[0]
    where ns.nspname = 'public'
      and tbl.relname = 'push_subscriptions'
      and i.indisunique
      and not i.indisprimary
      and i.indnkeyatts = 1
      and a.attname = 'endpoint'
  loop
    execute format('drop index if exists %I.%I', r.schema_name, r.index_name);
  end loop;
end $$;

do $$
begin
  if not exists (
    select 1
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'push_subscriptions'
      and c.contype = 'u'
      and (
        select array_agg(a.attname order by k.ordinality)
        from unnest(c.conkey) with ordinality as k(attnum, ordinality)
        join pg_attribute a on a.attrelid = t.oid and a.attnum = k.attnum
      ) = array['user_id','endpoint']::name[]
  ) then
    alter table public.push_subscriptions
      add constraint push_subscriptions_user_endpoint_key unique (user_id, endpoint);
  end if;
end $$;

commit;
