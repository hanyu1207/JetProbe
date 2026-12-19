-- Run after all migrations on a disposable local project. No permanent fixture data.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, auth, storage;
select plan(10);
select ok(not has_table_privilege('anon', 'public.admin_users', 'SELECT'), 'anon cannot read admin whitelist');
select ok(not has_table_privilege('authenticated', 'public.admin_users', 'SELECT'), 'authenticated cannot read admin whitelist directly');
select ok(not has_table_privilege('authenticated', 'public.inquiries', 'SELECT'), 'authenticated cannot read customer inquiry data directly');
select ok(not has_table_privilege('anon', 'public.products', 'INSERT'), 'anon cannot insert products');
select ok(not has_table_privilege('authenticated', 'public.metric_definitions', 'UPDATE'), 'authenticated cannot update metrics directly');
select ok(not has_column_privilege('authenticated', 'public.product_files', 'storage_path', 'SELECT'), 'authenticated cannot select private paths directly');
select ok(not has_column_privilege('anon', 'public.product_revisions', 'review_requested_by', 'SELECT'), 'anon cannot select administrator audit ID');
select ok(has_column_privilege('anon', 'public.products', 'slug', 'SELECT'), 'public product slug remains readable');
select ok(has_table_privilege('anon', 'public.public_products', 'SELECT'), 'public product view is still readable');
select ok(has_table_privilege('service_role', 'public.admin_users', 'SELECT') and has_table_privilege('service_role', 'public.products', 'INSERT'), 'server role keeps required access');
select * from finish();
rollback;
