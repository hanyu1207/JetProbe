-- V0.3: first product draft lifecycle with typed template values.
-- Initial engineering revision only; published product/revision editing is intentionally blocked.
begin;
alter table public.product_revisions
  add column review_requested_at timestamptz,
  add column review_requested_by uuid references auth.users(id) on delete set null,
  add column released_by uuid references auth.users(id) on delete set null;

-- Server-only helpers: row locks and optimistic concurrency across all draft mutations.
create function public.admin_assert_product_actor(p_actor uuid)
returns void language plpgsql security invoker set search_path='' as $$
begin
  perform 1 from public.admin_users where user_id=p_actor and is_active and role='super_admin' for share;
  if not found then raise exception using errcode='42501',message='Active administrator required'; end if;
end $$;

create function public.admin_lock_initial_draft(p_product_id uuid,p_revision_id uuid,p_expected_updated_at timestamptz)
returns public.product_revisions language plpgsql security invoker set search_path='' as $$
declare v_status public.product_status; v_revision public.product_revisions%rowtype;
begin
  select status into v_status from public.products where id=p_product_id for update;
  if not found or v_status<>'draft' then raise exception using errcode='22023',message='Only an unpublished product draft is editable'; end if;
  select * into v_revision from public.product_revisions where id=p_revision_id and product_id=p_product_id for update;
  if not found or v_revision.status<>'draft' or exists(
    select 1 from public.product_revisions where product_id=p_product_id and id<>p_revision_id
  ) then raise exception using errcode='22023',message='Only the initial single draft revision is supported'; end if;
  if p_expected_updated_at is null or v_revision.updated_at<>p_expected_updated_at then
    raise exception using errcode='40001',message='Draft changed; reload before saving';
  end if;
  return v_revision;
end $$;

create function public.admin_save_product_draft(
 p_actor uuid,p_product_id uuid,p_revision_id uuid,p_expected_updated_at timestamptz,p_product jsonb
) returns uuid language plpgsql security invoker set search_path='' as $$
declare v_product_id uuid; v_revision public.product_revisions%rowtype; v_cat uuid;
 v_previous uuid; v_name text; v_slug text; v_code text;
begin
  perform public.admin_assert_product_actor(p_actor);
  if p_product is null or jsonb_typeof(p_product)<>'object' then raise exception using errcode='22023',message='Invalid product payload'; end if;
  v_name:=btrim(p_product->>'name'); v_slug:=p_product->>'slug'; v_code:=btrim(p_product->>'revision_code');
  v_cat:=(p_product->>'category_id')::uuid;
  if v_name is null or char_length(v_name) not between 1 and 120
    or v_slug is null or char_length(v_slug)>100 or v_slug !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'
    or v_code is null or char_length(v_code) not between 1 and 60
    or char_length(p_product->>'model_number')>100 or char_length(p_product->>'short_description')>1000
    or char_length(p_product->>'description_md')>12000 or char_length(p_product->>'price_unit')>40
    or char_length(p_product->>'price_note')>300 then
    raise exception using errcode='22023',message='Invalid product fields';
  end if;
  if v_cat is not null and not exists(select 1 from public.categories where id=v_cat and is_active) then
    raise exception using errcode='22023',message='Category must be active';
  end if;
  if p_product_id is null then
    if p_revision_id is not null or p_expected_updated_at is not null then raise exception using errcode='22023',message='Invalid initial draft'; end if;
    insert into public.products(slug,model_number,pricing_mode,currency,price_amount,price_min,price_max,price_unit,price_note,created_by,updated_by)
    values(v_slug,nullif(btrim(p_product->>'model_number'),''),(p_product->>'pricing_mode')::public.pricing_mode,
      p_product->>'currency',(p_product->>'price_amount')::numeric,(p_product->>'price_min')::numeric,(p_product->>'price_max')::numeric,
      p_product->>'price_unit',p_product->>'price_note',p_actor,p_actor) returning id into v_product_id;
    insert into public.product_revisions(product_id,revision_code,created_by) values(v_product_id,v_code,p_actor);
  else
    select * into v_revision from public.admin_lock_initial_draft(p_product_id,p_revision_id,p_expected_updated_at);
    if v_revision.review_requested_at is not null then raise exception using errcode='22023',message='Return draft from review before editing'; end if;
    v_product_id:=p_product_id;
    select category_id into v_previous from public.product_categories where product_id=v_product_id and is_primary;
    if v_previous is distinct from v_cat and v_previous is not null then
      if exists(select 1 from public.product_spec_values pv join public.spec_definitions sd on sd.id=pv.spec_definition_id
        where pv.product_revision_id=p_revision_id and sd.category_id=v_previous) then
        raise exception using errcode='22023',message='Clear previous category specific values before changing category';
      end if;
      delete from public.product_categories where product_id=v_product_id and category_id=v_previous;
    end if;
    update public.products set slug=v_slug,model_number=nullif(btrim(p_product->>'model_number'),''),
      pricing_mode=(p_product->>'pricing_mode')::public.pricing_mode,currency=p_product->>'currency',
      price_amount=(p_product->>'price_amount')::numeric,price_min=(p_product->>'price_min')::numeric,price_max=(p_product->>'price_max')::numeric,
      price_unit=p_product->>'price_unit',price_note=p_product->>'price_note',updated_by=p_actor where id=v_product_id;
    update public.product_revisions set revision_code=v_code,updated_at=now() where id=p_revision_id;
  end if;
  if v_cat is not null then
    insert into public.product_categories(product_id,category_id,is_primary) values(v_product_id,v_cat,true)
    on conflict(product_id,category_id) do update set is_primary=true;
  end if;
  insert into public.product_translations(product_id,locale,name,short_description,description_md)
  values(v_product_id,'zh-CN',v_name,p_product->>'short_description',p_product->>'description_md')
  on conflict(product_id,locale) do update set name=excluded.name,short_description=excluded.short_description,description_md=excluded.description_md;
  return v_product_id;
end $$;

create function public.admin_save_draft_specs(
 p_actor uuid,p_product_id uuid,p_revision_id uuid,p_expected_updated_at timestamptz,p_values jsonb
) returns void language plpgsql security invoker set search_path='' as $$
declare v_revision public.product_revisions%rowtype; v jsonb; d public.spec_definitions%rowtype;
 v_definition_id uuid; v_json jsonb; v_text text;
begin
  perform public.admin_assert_product_actor(p_actor);
  select * into v_revision from public.admin_lock_initial_draft(p_product_id,p_revision_id,p_expected_updated_at);
  if v_revision.review_requested_at is not null then raise exception using errcode='22023',message='Return draft from review before editing'; end if;
  if p_values is null or jsonb_typeof(p_values)<>'array' then raise exception using errcode='22023',message='Expected specification array'; end if;
  if jsonb_array_length(p_values)>200 then raise exception using errcode='22023',message='Too many specification values'; end if;
  if (select count(distinct entry->>'definition_id') from jsonb_array_elements(p_values) e(entry))<>jsonb_array_length(p_values) then
    raise exception using errcode='22023',message='Duplicate or missing specification definition';
  end if;
  for v in select value from jsonb_array_elements(p_values)
  loop
    v_definition_id:=(v->>'definition_id')::uuid;
    select * into d from public.spec_definitions where id=v_definition_id and is_active for share;
    if not found or (d.category_id is not null and not exists(
      select 1 from public.product_categories where product_id=p_product_id and category_id=d.category_id
    )) then raise exception using errcode='22023',message='Specification is not applicable to product'; end if;
    if coalesce((v->>'clear')::boolean,false) then
      delete from public.product_spec_values where product_revision_id=p_revision_id and spec_definition_id=v_definition_id;
      continue;
    end if;
    v_text:=v->>'value_text'; v_json:=v->'value_json';
    if d.data_type in ('text','url','single_select') and (v_text is null or char_length(btrim(v_text)) not between 1 and 2000) then
      raise exception using errcode='22023',message='Invalid specification text';
    end if;
    if d.data_type='url' and v_text !~* '^https?://' then raise exception using errcode='22023',message='Invalid URL'; end if;
    if d.data_type='single_select' and not(d.options @> jsonb_build_array(v_text)) then raise exception using errcode='22023',message='Invalid single-select option'; end if;
    if d.data_type='multi_select' then
      if v_json is null or jsonb_typeof(v_json)<>'array' then raise exception using errcode='22023',message='Invalid multi-select options'; end if;
      if jsonb_array_length(v_json)<1 or not(d.options @> v_json) or
         (select count(distinct entry) from jsonb_array_elements(v_json) e(entry))<>jsonb_array_length(v_json) then
        raise exception using errcode='22023',message='Invalid multi-select options';
      end if;
    end if;
    -- The original table trigger validates the typed-column shape, range and category.
    insert into public.product_spec_values(product_revision_id,spec_definition_id,value_text,value_number,value_boolean,value_json,value_date,value_min,value_max,sort_order)
      values(p_revision_id,v_definition_id,v_text,(v->>'value_number')::numeric,(v->>'value_boolean')::boolean,
        v_json,(v->>'value_date')::date,(v->>'value_min')::numeric,(v->>'value_max')::numeric,d.sort_order)
    on conflict(product_revision_id,spec_definition_id) do update set
      value_text=excluded.value_text,value_number=excluded.value_number,value_boolean=excluded.value_boolean,
      value_json=excluded.value_json,value_date=excluded.value_date,value_min=excluded.value_min,value_max=excluded.value_max,sort_order=excluded.sort_order;
  end loop;
  update public.product_revisions set updated_at=now() where id=p_revision_id;
  update public.products set updated_by=p_actor where id=p_product_id;
end $$;

create function public.admin_transition_initial_product(
 p_actor uuid,p_product_id uuid,p_revision_id uuid,p_expected_updated_at timestamptz,p_action text
) returns void language plpgsql security invoker set search_path='' as $$
declare v_revision public.product_revisions%rowtype;
begin
  perform public.admin_assert_product_actor(p_actor);
  select * into v_revision from public.admin_lock_initial_draft(p_product_id,p_revision_id,p_expected_updated_at);
  if p_action='reopen' then
    if v_revision.review_requested_at is null then raise exception using errcode='22023',message='Draft is not awaiting review'; end if;
    update public.product_revisions set review_requested_at=null,review_requested_by=null where id=p_revision_id;
  elsif p_action in ('review','publish') then
    if (p_action='review' and v_revision.review_requested_at is not null) or
       (p_action='publish' and v_revision.review_requested_at is null) then
      raise exception using errcode='22023',message='Invalid review transition';
    end if;
    if not exists(select 1 from public.product_translations where product_id=p_product_id and locale='zh-CN' and length(btrim(name))>0) then
      raise exception using errcode='22023',message='Product name is required';
    end if;
    if exists(select 1 from public.product_categories pc join public.categories c on c.id=pc.category_id where pc.product_id=p_product_id and not c.is_active) then
      raise exception using errcode='22023',message='Product has an inactive category';
    end if;
    if exists(
      select 1 from public.spec_definitions sd where sd.is_active and sd.is_required
      and (sd.category_id is null or exists(select 1 from public.product_categories pc where pc.product_id=p_product_id and pc.category_id=sd.category_id))
      and not exists(select 1 from public.product_spec_values pv where pv.product_revision_id=p_revision_id and pv.spec_definition_id=sd.id)
    ) then raise exception using errcode='22023',message='Required specifications are missing'; end if;
    if p_action='review' then
      update public.product_revisions set review_requested_at=now(),review_requested_by=p_actor where id=p_revision_id;
    else
      -- Existing release/publication triggers also check required fields and revision consistency.
      update public.product_revisions set status='released',is_current=true,is_public=true,release_date=current_date,released_by=p_actor where id=p_revision_id;
      update public.products set status='published',published_at=now(),updated_by=p_actor where id=p_product_id;
    end if;
  else raise exception using errcode='22023',message='Invalid workflow action'; end if;
  update public.products set updated_by=p_actor where id=p_product_id;
end $$;

-- Do not expose new administrator UUID audit fields to public API roles.
-- Restore exactly the original presentation-column privileges, regardless of project defaults.
revoke select on public.product_revisions from public,anon,authenticated;
grant select(id,product_id,revision_code,status,is_current,is_public,change_summary,release_date)
 on public.product_revisions to anon,authenticated;

-- Do not permit browser-side writes through default grants.
revoke insert,update,delete,truncate,references,trigger on
 public.products,public.product_translations,public.product_categories,public.product_revisions,public.product_spec_values
 from public,anon,authenticated;
revoke all on function public.admin_assert_product_actor(uuid),public.admin_lock_initial_draft(uuid,uuid,timestamptz),
 public.admin_save_product_draft(uuid,uuid,uuid,timestamptz,jsonb),public.admin_save_draft_specs(uuid,uuid,uuid,timestamptz,jsonb),
 public.admin_transition_initial_product(uuid,uuid,uuid,timestamptz,text) from public,anon,authenticated;
grant execute on function public.admin_assert_product_actor(uuid),public.admin_lock_initial_draft(uuid,uuid,timestamptz),
 public.admin_save_product_draft(uuid,uuid,uuid,timestamptz,jsonb),public.admin_save_draft_specs(uuid,uuid,uuid,timestamptz,jsonb),
 public.admin_transition_initial_product(uuid,uuid,uuid,timestamptz,text) to service_role;
commit;
