-- Manual RLS/Storage test helper. Execute each block in a disposable local Supabase project.
-- The full scenario matrix is in docs/security-test-matrix.md.

-- 1) Anonymous role should see only published products through the public view.
set role anon;
select id, slug, name from public.public_products order by published_at desc limit 10;
reset role;

-- 2) Anonymous role must not be able to query private business tables.
-- Expected: permission denied / no table privilege.
-- select * from public.inquiries;
-- select * from public.file_access_requests;
-- select storage_path from public.product_files;

-- 3) Non-admin authenticated user must not write product data.
-- Set request.jwt.claims to a real non-admin Auth user in a disposable project, then:
-- insert into public.products (slug) values ('should-fail');

-- 4) Admin API tests must verify both Auth session and public.admin_users.is_active.
-- Never treat a valid Supabase Auth session alone as administrator authorization.
