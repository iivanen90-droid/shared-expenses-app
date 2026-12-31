begin;

-- Shared replay and personal snapshot identity checks stay in their respective callers.
create function group_sharing_private.validate_operation(
  p_operation jsonb, keys integer[], p_currency text
) returns void language plpgsql set search_path = '' as $$
declare
  splits integer[];
  payer integer;
  recipient integer;
  amount bigint;
begin
  payer := (p_operation->>'payer_key')::integer;
  recipient := (p_operation->>'recipient_key')::integer;
  amount := (p_operation->>'amount')::bigint;
  if jsonb_typeof(p_operation->'split_keys') is distinct from 'array' then
    raise exception 'Invalid split' using errcode = '22023';
  end if;
  select coalesce(array_agg(value::integer order by ordinality), '{}'::integer[]) into splits
    from jsonb_array_elements_text(p_operation->'split_keys') with ordinality as entries(value, ordinality);

  -- Validate common operation fields.
  if payer is null
    or not payer = any(keys)
    or amount is null
    or amount not between 1 and 9007199254740991
    or length(btrim(coalesce(p_operation->>'title', ''))) = 0
    or length(btrim(coalesce(p_operation->>'category_emoji', ''))) = 0
    or p_operation->>'day' is null
    or p_operation->>'currency_code' is distinct from p_currency
  then
    raise exception 'Invalid operation' using errcode = '22023';
  end if;

  if recipient is null then
    -- Expenses require a nonempty split of distinct group participants.
    if cardinality(splits) = 0
      or cardinality(splits) <> (
        select count(distinct key)
        from unnest(splits) key
      )
      or exists (
        select 1
        from unnest(splits) key
        where key is null or not key = any(keys)
      )
    then
      raise exception 'Invalid operation' using errcode = '22023';
    end if;

  -- Transfers require a different group participant and no split.
  elsif recipient = payer
    or not recipient = any(keys)
    or cardinality(splits) <> 0
  then
    raise exception 'Invalid operation' using errcode = '22023';
  end if;

  perform (p_operation->>'day')::date;
  if p_operation->>'category_key' is not null then
    if recipient is not null or length(btrim(coalesce(p_operation->>'category_name', ''))) = 0 then
      raise exception 'Invalid category' using errcode = '22023';
    end if;
    -- Missing flags on legacy categories default to false in insert_operation.
    perform (p_operation->>'category_builtin')::boolean;
  end if;
end;
$$;
revoke all on function group_sharing_private.validate_operation(jsonb, integer[], text)
  from public, anon, authenticated;

create or replace function group_sharing_private.insert_operation(p_group_id uuid, p_operation jsonb) returns void
language plpgsql set search_path = '' as $$
declare
  keys integer[];
  currency text;
  operation_id uuid;
  category_id bigint;
  existing jsonb;
begin
  select group_sharing_private.participant_keys(participants) into keys
    from public.shared_groups where group_id = p_group_id;
  operation_id := (p_operation->>'id')::uuid;
  if operation_id is null then raise exception 'Missing operation ID' using errcode = '22023'; end if;
  select payload into existing from public.shared_group_operations where group_id = p_group_id and id = operation_id;
  if found then
    if existing is distinct from p_operation then raise exception 'Operation conflict' using errcode = '23505'; end if;
    return;
  end if;
  select currency_code into currency from public.expense_groups where id = p_group_id;
  perform group_sharing_private.validate_operation(p_operation, keys, currency);

  if p_operation->>'category_key' is not null then
    insert into public.shared_expense_categories(group_id, category_key, name, emoji, is_built_in)
      values (p_group_id, p_operation->>'category_key', p_operation->>'category_name',
        p_operation->>'category_emoji', coalesce((p_operation->>'category_builtin')::boolean, false))
      on conflict (group_id, category_key) do nothing;
    select id into category_id from public.shared_expense_categories
      where group_id = p_group_id and category_key = p_operation->>'category_key';
  end if;
  insert into public.shared_group_operations(group_id, id, payload, category_id)
    values (p_group_id, operation_id, p_operation, category_id);
end;
$$;

create or replace function group_sharing_private.validate_snapshot(p_snapshot jsonb)
returns void language plpgsql set search_path = '' as $$
declare
  details jsonb := p_snapshot->'group';
  operations jsonb := p_snapshot->'operations';
  keys integer[];
  operation jsonb;
begin
  perform group_sharing_private.validate_group(details);
  keys := group_sharing_private.participant_keys(details->'participants');
  if jsonb_typeof(operations) is distinct from 'array' then
    raise exception 'Missing operations' using errcode = '22023';
  end if;
  if jsonb_array_length(operations) <> (
    select count(distinct (item->>'id')::uuid) from jsonb_array_elements(operations) item
  ) then
    raise exception 'Invalid operation identities' using errcode = '22023';
  end if;

  for operation in select value from jsonb_array_elements(operations) loop
    perform group_sharing_private.validate_operation(operation, keys, details->>'currency_code');
  end loop;
end;
$$;

commit;
