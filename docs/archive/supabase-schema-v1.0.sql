-- Test Fixture Website - initial Supabase schema draft
-- Version: 001_initial_schema.sql
-- IMPORTANT: Review and test in a disposable Supabase project before production.
-- This migration is intended to be applied once to a fresh project.

create extension if not exists pgcrypto;

-- ---------- ENUMS ----------
create type public.product_status as enum ('draft', 'published', 'archived');
create type public.revision_status as enum ('draft', 'released', 'superseded');
create type public.pricing_mode as enum ('hidden', 'indicative', 'range', 'quote');
create type public.spec_value_type as enum ('text', 'number', 'boolean', 'single_select', 'multi_select', 'range', 'date', 'url');
create type public.metric_group as enum ('transmission', 'reflection', 'time_domain', 'crosstalk', 'mode_conversion', 'delay', 'mechanical', 'reliability', 'other');
create type public.metric_kind as enum ('scalar', 'range', 'pass_fail', 'text', 'curve');
create type public.requirement_kind as enum ('target', 'minimum', 'maximum', 'range', 'typical', 'pass_fail', 'text');
create type public.test_run_status as enum ('draft', 'verified', 'published', 'archived');
create type public.visibility_level as enum ('public', 'request', 'internal');
create type public.test_result_kind as enum ('scalar', 'range', 'pass_fail', 'text', 'curve');
create type public.media_status as enum ('draft', 'published', 'archived');
create type public.file_category as enum ('datasheet', 'user_manual', 'touchstone', 'tdr_data', 'deembedding_model', 'fixture_characterization', 'test_report', 'test_plot', 'raw_measurement', 'mechanical_drawing', 'other');
create type public.file_status as enum ('draft', 'published', 'archived');
create type public.inquiry_status as enum ('new', 'processing', 'quoted', 'completed', 'closed');
create type public.file_request_status as enum ('pending', 'approved', 'rejected', 'expired', 'fulfilled');
create type public.homepage_section_type as enum ('hero', 'product_grid', 'feature_list', 'rich_text', 'test_data', 'service_steps', 'resource_list', 'contact_cta');
create type public.admin_role as enum ('super_admin');

-- ---------- COMMON FUNCTION ----------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------- ADMIN ----------
create table public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role public.admin_role not null default 'super_admin',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.admin_users au
    where au.user_id = auth.uid()
      and au.is_active = true
  );
$$;

revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- ---------- CATEGORIES ----------
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.categories(id) on delete set null,
  slug text not null unique,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint categories_slug_format check (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$')
);

create table public.category_translations (
  category_id uuid not null references public.categories(id) on delete cascade,
  locale text not null check (locale in ('zh-CN', 'en')),
  name text not null,
  description text,
  seo_title text,
  seo_description text,
  primary key (category_id, locale)
);

-- ---------- PRODUCTS ----------
create table public.products (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  model_number text,
  status public.product_status not null default 'draft',
  pricing_mode public.pricing_mode not null default 'quote',
  price_amount numeric(12,2),
  price_min numeric(12,2),
  price_max numeric(12,2),
  currency char(3) not null default 'CNY',
  price_unit text,
  price_note text,
  published_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint products_slug_format check (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  constraint products_published_has_timestamp check (status <> 'published' or published_at is not null),
  constraint products_price_consistency check (
    (pricing_mode = 'indicative' and price_amount is not null and price_min is null and price_max is null)
    or (pricing_mode = 'range' and price_amount is null and price_min is not null and price_max is not null and price_min <= price_max)
    or (pricing_mode in ('hidden', 'quote') and price_amount is null and price_min is null and price_max is null)
  ),
  constraint products_nonnegative_prices check (
    (price_amount is null or price_amount >= 0)
    and (price_min is null or price_min >= 0)
    and (price_max is null or price_max >= 0)
  )
);

create unique index products_model_number_uidx
  on public.products(model_number)
  where model_number is not null;

create table public.product_translations (
  product_id uuid not null references public.products(id) on delete cascade,
  locale text not null check (locale in ('zh-CN', 'en')),
  name text not null,
  short_description text,
  description_md text,
  seo_title text,
  seo_description text,
  primary key (product_id, locale)
);

create table public.product_categories (
  product_id uuid not null references public.products(id) on delete cascade,
  category_id uuid not null references public.categories(id) on delete restrict,
  is_primary boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (product_id, category_id)
);

create unique index product_categories_one_primary_uidx
  on public.product_categories(product_id)
  where is_primary = true;

-- ---------- PRODUCT REVISIONS ----------
create table public.product_revisions (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  revision_code text not null,
  status public.revision_status not null default 'draft',
  is_current boolean not null default false,
  change_summary text,
  release_date date,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, revision_code),
  constraint product_revisions_current_must_be_released check (is_current = false or status = 'released'),
  constraint product_revisions_code_nonempty check (length(trim(revision_code)) > 0)
);

create unique index product_revisions_one_current_uidx
  on public.product_revisions(product_id)
  where is_current = true;

-- ---------- DYNAMIC SPECIFICATION DEFINITIONS ----------
create table public.spec_definitions (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references public.categories(id) on delete cascade,
  code text not null,
  data_type public.spec_value_type not null,
  default_unit text,
  is_required boolean not null default false,
  is_filterable boolean not null default false,
  is_public boolean not null default true,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  validation jsonb not null default '{}'::jsonb,
  options jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint spec_definitions_code_format check (code ~ '^[a-z][a-z0-9_]*$'),
  constraint spec_definitions_options_array check (jsonb_typeof(options) = 'array')
);

create unique index spec_definitions_global_code_uidx
  on public.spec_definitions(code)
  where category_id is null;

create unique index spec_definitions_category_code_uidx
  on public.spec_definitions(category_id, code)
  where category_id is not null;

create table public.spec_definition_translations (
  spec_definition_id uuid not null references public.spec_definitions(id) on delete cascade,
  locale text not null check (locale in ('zh-CN', 'en')),
  label text not null,
  description text,
  placeholder text,
  primary key (spec_definition_id, locale)
);

create table public.product_spec_values (
  id uuid primary key default gen_random_uuid(),
  product_revision_id uuid not null references public.product_revisions(id) on delete cascade,
  spec_definition_id uuid not null references public.spec_definitions(id) on delete restrict,
  value_text text,
  value_number numeric,
  value_boolean boolean,
  value_json jsonb,
  value_date date,
  value_min numeric,
  value_max numeric,
  unit_override text,
  notes text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_revision_id, spec_definition_id),
  constraint product_spec_values_one_value check (
    (
      num_nonnulls(value_text, value_number, value_boolean, value_json, value_date) = 1
      and value_min is null and value_max is null
    )
    or
    (
      num_nonnulls(value_text, value_number, value_boolean, value_json, value_date) = 0
      and (value_min is not null or value_max is not null)
    )
  ),
  constraint product_spec_values_range_order check (
    value_min is null or value_max is null or value_min <= value_max
  )
);

-- ---------- ELECTRICAL PERFORMANCE METRICS ----------
create table public.metric_definitions (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  metric_group public.metric_group not null default 'other',
  metric_kind public.metric_kind not null default 'scalar',
  default_unit text,
  measurement_method text,
  formula_note text,
  sign_convention text,
  is_active boolean not null default true,
  is_public boolean not null default true,
  sort_order integer not null default 0,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint metric_definitions_code_format check (code ~ '^[a-z][a-z0-9_]*$')
);

create table public.metric_definition_translations (
  metric_definition_id uuid not null references public.metric_definitions(id) on delete cascade,
  locale text not null check (locale in ('zh-CN', 'en')),
  label text not null,
  description text,
  primary key (metric_definition_id, locale)
);

create table public.product_performance_specs (
  id uuid primary key default gen_random_uuid(),
  product_revision_id uuid not null references public.product_revisions(id) on delete cascade,
  metric_definition_id uuid not null references public.metric_definitions(id) on delete restrict,
  requirement_kind public.requirement_kind not null,
  target_value numeric,
  min_value numeric,
  max_value numeric,
  value_text text,
  unit_override text,
  frequency_min numeric,
  frequency_max numeric,
  frequency_unit text,
  conditions jsonb not null default '{}'::jsonb,
  convention_note text,
  is_public boolean not null default true,
  sort_order integer not null default 0,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint performance_specs_requirement_value check (
    (requirement_kind = 'target' and target_value is not null)
    or (requirement_kind = 'minimum' and min_value is not null)
    or (requirement_kind = 'maximum' and max_value is not null)
    or (requirement_kind = 'range' and (min_value is not null or max_value is not null))
    or (requirement_kind = 'typical' and (target_value is not null or value_text is not null))
    or (requirement_kind in ('pass_fail', 'text') and value_text is not null)
  ),
  constraint performance_specs_numeric_range_order check (
    min_value is null or max_value is null or min_value <= max_value
  ),
  constraint performance_specs_frequency_order check (
    frequency_min is null or frequency_max is null or frequency_min <= frequency_max
  )
);

-- ---------- TEST RUNS AND ACTUAL RESULTS ----------
create table public.test_runs (
  id uuid primary key default gen_random_uuid(),
  product_revision_id uuid not null references public.product_revisions(id) on delete cascade,
  title text not null,
  test_type text not null,
  status public.test_run_status not null default 'draft',
  visibility public.visibility_level not null default 'internal',
  tested_at timestamptz,
  test_method text,
  test_standard text,
  equipment_manufacturer text,
  equipment_model text,
  calibration_method text,
  calibration_date date,
  frequency_min numeric,
  frequency_max numeric,
  frequency_unit text,
  dut_description text,
  setup_description text,
  environment jsonb not null default '{}'::jsonb,
  summary text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint test_runs_frequency_order check (
    frequency_min is null or frequency_max is null or frequency_min <= frequency_max
  )
);

create table public.test_results (
  id uuid primary key default gen_random_uuid(),
  test_run_id uuid not null references public.test_runs(id) on delete cascade,
  metric_definition_id uuid references public.metric_definitions(id) on delete set null,
  result_kind public.test_result_kind not null,
  value_numeric numeric,
  min_value numeric,
  max_value numeric,
  value_text text,
  passed boolean,
  unit text,
  frequency_min numeric,
  frequency_max numeric,
  frequency_unit text,
  notes text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  constraint test_results_value_shape check (
    (result_kind = 'scalar' and value_numeric is not null)
    or (result_kind = 'range' and (min_value is not null or max_value is not null))
    or (result_kind = 'pass_fail' and passed is not null)
    or (result_kind = 'text' and value_text is not null)
    or (result_kind = 'curve')
  ),
  constraint test_results_numeric_range_order check (
    min_value is null or max_value is null or min_value <= max_value
  ),
  constraint test_results_frequency_order check (
    frequency_min is null or frequency_max is null or frequency_min <= frequency_max
  )
);

-- ---------- PRODUCT MEDIA AND FILES ----------
create table public.product_media (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  product_revision_id uuid references public.product_revisions(id) on delete set null,
  storage_bucket text not null default 'product-public' check (storage_bucket = 'product-public'),
  storage_path text not null,
  media_type text not null default 'image',
  alt_text text,
  caption text,
  is_cover boolean not null default false,
  sort_order integer not null default 0,
  status public.media_status not null default 'draft',
  uploaded_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (storage_bucket, storage_path)
);

create unique index product_media_one_cover_uidx
  on public.product_media(product_id)
  where is_cover = true and status = 'published';

create table public.product_files (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  product_revision_id uuid references public.product_revisions(id) on delete set null,
  test_run_id uuid references public.test_runs(id) on delete set null,
  file_category public.file_category not null default 'other',
  title text not null,
  description text,
  storage_bucket text not null,
  storage_path text not null,
  original_filename text not null,
  mime_type text,
  size_bytes bigint,
  checksum_sha256 text,
  version_label text,
  locale text check (locale is null or locale in ('zh-CN', 'en')),
  access_level public.visibility_level not null default 'internal',
  status public.file_status not null default 'draft',
  is_featured boolean not null default false,
  sort_order integer not null default 0,
  uploaded_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (storage_bucket, storage_path),
  constraint product_files_bucket_access_match check (
    (access_level = 'public' and storage_bucket = 'product-public')
    or (access_level in ('request', 'internal') and storage_bucket = 'product-private')
  ),
  constraint product_files_size_nonnegative check (size_bytes is null or size_bytes >= 0)
);

-- ---------- INQUIRIES AND FILE ACCESS REQUESTS ----------
create table public.inquiries (
  id uuid primary key default gen_random_uuid(),
  product_id uuid references public.products(id) on delete set null,
  product_revision_id uuid references public.product_revisions(id) on delete set null,
  name text not null,
  company text,
  country_region text,
  email text not null,
  phone text,
  message text not null,
  status public.inquiry_status not null default 'new',
  internal_note text,
  source_page text,
  handled_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint inquiries_email_basic_check check (position('@' in email) > 1)
);

create table public.file_access_requests (
  id uuid primary key default gen_random_uuid(),
  product_file_id uuid not null references public.product_files(id) on delete cascade,
  requester_name text not null,
  company text,
  country_region text,
  email text not null,
  purpose text not null,
  status public.file_request_status not null default 'pending',
  internal_note text,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  expires_at timestamptz,
  fulfilled_at timestamptz,
  created_at timestamptz not null default now(),
  constraint file_access_requests_email_basic_check check (position('@' in email) > 1)
);

-- ---------- HOMEPAGE MODULES AND SITE SETTINGS ----------
create table public.homepage_sections (
  id uuid primary key default gen_random_uuid(),
  section_key text not null unique,
  section_type public.homepage_section_type not null,
  is_enabled boolean not null default false,
  sort_order integer not null default 0,
  config jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.homepage_section_translations (
  homepage_section_id uuid not null references public.homepage_sections(id) on delete cascade,
  locale text not null check (locale in ('zh-CN', 'en')),
  title text,
  subtitle text,
  body text,
  button_label text,
  button_url text,
  primary key (homepage_section_id, locale)
);

create table public.homepage_section_products (
  homepage_section_id uuid not null references public.homepage_sections(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  sort_order integer not null default 0,
  primary key (homepage_section_id, product_id)
);

create table public.site_settings (
  setting_key text primary key,
  setting_value jsonb not null default '{}'::jsonb,
  is_public boolean not null default false,
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);

-- ---------- UPDATED_AT TRIGGERS ----------
create trigger trg_admin_users_updated_at before update on public.admin_users
for each row execute function public.set_updated_at();
create trigger trg_categories_updated_at before update on public.categories
for each row execute function public.set_updated_at();
create trigger trg_products_updated_at before update on public.products
for each row execute function public.set_updated_at();
create trigger trg_product_revisions_updated_at before update on public.product_revisions
for each row execute function public.set_updated_at();
create trigger trg_spec_definitions_updated_at before update on public.spec_definitions
for each row execute function public.set_updated_at();
create trigger trg_product_spec_values_updated_at before update on public.product_spec_values
for each row execute function public.set_updated_at();
create trigger trg_metric_definitions_updated_at before update on public.metric_definitions
for each row execute function public.set_updated_at();
create trigger trg_product_performance_specs_updated_at before update on public.product_performance_specs
for each row execute function public.set_updated_at();
create trigger trg_test_runs_updated_at before update on public.test_runs
for each row execute function public.set_updated_at();
create trigger trg_product_files_updated_at before update on public.product_files
for each row execute function public.set_updated_at();
create trigger trg_inquiries_updated_at before update on public.inquiries
for each row execute function public.set_updated_at();
create trigger trg_homepage_sections_updated_at before update on public.homepage_sections
for each row execute function public.set_updated_at();
create trigger trg_site_settings_updated_at before update on public.site_settings
for each row execute function public.set_updated_at();

-- ---------- INDEXES ----------
create index categories_parent_sort_idx on public.categories(parent_id, sort_order);
create index products_status_published_idx on public.products(status, published_at desc);
create index products_model_number_idx on public.products(model_number);
create index product_categories_category_idx on public.product_categories(category_id, product_id);
create index product_revisions_product_status_idx on public.product_revisions(product_id, status, is_current);
create index spec_definitions_category_sort_idx on public.spec_definitions(category_id, sort_order);
create index product_spec_values_revision_idx on public.product_spec_values(product_revision_id);
create index product_spec_values_definition_idx on public.product_spec_values(spec_definition_id);
create index metric_definitions_group_sort_idx on public.metric_definitions(metric_group, sort_order);
create index performance_specs_revision_metric_idx on public.product_performance_specs(product_revision_id, metric_definition_id);
create index test_runs_revision_date_idx on public.test_runs(product_revision_id, tested_at desc);
create index test_runs_status_visibility_idx on public.test_runs(status, visibility);
create index test_results_run_sort_idx on public.test_results(test_run_id, sort_order);
create index product_media_product_sort_idx on public.product_media(product_id, status, sort_order);
create index product_files_product_access_idx on public.product_files(product_id, access_level, status, sort_order);
create index product_files_test_run_idx on public.product_files(test_run_id);
create index inquiries_status_created_idx on public.inquiries(status, created_at desc);
create index inquiries_product_idx on public.inquiries(product_id, created_at desc);
create index file_access_requests_status_created_idx on public.file_access_requests(status, created_at desc);
create index homepage_sections_enabled_sort_idx on public.homepage_sections(is_enabled, sort_order);

-- ---------- RLS: ENABLE + ADMIN ALL POLICIES ----------
do $$
declare
  t text;
begin
  foreach t in array array[
    'admin_users', 'categories', 'category_translations', 'products', 'product_translations',
    'product_categories', 'product_revisions', 'spec_definitions', 'spec_definition_translations',
    'product_spec_values', 'metric_definitions', 'metric_definition_translations',
    'product_performance_specs', 'test_runs', 'test_results', 'product_media', 'product_files',
    'inquiries', 'file_access_requests', 'homepage_sections', 'homepage_section_translations',
    'homepage_section_products', 'site_settings'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format(
      'create policy admin_all on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())',
      t
    );
  end loop;
end $$;

-- ---------- PUBLIC READ POLICIES ----------
create policy public_read_active_categories on public.categories
for select to anon, authenticated using (is_active = true);

create policy public_read_category_translations on public.category_translations
for select to anon, authenticated using (
  exists (select 1 from public.categories c where c.id = category_id and c.is_active = true)
);

create policy public_read_published_products on public.products
for select to anon, authenticated using (status = 'published');

create policy public_read_product_translations on public.product_translations
for select to anon, authenticated using (
  exists (select 1 from public.products p where p.id = product_id and p.status = 'published')
);

create policy public_read_product_categories on public.product_categories
for select to anon, authenticated using (
  exists (
    select 1 from public.products p join public.categories c on c.id = category_id
    where p.id = product_id and p.status = 'published' and c.is_active = true
  )
);

create policy public_read_current_product_revisions on public.product_revisions
for select to anon, authenticated using (
  is_current = true and status = 'released'
  and exists (select 1 from public.products p where p.id = product_id and p.status = 'published')
);

create policy public_read_public_spec_definitions on public.spec_definitions
for select to anon, authenticated using (
  is_active = true and is_public = true
  and (category_id is null or exists (select 1 from public.categories c where c.id = category_id and c.is_active = true))
);

create policy public_read_spec_definition_translations on public.spec_definition_translations
for select to anon, authenticated using (
  exists (select 1 from public.spec_definitions sd where sd.id = spec_definition_id and sd.is_active = true and sd.is_public = true)
);

create policy public_read_product_spec_values on public.product_spec_values
for select to anon, authenticated using (
  exists (
    select 1 from public.product_revisions r
    join public.products p on p.id = r.product_id
    join public.spec_definitions sd on sd.id = spec_definition_id
    where r.id = product_revision_id and r.is_current = true and r.status = 'released'
      and p.status = 'published' and sd.is_active = true and sd.is_public = true
  )
);

create policy public_read_metric_definitions on public.metric_definitions
for select to anon, authenticated using (is_active = true and is_public = true);

create policy public_read_metric_translations on public.metric_definition_translations
for select to anon, authenticated using (
  exists (select 1 from public.metric_definitions md where md.id = metric_definition_id and md.is_active = true and md.is_public = true)
);

create policy public_read_performance_specs on public.product_performance_specs
for select to anon, authenticated using (
  is_public = true and exists (
    select 1 from public.product_revisions r join public.products p on p.id = r.product_id
    where r.id = product_revision_id and r.is_current = true and r.status = 'released' and p.status = 'published'
  )
);

create policy public_read_published_test_runs on public.test_runs
for select to anon, authenticated using (
  status = 'published' and visibility = 'public'
  and exists (
    select 1 from public.product_revisions r join public.products p on p.id = r.product_id
    where r.id = product_revision_id and p.status = 'published'
  )
);

create policy public_read_results_for_public_runs on public.test_results
for select to anon, authenticated using (
  exists (select 1 from public.test_runs tr where tr.id = test_run_id and tr.status = 'published' and tr.visibility = 'public')
);

create policy public_read_published_product_media on public.product_media
for select to anon, authenticated using (
  status = 'published' and exists (select 1 from public.products p where p.id = product_id and p.status = 'published')
);

create policy public_read_published_file_metadata on public.product_files
for select to anon, authenticated using (
  status = 'published' and access_level in ('public', 'request')
  and exists (select 1 from public.products p where p.id = product_id and p.status = 'published')
);

create policy public_read_enabled_homepage_sections on public.homepage_sections
for select to anon, authenticated using (is_enabled = true);

create policy public_read_enabled_homepage_translations on public.homepage_section_translations
for select to anon, authenticated using (
  exists (select 1 from public.homepage_sections hs where hs.id = homepage_section_id and hs.is_enabled = true)
);

create policy public_read_homepage_products on public.homepage_section_products
for select to anon, authenticated using (
  exists (select 1 from public.homepage_sections hs where hs.id = homepage_section_id and hs.is_enabled = true)
  and exists (select 1 from public.products p where p.id = product_id and p.status = 'published')
);

create policy public_read_public_site_settings on public.site_settings
for select to anon, authenticated using (is_public = true);

-- No anon INSERT/SELECT policies are created for inquiries or file_access_requests.
-- Public submissions must pass through a server-side endpoint that verifies Turnstile,
-- rate limits requests, validates fields, and writes using a server-only secret key.

-- ---------- STORAGE BUCKETS ----------
insert into storage.buckets (id, name, public, file_size_limit)
values
  ('product-public', 'product-public', true, 104857600),
  ('product-private', 'product-private', false, 104857600)
on conflict (id) do nothing;

create policy public_read_product_public_bucket on storage.objects
for select to anon, authenticated using (bucket_id = 'product-public');

create policy admin_manage_product_buckets on storage.objects
for all to authenticated
using (bucket_id in ('product-public', 'product-private') and public.is_admin())
with check (bucket_id in ('product-public', 'product-private') and public.is_admin());

-- ---------- GRANTS ----------
grant usage on schema public to anon, authenticated;
grant select on
  public.categories, public.category_translations, public.products, public.product_translations,
  public.product_categories, public.product_revisions, public.spec_definitions,
  public.spec_definition_translations, public.product_spec_values, public.metric_definitions,
  public.metric_definition_translations, public.product_performance_specs, public.test_runs,
  public.test_results, public.product_media, public.product_files, public.homepage_sections,
  public.homepage_section_translations, public.homepage_section_products, public.site_settings
  to anon, authenticated;

grant all privileges on all tables in schema public to authenticated;

-- Bootstrap: after creating the first Supabase Auth user, add that user's UUID as the
-- initial super administrator using the SQL editor (do not put credentials in source code):
-- insert into public.admin_users (user_id, role) values ('AUTH_USER_UUID_HERE', 'super_admin');

-- Public form submission architecture:
-- Browser -> Cloudflare Worker/Astro API -> verify Turnstile + rate limit -> validate ->
-- insert inquiry/file_access_request with server-only Supabase secret. Never expose that key.

-- Private download architecture:
-- Admin approves file_access_requests -> server checks approval and expiry ->
-- server creates a short-lived signed URL for product-private. Suggested initial TTL: 72 hours.
