-- pgTAP smoke tests. Run with: npx supabase test db
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, auth, storage;

select plan(27);

select has_table('public', 'products', 'products table exists');
select has_table('public', 'product_revisions', 'product revisions table exists');
select has_table('public', 'spec_definitions', 'dynamic spec definitions table exists');
select has_table('public', 'product_spec_values', 'typed product spec values table exists');
select has_table('public', 'metric_definitions', 'metric dictionary table exists');
select has_table('public', 'product_performance_specs', 'performance specifications table exists');
select has_table('public', 'test_runs', 'test runs table exists');
select has_table('public', 'test_results', 'test results table exists');
select has_table('public', 'test_result_files', 'test result attachments table exists');
select has_table('public', 'product_files', 'technical files table exists');
select has_table('public', 'file_access_grants', 'file access grants table exists');

select has_view('public', 'public_products', 'public product view exists');
select has_view('public', 'public_product_specs', 'public specs view exists');
select has_view('public', 'public_product_performance_specs', 'public performance view exists');
select has_view('public', 'public_product_files', 'public file metadata view exists');

select ok((select relrowsecurity from pg_class where oid = 'public.products'::regclass), 'RLS enabled on products');
select ok((select relrowsecurity from pg_class where oid = 'public.product_files'::regclass), 'RLS enabled on product_files');
select ok((select relrowsecurity from pg_class where oid = 'public.file_access_requests'::regclass), 'RLS enabled on file_access_requests');
select ok(not has_table_privilege('anon', 'public.inquiries', 'SELECT'), 'anon cannot read inquiries');
select ok(not has_table_privilege('anon', 'public.file_access_requests', 'SELECT'), 'anon cannot read file access requests');
select ok(not has_column_privilege('anon', 'public.product_files', 'storage_path', 'SELECT'), 'anon cannot read private storage paths');
select ok(not has_column_privilege('anon', 'public.product_files', 'technical_metadata', 'SELECT'), 'anon cannot read internal technical metadata');
select ok(not has_column_privilege('anon', 'public.product_files', 'model_method', 'SELECT'), 'anon cannot read de-embedding model metadata');
select ok(not has_column_privilege('anon', 'public.product_files', 'port_map', 'SELECT'), 'anon cannot read internal port mapping metadata');
select ok(not has_function_privilege('anon', 'public.consume_file_access_grant(text)', 'EXECUTE'), 'anon cannot consume download grants');
select ok(has_function_privilege('service_role', 'public.consume_file_access_grant(text)', 'EXECUTE'), 'service role can consume download grants');
select ok((select 'security_invoker=true' = any(coalesce(reloptions, array[]::text[])) from pg_class where oid = 'public.public_product_files'::regclass), 'public file view uses security_invoker');

select * from finish();
rollback;
