-- Test Fixture Website — Supabase initial schema
-- Version: 1.1.0 | Date: 2026-12-16
-- Apply only to a fresh development project first. Do not run against production without review.
-- Public reads use security-invoker views. Administrative writes are performed by server routes
-- after verifying the Supabase Auth user against public.admin_users.

begin;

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
create type public.record_status as enum ('draft', 'published', 'archived');
create type public.inquiry_status as enum ('new', 'processing', 'quoted', 'completed', 'closed');
create type public.file_request_status as enum ('pending', 'approved', 'rejected', 'expired', 'fulfilled');
create type public.homepage_section_type as enum ('hero', 'product_grid', 'feature_list', 'rich_text', 'test_data', 'service_steps', 'resource_list', 'contact_cta');
create type public.admin_role as enum ('super_admin');

-- ---------- COMMON FUNCTIONS ----------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role public.admin_role not null default 'super_admin',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- SECURITY DEFINER is required because admin_users itself has RLS. Use an empty search_path
-- and fully-qualified object names to avoid search_path object-shadowing attacks.
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.admin_users as au
    where au.user_id = (select auth.uid())
      and au.is_active = true
  );
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- ---------- CATEGORIES ----------
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.categories(id) on delete set null,
  slug text not null unique,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint categories_slug_format check (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  constraint categories_no_self_parent check (parent_id is null or parent_id <> id)
);

create table public.category_translations (
  category_id uuid not null references public.categories(id) on delete cascade,
  locale text not null check (locale ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  name text not null check (length(trim(name)) > 0),
  description text,
  seo_title text,
  seo_description text,
  primary key (category_id, locale)
);

-- ---------- PRODUCTS ----------
create table public.products (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  model_number text check (model_number is null or length(trim(model_number)) > 0),
  status public.product_status not null default 'draft',
  pricing_mode public.pricing_mode not null default 'quote',
  price_amount numeric(14,2),
  price_min numeric(14,2),
  price_max numeric(14,2),
  currency text not null default 'CNY' check (currency ~ '^[A-Z]{3}$'),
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
create unique index products_model_number_uidx on public.products(model_number) where model_number is not null;

create table public.product_translations (
  product_id uuid not null references public.products(id) on delete cascade,
  locale text not null check (locale ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  name text not null check (length(trim(name)) > 0),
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
  on public.product_categories(product_id) where is_primary = true;

-- A product is the commercial identity; a revision is a particular engineering state.
create table public.product_revisions (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete restrict,
  revision_code text not null,
  status public.revision_status not null default 'draft',
  is_current boolean not null default false,
  is_public boolean not null default false,
  change_summary text,
  release_date date,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, revision_code),
  unique (product_id, id),
  constraint product_revisions_code_nonempty check (length(trim(revision_code)) > 0),
  constraint product_revisions_current_must_be_released check (not is_current or status = 'released'),
  constraint product_revisions_public_must_be_released check (not is_public or status in ('released', 'superseded'))
);
create unique index product_revisions_one_current_uidx
  on public.product_revisions(product_id) where is_current = true;

-- ---------- DYNAMIC ORDINARY SPECIFICATIONS ----------
create table public.spec_definitions (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references public.categories(id) on delete restrict,
  code text not null,
  data_type public.spec_value_type not null,
  default_unit text,
  is_required boolean not null default false,
  is_filterable boolean not null default false,
  is_public boolean not null default true,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  validation jsonb not null default '{}'::jsonb check (jsonb_typeof(validation) = 'object'),
  options jsonb not null default '[]'::jsonb check (jsonb_typeof(options) = 'array'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint spec_definitions_code_format check (code ~ '^[a-z][a-z0-9_]*$')
);
create unique index spec_definitions_global_code_uidx
  on public.spec_definitions(code) where category_id is null;
create unique index spec_definitions_category_code_uidx
  on public.spec_definitions(category_id, code) where category_id is not null;

create table public.spec_definition_translations (
  spec_definition_id uuid not null references public.spec_definitions(id) on delete cascade,
  locale text not null check (locale ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  label text not null check (length(trim(label)) > 0),
  description text,
  placeholder text,
  primary key (spec_definition_id, locale)
);

create table public.product_spec_values (
  id uuid primary key default gen_random_uuid(),
  product_revision_id uuid not null references public.product_revisions(id) on delete restrict,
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
  constraint product_spec_values_range_order check (
    value_min is null or value_max is null or value_min <= value_max
  )
);

create or replace function public.validate_product_spec_value()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_type public.spec_value_type;
  v_category_id uuid;
  v_product_id uuid;
begin
  select sd.data_type, sd.category_id
    into v_type, v_category_id
  from public.spec_definitions sd
  where sd.id = new.spec_definition_id;
  if not found then raise exception 'Unknown specification definition'; end if;

  select pr.product_id into v_product_id
  from public.product_revisions pr
  where pr.id = new.product_revision_id;
  if not found then raise exception 'Unknown product revision'; end if;

  if v_category_id is not null and not exists (
    select 1 from public.product_categories pc
    where pc.product_id = v_product_id and pc.category_id = v_category_id
  ) then
    raise exception 'Category-specific specification does not belong to this product category';
  end if;

  if v_type in ('text', 'single_select', 'url') then
    if new.value_text is null or num_nonnulls(new.value_number, new.value_boolean, new.value_date, new.value_min, new.value_max) > 0 or new.value_json is not null then
      raise exception 'Specification value must use value_text for data type %', v_type;
    end if;
  elsif v_type = 'number' then
    if new.value_number is null or num_nonnulls(new.value_text, new.value_boolean, new.value_date, new.value_min, new.value_max) > 0 or new.value_json is not null then
      raise exception 'Specification value must use value_number';
    end if;
  elsif v_type = 'boolean' then
    if new.value_boolean is null or num_nonnulls(new.value_text, new.value_number, new.value_date, new.value_min, new.value_max) > 0 or new.value_json is not null then
      raise exception 'Specification value must use value_boolean';
    end if;
  elsif v_type = 'date' then
    if new.value_date is null or num_nonnulls(new.value_text, new.value_number, new.value_boolean, new.value_min, new.value_max) > 0 or new.value_json is not null then
      raise exception 'Specification value must use value_date';
    end if;
  elsif v_type = 'multi_select' then
    if new.value_json is null or jsonb_typeof(new.value_json) <> 'array' or num_nonnulls(new.value_text, new.value_number, new.value_boolean, new.value_date, new.value_min, new.value_max) > 0 then
      raise exception 'Multi-select specification value must use a JSON array';
    end if;
  elsif v_type = 'range' then
    if new.value_min is null or new.value_max is null or num_nonnulls(new.value_text, new.value_number, new.value_boolean, new.value_date) > 0 or new.value_json is not null then
      raise exception 'Range specification value requires value_min and value_max only';
    end if;
  end if;
  return new;
end;
$$;
create trigger trg_validate_product_spec_value
before insert or update on public.product_spec_values
for each row execute function public.validate_product_spec_value();

create or replace function public.guard_draft_revision_spec_change()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_revision_id uuid;
  v_revision_status public.revision_status;
begin
  if tg_op = 'UPDATE' then
    select pr.status into v_revision_status from public.product_revisions pr where pr.id = old.product_revision_id;
    if v_revision_status is distinct from 'draft' then
      raise exception 'Released product revision data is immutable; create a new draft revision';
    end if;
  end if;

  v_revision_id := case when tg_op = 'DELETE' then old.product_revision_id else new.product_revision_id end;
  select pr.status into v_revision_status from public.product_revisions pr where pr.id = v_revision_id;
  if v_revision_status is distinct from 'draft' then
    raise exception 'Only draft product revisions can receive specification changes';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;
create trigger trg_guard_product_spec_revision
before insert or update or delete on public.product_spec_values
for each row execute function public.guard_draft_revision_spec_change();

-- ---------- ELECTRICAL PERFORMANCE METRICS ----------
create table public.metric_definitions (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  metric_group public.metric_group not null default 'other',
  metric_kind public.metric_kind not null default 'scalar',
  default_unit text,
  unit_dimension text,
  measurement_method text,
  formula_note text,
  sign_convention text,
  display_precision smallint not null default 2 check (display_precision between 0 and 8),
  is_active boolean not null default true,
  is_public boolean not null default true,
  sort_order integer not null default 0,
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint metric_definitions_code_format check (code ~ '^[a-z][a-z0-9_]*$')
);

create table public.metric_definition_translations (
  metric_definition_id uuid not null references public.metric_definitions(id) on delete cascade,
  locale text not null check (locale ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  label text not null check (length(trim(label)) > 0),
  description text,
  primary key (metric_definition_id, locale)
);

create table public.product_performance_specs (
  id uuid primary key default gen_random_uuid(),
  product_revision_id uuid not null references public.product_revisions(id) on delete restrict,
  metric_definition_id uuid not null references public.metric_definitions(id) on delete restrict,
  requirement_kind public.requirement_kind not null,
  target_value numeric,
  min_value numeric,
  max_value numeric,
  value_text text,
  passed boolean,
  unit_override text,
  frequency_min numeric,
  frequency_max numeric,
  frequency_unit text,
  conditions jsonb not null default '{}'::jsonb check (jsonb_typeof(conditions) = 'object'),
  convention_note text,
  is_public boolean not null default true,
  sort_order integer not null default 0,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint performance_specs_frequency_pair check (
    (frequency_min is null and frequency_max is null and frequency_unit is null)
    or (frequency_min is not null and frequency_max is not null and frequency_unit is not null and frequency_min >= 0 and frequency_max >= frequency_min)
  ),
  constraint performance_specs_value_shape check (
    (requirement_kind in ('target', 'typical') and target_value is not null and min_value is null and max_value is null and value_text is null and passed is null)
    or (requirement_kind = 'minimum' and min_value is not null and target_value is null and max_value is null and value_text is null and passed is null)
    or (requirement_kind = 'maximum' and max_value is not null and target_value is null and min_value is null and value_text is null and passed is null)
    or (requirement_kind = 'range' and min_value is not null and max_value is not null and min_value <= max_value and target_value is null and value_text is null and passed is null)
    or (requirement_kind = 'pass_fail' and passed is not null and target_value is null and min_value is null and max_value is null and value_text is null)
    or (requirement_kind = 'text' and value_text is not null and target_value is null and min_value is null and max_value is null and passed is null)
  )
);

create trigger trg_guard_performance_spec_revision
before insert or update or delete on public.product_performance_specs
for each row execute function public.guard_draft_revision_spec_change();

-- ---------- TEST RUNS AND ACTUAL TEST RESULTS ----------
create table public.test_runs (
  id uuid primary key default gen_random_uuid(),
  product_revision_id uuid not null references public.product_revisions(id) on delete restrict,
  title text not null,
  test_type text not null,
  status public.test_run_status not null default 'draft',
  visibility public.visibility_level not null default 'internal',
  tested_at timestamptz,
  test_method text,
  test_standard text,
  equipment_manufacturer text,
  equipment_model text,
  equipment_serial text,
  software_version text,
  calibration_method text,
  calibration_date date,
  calibration_reference text,
  frequency_min numeric,
  frequency_max numeric,
  frequency_unit text,
  dut_description text,
  setup_description text,
  reference_plane text,
  port_configuration jsonb not null default '{}'::jsonb check (jsonb_typeof(port_configuration) = 'object'),
  environment jsonb not null default '{}'::jsonb check (jsonb_typeof(environment) = 'object'),
  test_settings jsonb not null default '{}'::jsonb check (jsonb_typeof(test_settings) = 'object'),
  summary text,
  verified_at timestamptz,
  published_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_revision_id, id),
  constraint test_runs_title_nonempty check (length(trim(title)) > 0),
  constraint test_runs_type_nonempty check (length(trim(test_type)) > 0),
  constraint test_runs_frequency_pair check (
    (frequency_min is null and frequency_max is null and frequency_unit is null)
    or (frequency_min is not null and frequency_max is not null and frequency_unit is not null and frequency_min >= 0 and frequency_max >= frequency_min)
  ),
  constraint test_runs_verified_timestamp check (status not in ('verified', 'published') or verified_at is not null),
  constraint test_runs_published_timestamp check (status <> 'published' or (published_at is not null and tested_at is not null))
);

create table public.test_results (
  id uuid primary key default gen_random_uuid(),
  test_run_id uuid not null references public.test_runs(id) on delete restrict,
  metric_definition_id uuid references public.metric_definitions(id) on delete restrict,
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
  conditions jsonb not null default '{}'::jsonb check (jsonb_typeof(conditions) = 'object'),
  notes text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  constraint test_results_frequency_pair check (
    (frequency_min is null and frequency_max is null and frequency_unit is null)
    or (frequency_min is not null and frequency_max is not null and frequency_unit is not null and frequency_min >= 0 and frequency_max >= frequency_min)
  ),
  constraint test_results_value_shape check (
    (result_kind = 'scalar' and value_numeric is not null and min_value is null and max_value is null and value_text is null and passed is null)
    or (result_kind = 'range' and min_value is not null and max_value is not null and min_value <= max_value and value_numeric is null and value_text is null and passed is null)
    or (result_kind = 'pass_fail' and passed is not null and value_numeric is null and min_value is null and max_value is null and value_text is null)
    or (result_kind = 'text' and value_text is not null and value_numeric is null and min_value is null and max_value is null and passed is null)
    or (result_kind = 'curve' and value_numeric is null and min_value is null and max_value is null and value_text is null and passed is null)
  )
);

-- ---------- DYNAMIC FILE CATEGORIES ----------
create table public.file_category_definitions (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  is_active boolean not null default true,
  is_public boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint file_category_code_format check (code ~ '^[a-z][a-z0-9_]*$')
);

create table public.file_category_translations (
  file_category_id uuid not null references public.file_category_definitions(id) on delete cascade,
  locale text not null check (locale ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  label text not null check (length(trim(label)) > 0),
  description text,
  primary key (file_category_id, locale)
);

-- ---------- PRODUCT MEDIA AND TECHNICAL FILES ----------
create table public.product_media (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete restrict,
  product_revision_id uuid,
  storage_bucket text not null,
  storage_path text not null,
  media_type text not null default 'image' check (media_type in ('image', 'diagram', 'drawing', 'video_thumbnail', 'other')),
  alt_text text,
  caption text,
  is_cover boolean not null default false,
  sort_order integer not null default 0,
  status public.record_status not null default 'draft',
  uploaded_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (storage_bucket, storage_path),
  foreign key (product_id, product_revision_id)
    references public.product_revisions(product_id, id) on delete restrict,
  constraint product_media_path_nonempty check (length(trim(storage_path)) > 0),
  constraint product_media_bucket_status_match check (
    (status = 'draft' and storage_bucket = 'product-staging')
    or (status = 'published' and storage_bucket = 'product-public')
    or status = 'archived'
  )
);
create unique index product_media_one_cover_uidx
  on public.product_media(product_id) where is_cover = true and status = 'published';

create table public.product_files (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete restrict,
  product_revision_id uuid,
  test_run_id uuid,
  file_category_id uuid not null references public.file_category_definitions(id) on delete restrict,
  title text not null,
  description text,
  storage_bucket text not null,
  storage_path text not null,
  original_filename text not null,
  mime_type text,
  file_format text,
  model_method text,
  model_version text,
  network_parameter_type text,
  touchstone_version text,
  reference_plane text,
  port_map jsonb not null default '{}'::jsonb check (jsonb_typeof(port_map) = 'object'),
  size_bytes bigint,
  checksum_sha256 text,
  version_label text,
  locale text check (locale is null or locale ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  access_level public.visibility_level not null default 'internal',
  status public.record_status not null default 'draft',
  is_featured boolean not null default false,
  sort_order integer not null default 0,
  applicable_frequency_min_hz numeric,
  applicable_frequency_max_hz numeric,
  port_count smallint,
  reference_impedance_ohm numeric,
  compatible_software text[] not null default '{}',
  technical_metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(technical_metadata) = 'object'),
  uploaded_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (storage_bucket, storage_path),
  foreign key (product_id, product_revision_id)
    references public.product_revisions(product_id, id) on delete restrict,
  foreign key (product_revision_id, test_run_id)
    references public.test_runs(product_revision_id, id) on delete restrict,
  constraint product_files_test_run_needs_revision check (test_run_id is null or product_revision_id is not null),
  constraint product_files_title_nonempty check (length(trim(title)) > 0),
  constraint product_files_filename_nonempty check (length(trim(original_filename)) > 0),
  constraint product_files_path_nonempty check (length(trim(storage_path)) > 0),
  constraint product_files_bucket_access_status_match check (
    (status = 'draft' and storage_bucket = 'product-staging')
    or (status = 'published' and access_level = 'public' and storage_bucket = 'product-public')
    or (status = 'published' and access_level in ('request', 'internal') and storage_bucket = 'product-private')
    or status = 'archived'
  ),
  constraint product_files_size_nonnegative check (size_bytes is null or size_bytes >= 0),
  constraint product_files_checksum_format check (checksum_sha256 is null or checksum_sha256 ~ '^[a-f0-9]{64}$'),
  constraint product_files_frequency_pair check (
    (applicable_frequency_min_hz is null and applicable_frequency_max_hz is null)
    or (applicable_frequency_min_hz is not null and applicable_frequency_max_hz is not null and applicable_frequency_min_hz >= 0 and applicable_frequency_max_hz >= applicable_frequency_min_hz)
  ),
  constraint product_files_port_count_positive check (port_count is null or port_count > 0),
  constraint product_files_reference_impedance_positive check (reference_impedance_ohm is null or reference_impedance_ohm > 0)
);

create or replace function public.validate_product_asset_publication()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_product_status public.product_status;
  v_revision_public boolean;
begin
  select p.status into v_product_status from public.products p where p.id = new.product_id;
  if new.status = 'published' and v_product_status <> 'published' then
    raise exception 'Product assets cannot be published while the product is not published';
  end if;
  if new.product_revision_id is not null then
    select pr.is_public into v_revision_public from public.product_revisions pr where pr.id = new.product_revision_id;
    if new.status = 'published' and not coalesce(v_revision_public, false) then
      raise exception 'Published revision-specific assets require a public product revision';
    end if;
  end if;
  return new;
end;
$$;
create trigger trg_validate_product_media_publication
before insert or update on public.product_media
for each row execute function public.validate_product_asset_publication();
create trigger trg_validate_product_file_publication
before insert or update on public.product_files
for each row execute function public.validate_product_asset_publication();

-- A curve result can be linked to one or more plot/raw-data/report files.
create table public.test_result_files (
  test_result_id uuid not null references public.test_results(id) on delete cascade,
  product_file_id uuid not null references public.product_files(id) on delete restrict,
  artifact_role text not null default 'plot' check (artifact_role in ('plot', 'raw_data', 'report', 'other')),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  primary key (test_result_id, product_file_id)
);

create or replace function public.validate_test_result_file_link()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_result_run uuid;
  v_file_run uuid;
begin
  select tr.test_run_id into v_result_run
  from public.test_results tr where tr.id = new.test_result_id;
  select pf.test_run_id into v_file_run
  from public.product_files pf where pf.id = new.product_file_id;
  if v_file_run is null or v_result_run is distinct from v_file_run then
    raise exception 'Test result attachment must belong to the same test run';
  end if;
  return new;
end;
$$;
create trigger trg_validate_test_result_file_link
before insert or update on public.test_result_files
for each row execute function public.validate_test_result_file_link();

create or replace function public.guard_unpublished_test_result_change()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_old_run_id uuid;
  v_new_run_id uuid;
  v_status public.test_run_status;
begin
  if tg_table_name = 'test_results' then
    if tg_op <> 'INSERT' then v_old_run_id := old.test_run_id; end if;
    if tg_op <> 'DELETE' then v_new_run_id := new.test_run_id; end if;
  else
    if tg_op <> 'INSERT' then
      select tr.test_run_id into v_old_run_id from public.test_results tr where tr.id = old.test_result_id;
    end if;
    if tg_op <> 'DELETE' then
      select tr.test_run_id into v_new_run_id from public.test_results tr where tr.id = new.test_result_id;
    end if;
  end if;

  if v_old_run_id is not null then
    select run.status into v_status from public.test_runs run where run.id = v_old_run_id;
    if v_status = 'published' then
      raise exception 'Published test records are immutable; create a new test run for corrections';
    end if;
  end if;
  if v_new_run_id is not null then
    select run.status into v_status from public.test_runs run where run.id = v_new_run_id;
    if v_status = 'published' then
      raise exception 'Published test records are immutable; create a new test run for corrections';
    end if;
  end if;

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;
create trigger trg_guard_test_result_change
before insert or update or delete on public.test_results
for each row execute function public.guard_unpublished_test_result_change();
create trigger trg_guard_test_result_file_change
before insert or update or delete on public.test_result_files
for each row execute function public.guard_unpublished_test_result_change();

create or replace function public.validate_test_run_publication()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status = 'published' then
    if new.tested_at is null or new.verified_at is null or new.published_at is null then
      raise exception 'Published test run requires tested_at, verified_at and published_at';
    end if;
    if new.visibility = 'public' and not exists (
      select 1 from public.product_revisions r
      join public.products p on p.id = r.product_id
      where r.id = new.product_revision_id and r.is_public = true and p.status = 'published'
    ) then
      raise exception 'A public test run requires a public revision of a published product';
    end if;
    if new.visibility = 'public' and exists (
      select 1 from public.test_results result
      where result.test_run_id = new.id and result.result_kind = 'curve'
        and not exists (
          select 1 from public.test_result_files trf
          join public.product_files pf on pf.id = trf.product_file_id
          where trf.test_result_id = result.id
            and pf.status = 'published' and pf.access_level in ('public', 'request')
        )
    ) then
      raise exception 'Every public curve result requires at least one published public/request-access attachment';
    end if;
  end if;
  return new;
end;
$$;
create trigger trg_validate_test_run_publication
before insert or update of status, visibility on public.test_runs
for each row execute function public.validate_test_run_publication();

-- ---------- INQUIRIES AND FILE ACCESS WORKFLOW ----------
create table public.inquiries (
  id uuid primary key default gen_random_uuid(),
  product_id uuid references public.products(id) on delete set null,
  product_revision_id uuid,
  name text not null check (length(trim(name)) > 0),
  company text,
  country_region text,
  email text not null check (email ~* '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'),
  phone text,
  message text not null check (length(trim(message)) >= 5),
  status public.inquiry_status not null default 'new',
  internal_note text,
  source_page text,
  handled_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (product_id, product_revision_id)
    references public.product_revisions(product_id, id) on delete set null,
  constraint inquiries_revision_needs_product check (product_revision_id is null or product_id is not null)
);

create table public.file_access_requests (
  id uuid primary key default gen_random_uuid(),
  product_file_id uuid not null references public.product_files(id) on delete restrict,
  requester_name text not null check (length(trim(requester_name)) > 0),
  company text,
  country_region text,
  email text not null check (email ~* '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'),
  purpose text not null check (length(trim(purpose)) >= 5),
  status public.file_request_status not null default 'pending',
  internal_note text,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  expires_at timestamptz,
  fulfilled_at timestamptz,
  created_at timestamptz not null default now()
);

create or replace function public.validate_file_access_request()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if not exists (
      select 1
      from public.product_files pf
      join public.products p on p.id = pf.product_id
      where pf.id = new.product_file_id
        and pf.status = 'published'
        and pf.access_level = 'request'
        and p.status = 'published'
        and (pf.product_revision_id is null or exists (
          select 1 from public.product_revisions r
          where r.id = pf.product_revision_id and r.is_public = true and r.status in ('released', 'superseded')
        ))
    ) then
      raise exception 'Only published request-access files can receive access requests';
    end if;
  elsif new.product_file_id is distinct from old.product_file_id or new.status = 'approved' then
    if not exists (
      select 1
      from public.product_files pf
      join public.products p on p.id = pf.product_id
      where pf.id = new.product_file_id
        and pf.status = 'published'
        and pf.access_level = 'request'
        and p.status = 'published'
        and (pf.product_revision_id is null or exists (
          select 1 from public.product_revisions r
          where r.id = pf.product_revision_id and r.is_public = true and r.status in ('released', 'superseded')
        ))
    ) then
      raise exception 'Only published request-access files can be approved for access';
    end if;
  end if;
  return new;
end;
$$;
create trigger trg_validate_file_access_request
before insert or update of product_file_id, status on public.file_access_requests
for each row execute function public.validate_file_access_request();

-- Store only a SHA-256 hash of the one-time/limited-use bearer token; never store the raw token.
create table public.file_access_grants (
  id uuid primary key default gen_random_uuid(),
  file_access_request_id uuid not null references public.file_access_requests(id) on delete restrict,
  token_hash text not null unique check (token_hash ~ '^[a-f0-9]{64}$'),
  expires_at timestamptz not null,
  max_downloads integer not null default 3 check (max_downloads > 0),
  download_count integer not null default 0 check (download_count >= 0),
  last_download_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz not null default now(),
  constraint file_access_grants_download_limit check (download_count <= max_downloads)
);

create or replace function public.validate_file_access_grant()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.file_access_requests far
    where far.id = new.file_access_request_id
      and far.status = 'approved'
      and (far.expires_at is null or far.expires_at > now())
      and new.expires_at > now()
  ) then
    raise exception 'A download grant requires an approved, unexpired file request';
  end if;
  return new;
end;
$$;
create trigger trg_validate_file_access_grant
before insert or update of file_access_request_id, expires_at on public.file_access_grants
for each row execute function public.validate_file_access_grant();

-- Atomically consume one approved download. Only the trusted server role may execute this function.
create or replace function public.consume_file_access_grant(p_token_hash text)
returns table (product_file_id uuid, storage_bucket text, storage_path text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_grant_id uuid;
  v_request_id uuid;
  v_file_id uuid;
  v_bucket text;
  v_path text;
  v_count integer;
  v_max integer;
begin
  select g.id, far.id, pf.id, pf.storage_bucket, pf.storage_path, g.download_count, g.max_downloads
    into v_grant_id, v_request_id, v_file_id, v_bucket, v_path, v_count, v_max
  from public.file_access_grants g
  join public.file_access_requests far on far.id = g.file_access_request_id
  join public.product_files pf on pf.id = far.product_file_id
  join public.products p on p.id = pf.product_id
  where g.token_hash = p_token_hash
    and g.revoked_at is null
    and g.expires_at > now()
    and g.download_count < g.max_downloads
    and far.status = 'approved'
    and (far.expires_at is null or far.expires_at > now())
    and pf.status = 'published'
    and pf.access_level = 'request'
    and p.status = 'published'
    and (pf.product_revision_id is null or exists (
      select 1 from public.product_revisions r
      where r.id = pf.product_revision_id and r.is_public = true and r.status in ('released', 'superseded')
    ))
  for update of g, far, pf, p;

  if not found then
    raise exception 'Download grant is invalid, expired, revoked, or exhausted';
  end if;

  update public.file_access_grants
    set download_count = download_count + 1, last_download_at = now()
    where id = v_grant_id;

  if v_count + 1 >= v_max then
    update public.file_access_requests
      set status = 'fulfilled', fulfilled_at = now()
      where id = v_request_id;
  end if;

  return query select v_file_id, v_bucket, v_path;
end;
$$;
revoke all on function public.consume_file_access_grant(text) from public, anon, authenticated;
grant execute on function public.consume_file_access_grant(text) to service_role;

-- ---------- HOMEPAGE MODULES AND SITE SETTINGS ----------
create table public.homepage_sections (
  id uuid primary key default gen_random_uuid(),
  section_key text not null unique,
  section_type public.homepage_section_type not null,
  is_enabled boolean not null default false,
  sort_order integer not null default 0,
  config jsonb not null default '{}'::jsonb check (jsonb_typeof(config) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint homepage_section_key_format check (section_key ~ '^[a-z][a-z0-9_-]*$')
);

create table public.homepage_section_translations (
  homepage_section_id uuid not null references public.homepage_sections(id) on delete cascade,
  locale text not null check (locale ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  title text,
  subtitle text,
  body text,
  button_label text,
  button_url text,
  primary key (homepage_section_id, locale)
);

create table public.homepage_section_products (
  homepage_section_id uuid not null references public.homepage_sections(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete restrict,
  sort_order integer not null default 0,
  primary key (homepage_section_id, product_id)
);

create table public.site_settings (
  setting_key text primary key,
  setting_value jsonb not null default '{}'::jsonb check (jsonb_typeof(setting_value) = 'object'),
  is_public boolean not null default false,
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now(),
  constraint site_settings_key_format check (setting_key ~ '^[a-z][a-z0-9_.-]*$')
);

-- ---------- BUSINESS INTEGRITY TRIGGERS ----------
create or replace function public.validate_product_revision_release()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_missing_code text;
begin
  if tg_op = 'INSERT' and new.status = 'superseded' then
    raise exception 'A new product revision cannot be inserted as superseded';
  end if;
  if tg_op = 'UPDATE' then
    if old.status = 'superseded' and new.status <> 'superseded' then
      raise exception 'Superseded product revisions are terminal and cannot be reopened';
    end if;
    if old.status = 'released' and new.status = 'draft' then
      raise exception 'Released product revisions cannot return to draft';
    end if;
    if old.status = 'draft' and new.status = 'superseded' then
      raise exception 'A draft product revision must be released before it can be superseded';
    end if;
    if new.status = 'released' and old.status <> 'draft' then
      return new;
    end if;
  end if;
  if new.status = 'released' then
    select sd.code into v_missing_code
    from public.spec_definitions sd
    where sd.is_active = true and sd.is_required = true
      and (sd.category_id is null or exists (
        select 1 from public.product_categories pc
        where pc.product_id = new.product_id and pc.category_id = sd.category_id
      ))
      and not exists (
        select 1 from public.product_spec_values psv
        where psv.product_revision_id = new.id and psv.spec_definition_id = sd.id
      )
    limit 1;
    if v_missing_code is not null then
      raise exception 'Required product specification is missing: %', v_missing_code;
    end if;
  end if;
  return new;
end;
$$;
create trigger trg_validate_product_revision_release
before insert or update of status on public.product_revisions
for each row execute function public.validate_product_revision_release();

create or replace function public.validate_product_publication()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_revision_id uuid;
  v_missing_code text;
begin
  if new.status = 'published' then
    if not exists (
      select 1 from public.product_translations pt
      where pt.product_id = new.id and pt.locale = 'zh-CN' and length(trim(pt.name)) > 0
    ) then
      raise exception 'A published product requires a non-empty zh-CN product name';
    end if;
    select pr.id into v_revision_id
    from public.product_revisions pr
    where pr.product_id = new.id and pr.is_current = true and pr.status = 'released' and pr.is_public = true;
    if v_revision_id is null then
      raise exception 'A published product requires one current, released, public revision';
    end if;
    select sd.code into v_missing_code
    from public.spec_definitions sd
    where sd.is_active = true and sd.is_required = true
      and (sd.category_id is null or exists (
        select 1 from public.product_categories pc
        where pc.product_id = new.id and pc.category_id = sd.category_id
      ))
      and not exists (
        select 1 from public.product_spec_values psv
        where psv.product_revision_id = v_revision_id and psv.spec_definition_id = sd.id
      )
    limit 1;
    if v_missing_code is not null then
      raise exception 'Required product specification is missing: %', v_missing_code;
    end if;
  end if;
  return new;
end;
$$;
create trigger trg_validate_product_publication
before insert or update of status on public.products
for each row execute function public.validate_product_publication();

create or replace function public.assert_published_product_has_current_revision()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_product_id uuid;
begin
  if tg_op = 'DELETE' then
    v_product_id := old.product_id;
  else
    v_product_id := new.product_id;
  end if;
  if exists (select 1 from public.products p where p.id = v_product_id and p.status = 'published')
     and not exists (
       select 1 from public.product_revisions pr
       where pr.product_id = v_product_id and pr.is_current = true and pr.status = 'released' and pr.is_public = true
     ) then
    raise exception 'Published product % must retain one current, released, public revision', v_product_id;
  end if;
  return null;
end;
$$;
create constraint trigger trg_product_revision_current_consistency
 after insert or update or delete on public.product_revisions
 deferrable initially deferred
 for each row execute function public.assert_published_product_has_current_revision();

create or replace function public.protect_published_product_translation()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_product_id uuid;
begin
  if tg_op = 'DELETE' then
    v_product_id := old.product_id;
  else
    v_product_id := new.product_id;
  end if;
  if exists (select 1 from public.products p where p.id = v_product_id and p.status = 'published')
     and not exists (
       select 1 from public.product_translations pt
       where pt.product_id = v_product_id and pt.locale = 'zh-CN' and length(trim(pt.name)) > 0
     ) then
    raise exception 'Published product must retain a non-empty zh-CN translation';
  end if;
  return null;
end;
$$;
create constraint trigger trg_product_translation_required
 after insert or update or delete on public.product_translations
 deferrable initially deferred
 for each row execute function public.protect_published_product_translation();

-- ---------- UPDATED_AT TRIGGERS ----------
create trigger trg_admin_users_updated_at before update on public.admin_users for each row execute function public.set_updated_at();
create trigger trg_categories_updated_at before update on public.categories for each row execute function public.set_updated_at();
create trigger trg_products_updated_at before update on public.products for each row execute function public.set_updated_at();
create trigger trg_product_revisions_updated_at before update on public.product_revisions for each row execute function public.set_updated_at();
create trigger trg_spec_definitions_updated_at before update on public.spec_definitions for each row execute function public.set_updated_at();
create trigger trg_product_spec_values_updated_at before update on public.product_spec_values for each row execute function public.set_updated_at();
create trigger trg_metric_definitions_updated_at before update on public.metric_definitions for each row execute function public.set_updated_at();
create trigger trg_product_performance_specs_updated_at before update on public.product_performance_specs for each row execute function public.set_updated_at();
create trigger trg_test_runs_updated_at before update on public.test_runs for each row execute function public.set_updated_at();
create trigger trg_file_category_definitions_updated_at before update on public.file_category_definitions for each row execute function public.set_updated_at();
create trigger trg_product_files_updated_at before update on public.product_files for each row execute function public.set_updated_at();
create trigger trg_inquiries_updated_at before update on public.inquiries for each row execute function public.set_updated_at();
create trigger trg_homepage_sections_updated_at before update on public.homepage_sections for each row execute function public.set_updated_at();
create trigger trg_site_settings_updated_at before update on public.site_settings for each row execute function public.set_updated_at();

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
create index test_result_files_file_idx on public.test_result_files(product_file_id);
create index inquiries_status_created_idx on public.inquiries(status, created_at desc);
create index inquiries_product_idx on public.inquiries(product_id, created_at desc);
create index file_access_requests_status_created_idx on public.file_access_requests(status, created_at desc);
create index file_access_grants_request_expiry_idx on public.file_access_grants(file_access_request_id, expires_at);
create index homepage_sections_enabled_sort_idx on public.homepage_sections(is_enabled, sort_order);

-- ---------- RLS: ENABLE ON EVERY PUBLIC TABLE ----------
do $$
declare
  t text;
begin
  foreach t in array array[
    'admin_users', 'categories', 'category_translations', 'products', 'product_translations',
    'product_categories', 'product_revisions', 'spec_definitions', 'spec_definition_translations',
    'product_spec_values', 'metric_definitions', 'metric_definition_translations',
    'product_performance_specs', 'test_runs', 'test_results', 'file_category_definitions',
    'file_category_translations', 'product_media', 'product_files', 'test_result_files',
    'inquiries', 'file_access_requests', 'file_access_grants', 'homepage_sections',
    'homepage_section_translations', 'homepage_section_products', 'site_settings'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format(
      'create policy admin_all on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())',
      t
    );
  end loop;
end $$;

-- ---------- PUBLIC READ POLICIES ----------
-- Keep policies simple and avoid recursive policy dependencies between parent/child tables.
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
  exists (select 1 from public.products p where p.id = product_id and p.status = 'published')
  and exists (select 1 from public.categories c where c.id = category_id and c.is_active = true)
);
create policy public_read_public_revisions on public.product_revisions
for select to anon, authenticated using (
  is_public = true and status in ('released', 'superseded')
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
    where r.id = product_revision_id and r.is_public = true and r.status in ('released', 'superseded')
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
    where r.id = product_revision_id and r.is_public = true and r.status in ('released', 'superseded') and p.status = 'published'
  )
);
create policy public_read_published_test_runs on public.test_runs
for select to anon, authenticated using (
  status = 'published' and visibility = 'public'
  and exists (
    select 1 from public.product_revisions r join public.products p on p.id = r.product_id
    where r.id = product_revision_id and r.is_public = true and p.status = 'published'
  )
);
create policy public_read_results_for_public_runs on public.test_results
for select to anon, authenticated using (
  exists (select 1 from public.test_runs tr where tr.id = test_run_id and tr.status = 'published' and tr.visibility = 'public')
);
create policy public_read_active_file_categories on public.file_category_definitions
for select to anon, authenticated using (is_active = true and is_public = true);
create policy public_read_file_category_translations on public.file_category_translations
for select to anon, authenticated using (
  exists (select 1 from public.file_category_definitions fcd where fcd.id = file_category_id and fcd.is_active = true and fcd.is_public = true)
);
create policy public_read_published_product_media on public.product_media
for select to anon, authenticated using (
  status = 'published' and storage_bucket = 'product-public'
  and exists (select 1 from public.products p where p.id = product_id and p.status = 'published')
  and (product_revision_id is null or exists (select 1 from public.product_revisions r where r.id = product_revision_id and r.is_public = true))
);
create policy public_read_published_product_files on public.product_files
for select to anon, authenticated using (
  status = 'published' and access_level in ('public', 'request')
  and exists (select 1 from public.products p where p.id = product_id and p.status = 'published')
  and (product_revision_id is null or exists (select 1 from public.product_revisions r where r.id = product_revision_id and r.is_public = true))
);
create policy public_read_test_result_files on public.test_result_files
for select to anon, authenticated using (
  exists (
    select 1 from public.test_results tr
    join public.test_runs run on run.id = tr.test_run_id
    where tr.id = test_result_id and run.status = 'published' and run.visibility = 'public'
  )
  and exists (
    select 1 from public.product_files pf
    where pf.id = product_file_id and pf.status = 'published' and pf.access_level in ('public', 'request')
  )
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

-- No public INSERT/SELECT policies for inquiries, file requests, grants, or admin data.
-- Public submissions must pass through a server endpoint: Turnstile + rate limit + validation.

-- ---------- SECURITY-INVOKER PUBLIC VIEWS ----------
-- Views intentionally expose only public presentation fields. security_invoker=true means
-- underlying table grants and RLS policies are evaluated for anon/authenticated callers.
create view public.public_products with (security_invoker = true) as
select p.id, p.slug, p.model_number, p.pricing_mode, p.price_amount, p.price_min, p.price_max,
       p.currency, p.price_unit, p.price_note, p.published_at,
       pt.locale, pt.name, pt.short_description, pt.description_md, pt.seo_title, pt.seo_description
from public.products p
join public.product_translations pt on pt.product_id = p.id
where p.status = 'published';

create view public.public_categories with (security_invoker = true) as
select c.id, c.parent_id, c.slug, c.sort_order, ct.locale, ct.name, ct.description, ct.seo_title, ct.seo_description
from public.categories c
join public.category_translations ct on ct.category_id = c.id
where c.is_active = true;

create view public.public_product_revisions with (security_invoker = true) as
select id, product_id, revision_code, status, is_current, is_public, change_summary, release_date
from public.product_revisions
where is_public = true and status in ('released', 'superseded');

create view public.public_product_specs with (security_invoker = true) as
select r.product_id, r.id as product_revision_id, sd.id as spec_definition_id, sd.code, sd.data_type,
       sdt.locale, sdt.label, sdt.description, sd.default_unit, sd.is_filterable,
       v.value_text, v.value_number, v.value_boolean, v.value_json, v.value_date,
       v.value_min, v.value_max, coalesce(v.unit_override, sd.default_unit) as unit, v.notes, v.sort_order
from public.product_spec_values v
join public.product_revisions r on r.id = v.product_revision_id
join public.products p on p.id = r.product_id
join public.spec_definitions sd on sd.id = v.spec_definition_id
left join public.spec_definition_translations sdt on sdt.spec_definition_id = sd.id and sdt.locale = 'zh-CN'
where p.status = 'published' and r.is_public = true and r.status in ('released', 'superseded')
  and sd.is_active = true and sd.is_public = true;

create view public.public_product_performance_specs with (security_invoker = true) as
select r.product_id, r.id as product_revision_id, ps.id, md.code, md.metric_group, md.metric_kind, md.unit_dimension,
       mdt.locale, mdt.label, mdt.description, coalesce(ps.unit_override, md.default_unit) as unit,
       ps.requirement_kind, ps.target_value, ps.min_value, ps.max_value, ps.value_text, ps.passed,
       ps.frequency_min, ps.frequency_max, ps.frequency_unit, ps.conditions, ps.convention_note, ps.notes, ps.sort_order
from public.product_performance_specs ps
join public.product_revisions r on r.id = ps.product_revision_id
join public.products p on p.id = r.product_id
join public.metric_definitions md on md.id = ps.metric_definition_id
left join public.metric_definition_translations mdt on mdt.metric_definition_id = md.id and mdt.locale = 'zh-CN'
where p.status = 'published' and r.is_public = true and r.status in ('released', 'superseded')
  and ps.is_public = true and md.is_active = true and md.is_public = true;

create view public.public_test_runs with (security_invoker = true) as
select tr.id, r.product_id, tr.product_revision_id, tr.title, tr.test_type, tr.tested_at,
       tr.test_method, tr.test_standard, tr.equipment_manufacturer, tr.equipment_model,
       tr.calibration_method, tr.calibration_date, tr.frequency_min, tr.frequency_max,
       tr.frequency_unit, tr.dut_description, tr.setup_description, tr.reference_plane, tr.summary
from public.test_runs tr
join public.product_revisions r on r.id = tr.product_revision_id
where tr.status = 'published' and tr.visibility = 'public' and r.is_public = true;

create view public.public_test_results with (security_invoker = true) as
select run.product_revision_id, run.id as test_run_id,
       tr.id, tr.metric_definition_id, md.code as metric_code, tr.result_kind,
       tr.value_numeric, tr.min_value, tr.max_value, tr.value_text, tr.passed,
       tr.unit, tr.frequency_min, tr.frequency_max, tr.frequency_unit, tr.conditions, tr.notes, tr.sort_order
from public.test_results tr
join public.test_runs run on run.id = tr.test_run_id
left join public.metric_definitions md on md.id = tr.metric_definition_id
where run.status = 'published' and run.visibility = 'public';

create view public.public_product_media with (security_invoker = true) as
select id, product_id, product_revision_id, storage_bucket, storage_path, media_type,
       alt_text, caption, is_cover, sort_order, created_at
from public.product_media
where status = 'published' and storage_bucket = 'product-public';

create view public.public_product_files with (security_invoker = true) as
select pf.id, pf.product_id, pf.product_revision_id, pf.test_run_id,
       fcd.code as file_category, fct.locale, fct.label as file_category_label,
       pf.title, pf.description, pf.mime_type, pf.file_format, pf.size_bytes,
       pf.version_label, pf.locale as file_locale, pf.access_level, pf.is_featured, pf.sort_order, pf.created_at
from public.product_files pf
join public.file_category_definitions fcd on fcd.id = pf.file_category_id
left join public.file_category_translations fct on fct.file_category_id = fcd.id and fct.locale = 'zh-CN'
where pf.status = 'published' and pf.access_level in ('public', 'request');

create view public.public_test_result_files with (security_invoker = true) as
select trf.test_result_id, trf.product_file_id, trf.artifact_role, trf.sort_order
from public.test_result_files trf;

create view public.public_homepage_sections with (security_invoker = true) as
select hs.id, hs.section_key, hs.section_type, hs.sort_order, hs.config,
       hst.locale, hst.title, hst.subtitle, hst.body, hst.button_label, hst.button_url
from public.homepage_sections hs
left join public.homepage_section_translations hst on hst.homepage_section_id = hs.id
where hs.is_enabled = true;

create view public.public_homepage_section_products with (security_invoker = true) as
select hsp.homepage_section_id, hsp.product_id, hsp.sort_order
from public.homepage_section_products hsp;

create view public.public_site_settings with (security_invoker = true) as
select setting_key, setting_value, updated_at
from public.site_settings where is_public = true;

-- ---------- STORAGE BUCKETS ----------
-- 50 MiB is the initial free-plan-safe baseline. Increase only after checking the project's
-- global Storage limit and plan. Draft uploads go to a private staging bucket.
insert into storage.buckets (id, name, public, file_size_limit)
values
  ('product-public', 'product-public', true, 52428800),
  ('product-private', 'product-private', false, 52428800),
  ('product-staging', 'product-staging', false, 52428800)
on conflict (id) do update set file_size_limit = excluded.file_size_limit;

create policy public_read_product_public_bucket on storage.objects
for select to anon, authenticated using (bucket_id = 'product-public');
create policy admin_manage_product_buckets on storage.objects
for all to authenticated
using (bucket_id in ('product-public', 'product-private', 'product-staging') and public.is_admin())
with check (bucket_id in ('product-public', 'product-private', 'product-staging') and public.is_admin());

-- ---------- GRANTS ----------
-- Public API roles receive SELECT only on presentation columns. No browser-side table writes.
-- Admin CRUD uses server routes with a server-only secret after checking the Auth session + admin_users.
grant usage on schema public to anon, authenticated, service_role;

grant select (id, parent_id, slug, sort_order, is_active) on public.categories to anon, authenticated;
grant select (category_id, locale, name, description, seo_title, seo_description) on public.category_translations to anon, authenticated;
grant select (id, slug, model_number, status, pricing_mode, price_amount, price_min, price_max, currency, price_unit, price_note, published_at) on public.products to anon, authenticated;
grant select (product_id, locale, name, short_description, description_md, seo_title, seo_description) on public.product_translations to anon, authenticated;
grant select (product_id, category_id, is_primary) on public.product_categories to anon, authenticated;
grant select (id, product_id, revision_code, status, is_current, is_public, change_summary, release_date) on public.product_revisions to anon, authenticated;
grant select (id, category_id, code, data_type, default_unit, is_filterable, is_public, is_active) on public.spec_definitions to anon, authenticated;
grant select (spec_definition_id, locale, label, description, placeholder) on public.spec_definition_translations to anon, authenticated;
grant select (id, product_revision_id, spec_definition_id, value_text, value_number, value_boolean, value_json, value_date, value_min, value_max, unit_override, notes, sort_order) on public.product_spec_values to anon, authenticated;
grant select (id, code, metric_group, metric_kind, default_unit, unit_dimension, is_active, is_public) on public.metric_definitions to anon, authenticated;
grant select (metric_definition_id, locale, label, description) on public.metric_definition_translations to anon, authenticated;
grant select (id, product_revision_id, metric_definition_id, requirement_kind, target_value, min_value, max_value, value_text, passed, unit_override, frequency_min, frequency_max, frequency_unit, conditions, convention_note, is_public, sort_order, notes) on public.product_performance_specs to anon, authenticated;
grant select (id, product_revision_id, title, test_type, status, visibility, tested_at, test_method, test_standard, equipment_manufacturer, equipment_model, calibration_method, calibration_date, frequency_min, frequency_max, frequency_unit, dut_description, setup_description, reference_plane, summary, published_at) on public.test_runs to anon, authenticated;
grant select (id, test_run_id, metric_definition_id, result_kind, value_numeric, min_value, max_value, value_text, passed, unit, frequency_min, frequency_max, frequency_unit, conditions, notes, sort_order) on public.test_results to anon, authenticated;
grant select (id, code, is_active, is_public, sort_order) on public.file_category_definitions to anon, authenticated;
grant select (file_category_id, locale, label, description) on public.file_category_translations to anon, authenticated;
grant select (id, product_id, product_revision_id, storage_bucket, storage_path, media_type, alt_text, caption, is_cover, sort_order, status, created_at) on public.product_media to anon, authenticated;
-- Intentionally omit storage_bucket, storage_path, original_filename, checksum, uploader and technical_metadata.
grant select (id, product_id, product_revision_id, test_run_id, file_category_id, title, description, mime_type, file_format, size_bytes, version_label, locale, access_level, status, is_featured, sort_order, created_at) on public.product_files to anon, authenticated;
grant select (test_result_id, product_file_id, artifact_role, sort_order) on public.test_result_files to anon, authenticated;
grant select (id, section_key, section_type, is_enabled, sort_order, config) on public.homepage_sections to anon, authenticated;
grant select (homepage_section_id, locale, title, subtitle, body, button_label, button_url) on public.homepage_section_translations to anon, authenticated;
grant select (homepage_section_id, product_id, sort_order) on public.homepage_section_products to anon, authenticated;
grant select (setting_key, setting_value, is_public, updated_at) on public.site_settings to anon, authenticated;

grant select on public.public_products, public.public_categories, public.public_product_revisions,
  public.public_product_specs, public.public_product_performance_specs, public.public_test_runs,
  public.public_test_results, public.public_product_media, public.public_product_files,
  public.public_test_result_files, public.public_homepage_sections,
  public.public_homepage_section_products, public.public_site_settings
  to anon, authenticated;

grant all privileges on all tables in schema public to service_role;

-- First-admin bootstrap (run manually after creating the Auth user; never commit a real UUID):
-- insert into public.admin_users (user_id, role) values ('AUTH_USER_UUID_HERE', 'super_admin');

-- Public form submission architecture:
-- Browser -> Astro/Cloudflare Worker API -> Turnstile verification + rate limiting + Zod validation
-- -> service-role insert. The service-role secret must never enter browser code.
-- Private download architecture:
-- Admin approves a request -> server creates random token, stores SHA-256(token) only,
-- and returns/sends a short-lived download URL. Server verifies token hash, expiry, revocation,
-- and max_downloads before creating a signed URL for product-private.

commit;
