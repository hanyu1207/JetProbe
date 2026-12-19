-- Disposable local development database only. All fixture data rolls back.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path=extensions,public,auth,storage;
select plan(19);
select ok(not has_function_privilege('anon','public.admin_save_product_draft(uuid,uuid,uuid,timestamptz,jsonb)','EXECUTE'),'anon cannot create draft');
select ok(not has_function_privilege('authenticated','public.admin_save_draft_specs(uuid,uuid,uuid,timestamptz,jsonb)','EXECUTE'),'browser users cannot write specs');
select ok(not has_function_privilege('authenticated','public.admin_transition_initial_product(uuid,uuid,uuid,timestamptz,text)','EXECUTE'),'browser users cannot publish');
select ok(has_function_privilege('service_role','public.admin_transition_initial_product(uuid,uuid,uuid,timestamptz,text)','EXECUTE'),'server-only publication RPC allowed');
select ok(not has_column_privilege('anon','public.product_revisions','review_requested_by','SELECT'),'review actor is not public');
select ok(not has_table_privilege('authenticated','public.products','UPDATE'),'browser cannot directly edit products');

insert into auth.users(id,aud,role,email,encrypted_password,created_at,updated_at)
values('00000000-0000-4000-8000-000000000310','authenticated','authenticated','pgtap-product-310@example.invalid','',now(),now());
insert into public.admin_users(user_id,role,is_active)
values('00000000-0000-4000-8000-000000000310','super_admin',true);
insert into public.spec_definitions(code,data_type,is_required,is_active,is_public)
values('pgtap_required_310','number',true,true,true);

select throws_ok($$select public.admin_save_product_draft('00000000-0000-4000-8000-000000000311',null,null,null,'{"name":"SQL fixture","slug":"pgtap-product-310","revision_code":"R-test","pricing_mode":"quote","currency":"CNY"}')$$,'42501','Active administrator required','inactive or missing actor rejected');
select lives_ok($$select public.admin_save_product_draft('00000000-0000-4000-8000-000000000310',null,null,null,'{"name":"SQL fixture","slug":"pgtap-product-310","revision_code":"R-test","pricing_mode":"quote","currency":"CNY"}')$$,'initial draft and translation created atomically');
select is((select status::text from public.products where slug='pgtap-product-310'),'draft','new product is draft');
select is((select count(*)::int from public.public_products where slug='pgtap-product-310'),0,'draft excluded from public presentation view');
select throws_ok($$select public.admin_transition_initial_product('00000000-0000-4000-8000-000000000310',p.id,r.id,'2000-01-01T00:00:00Z','review') from public.products p join public.product_revisions r on r.product_id=p.id where p.slug='pgtap-product-310'$$,'40001','Draft changed; reload before saving','stale timestamps rejected');
select throws_ok($$select public.admin_transition_initial_product('00000000-0000-4000-8000-000000000310',p.id,r.id,r.updated_at,'review') from public.products p join public.product_revisions r on r.product_id=p.id where p.slug='pgtap-product-310'$$,'22023','Required specifications are missing','missing required specification blocks review');
-- A previously populated disposable database could contain other required global definitions.
-- Keep this test deterministic without changing durable data (all changes roll back).
update public.spec_definitions set is_required=false where code<>'pgtap_required_310' and is_required;
select lives_ok($$select public.admin_save_draft_specs('00000000-0000-4000-8000-000000000310',p.id,r.id,r.updated_at,jsonb_build_array(jsonb_build_object('definition_id',d.id,'value_number',0))) from public.products p join public.product_revisions r on r.product_id=p.id cross join public.spec_definitions d where p.slug='pgtap-product-310' and d.code='pgtap_required_310'$$,'save typed zero parameter');
select is((select value_number from public.product_spec_values pv join public.spec_definitions d on d.id=pv.spec_definition_id where d.code='pgtap_required_310'),0::numeric,'zero numeric is stored rather than treated as empty');
select throws_ok($$select public.admin_transition_initial_product('00000000-0000-4000-8000-000000000310',p.id,r.id,r.updated_at,'publish') from public.products p join public.product_revisions r on r.product_id=p.id where p.slug='pgtap-product-310'$$,'22023','Invalid review transition','cannot publish without review');
select lives_ok($$select public.admin_transition_initial_product('00000000-0000-4000-8000-000000000310',p.id,r.id,r.updated_at,'review') from public.products p join public.product_revisions r on r.product_id=p.id where p.slug='pgtap-product-310'$$,'review transition succeeds with required value');
select is((select count(*)::int from public.public_products where slug='pgtap-product-310'),0,'awaiting review remains private');
select lives_ok($$select public.admin_transition_initial_product('00000000-0000-4000-8000-000000000310',p.id,r.id,r.updated_at,'publish') from public.products p join public.product_revisions r on r.product_id=p.id where p.slug='pgtap-product-310'$$,'publish releases revision and product in same transaction');
select is((select count(*)::int from public.public_products where slug='pgtap-product-310'),1,'published product appears in public presentation view');
select * from finish();
rollback;
