-- Catalog operation v0.2: atomic category / parameter-template persistence.
-- Apply after 202612160001. No data seeded; no real categories are invented.
begin;
create function public.admin_save_category(
  p_id uuid, p_name text, p_slug text, p_description text, p_sort_order integer, p_is_active boolean
) returns uuid language plpgsql security invoker set search_path = '' as $$
declare v_id uuid;
begin
  if p_name is null or char_length(btrim(p_name)) not between 1 and 120
    or p_slug is null or char_length(p_slug)>100 or p_slug !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'
    or char_length(p_description)>2000 or p_sort_order is null or abs(p_sort_order::bigint)>1000000 or p_is_active is null then
    raise exception using errcode='22023', message='Invalid category fields';
  end if;
  if p_id is null then
    insert into public.categories(slug,sort_order,is_active) values(p_slug,p_sort_order,p_is_active) returning id into v_id;
  else
    update public.categories set slug=p_slug,sort_order=p_sort_order,is_active=p_is_active where id=p_id returning id into v_id;
    if not found then raise exception using errcode='22023',message='Category not found'; end if;
  end if;
  insert into public.category_translations(category_id,locale,name,description)
  values(v_id,'zh-CN',btrim(p_name),p_description)
  on conflict(category_id,locale) do update set name=excluded.name,description=excluded.description;
  return v_id;
end $$;

create function public.admin_save_spec_definition(
 p_id uuid,p_category_id uuid,p_code text,p_data_type public.spec_value_type,p_label text,
 p_description text,p_default_unit text,p_options jsonb,p_sort_order integer,
 p_is_required boolean,p_is_public boolean,p_is_active boolean
) returns uuid language plpgsql security invoker set search_path='' as $$
declare v_id uuid; v_old public.spec_definitions%rowtype; v_count integer;
begin
  if p_code is null or char_length(p_code)>100 or p_code !~ '^[a-z][a-z0-9_]*$'
     or p_data_type is null or p_label is null or char_length(btrim(p_label)) not between 1 and 120
     or char_length(p_description)>2000 or char_length(p_default_unit)>32
     or p_sort_order is null or abs(p_sort_order::bigint)>1000000
     or p_is_required is null or p_is_public is null or p_is_active is null
     or p_options is null or jsonb_typeof(p_options)<>'array' then
    raise exception using errcode='22023',message='Invalid specification fields';
  end if;
  v_count:=jsonb_array_length(p_options);
  if p_data_type in ('single_select','multi_select') then
    if v_count not between 1 and 100
      or exists(select 1 from jsonb_array_elements(p_options) as opt(value) where jsonb_typeof(value)<>'string' or char_length(btrim(value#>>'{}')) not between 1 and 100)
      or (select count(distinct btrim(value#>>'{}')) from jsonb_array_elements(p_options) as opt(value))<>v_count then
      raise exception using errcode='22023',message='Invalid specification options';
    end if;
  elsif v_count<>0 then
    raise exception using errcode='22023',message='Options are only allowed for choice fields';
  end if;
  if p_id is null then
    if p_category_id is not null and not exists(select 1 from public.categories where id=p_category_id and is_active) then
      raise exception using errcode='22023',message='Category must be active';
    end if;
    insert into public.spec_definitions(category_id,code,data_type,default_unit,options,sort_order,is_required,is_public,is_active)
      values(p_category_id,p_code,p_data_type,p_default_unit,p_options,p_sort_order,p_is_required,p_is_public,p_is_active) returning id into v_id;
  else
    select * into v_old from public.spec_definitions where id=p_id for update;
    if not found then raise exception using errcode='22023',message='Specification not found'; end if;
    -- Preserve the meaning of historical product values. Create a new definition for these changes.
    if v_old.category_id is distinct from p_category_id or v_old.code is distinct from p_code or
       v_old.data_type is distinct from p_data_type or v_old.default_unit is distinct from p_default_unit or
       v_old.options is distinct from p_options then
      raise exception using errcode='22023',message='Specification identity, type, unit and options are immutable';
    end if;
    update public.spec_definitions set sort_order=p_sort_order,is_required=p_is_required,is_public=p_is_public,is_active=p_is_active
    where id=p_id returning id into v_id;
  end if;
  insert into public.spec_definition_translations(spec_definition_id,locale,label,description)
  values(v_id,'zh-CN',btrim(p_label),p_description)
  on conflict(spec_definition_id,locale) do update set label=excluded.label,description=excluded.description;
  return v_id;
end $$;

-- Explicitly revoke default table-level write privileges on catalog tables.
-- Supabase project default privileges may vary; do not rely on grants being absent.
revoke insert, update, delete, truncate, references, trigger
  on public.categories,public.category_translations,public.spec_definitions,public.spec_definition_translations
  from public,anon,authenticated;

-- Keep the baseline server-only write model. Astro /admin routes already authenticate
-- via middleware and check active admin_users. Neither anon nor authenticated can execute these RPCs.
revoke all on function public.admin_save_category(uuid,text,text,text,integer,boolean) from public,anon,authenticated;
revoke all on function public.admin_save_spec_definition(uuid,uuid,text,public.spec_value_type,text,text,text,jsonb,integer,boolean,boolean,boolean) from public,anon,authenticated;
grant execute on function public.admin_save_category(uuid,text,text,text,integer,boolean) to service_role;
grant execute on function public.admin_save_spec_definition(uuid,uuid,text,public.spec_value_type,text,text,text,jsonb,integer,boolean,boolean,boolean) to service_role;
commit;
