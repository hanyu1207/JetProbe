-- V0.4: remove project-default broad grants on the JetProbe-owned relations.
-- No tables/data/policies are dropped and service_role privileges are retained.
-- Existing public presentation columns and views are re-granted explicitly.
-- Restricts only these application relations, not unrelated schemas or tables.
begin;

revoke all privileges on table
  public.admin_users,
  public.categories,
  public.category_translations,
  public.products,
  public.product_translations,
  public.product_categories,
  public.product_revisions,
  public.spec_definitions,
  public.spec_definition_translations,
  public.product_spec_values,
  public.metric_definitions,
  public.metric_definition_translations,
  public.product_performance_specs,
  public.test_runs,
  public.test_results,
  public.file_category_definitions,
  public.file_category_translations,
  public.product_media,
  public.product_files,
  public.test_result_files,
  public.inquiries,
  public.file_access_requests,
  public.file_access_grants,
  public.homepage_sections,
  public.homepage_section_translations,
  public.homepage_section_products,
  public.site_settings,
  public.public_products,
  public.public_categories,
  public.public_product_revisions,
  public.public_product_specs,
  public.public_product_performance_specs,
  public.public_test_runs,
  public.public_test_results,
  public.public_product_media,
  public.public_product_files,
  public.public_test_result_files,
  public.public_homepage_sections,
  public.public_homepage_section_products,
  public.public_site_settings
from public, anon, authenticated;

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

-- V0.3 server-only audit fields remain excluded from the browser columns above.
-- RLS continues to enforce row visibility. Future migrations must explicitly grant only necessary access.
commit;
