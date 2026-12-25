begin;

create schema group_sharing_private;
revoke all on schema group_sharing_private from public, anon, authenticated;

create table public.shared_groups (
  group_id uuid primary key references public.expense_groups(id) on delete cascade,
  participants jsonb not null check (jsonb_typeof(participants) = 'array'),
  next_key integer not null check (next_key >= 0),
  admin_key integer,
  revision integer not null default 1
);

create table public.group_memberships (
  group_id uuid not null references public.shared_groups(group_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  participant_key integer,
  primary key (group_id, user_id),
  unique (group_id, participant_key)
);

create table public.group_invitations (
  token_hash bytea primary key,
  group_id uuid not null references public.shared_groups(group_id) on delete cascade,
  target_key integer,
  expires_at timestamptz not null,
  revoked boolean not null default false
);

create table public.shared_expense_categories (
  id bigint generated always as identity primary key,
  group_id uuid not null references public.shared_groups(group_id) on delete cascade,
  category_key text not null,
  name text not null,
  emoji text not null,
  is_built_in boolean not null,
  unique (group_id, category_key)
);

create table public.shared_group_operations (
  group_id uuid not null references public.shared_groups(group_id) on delete cascade,
  id uuid not null,
  payload jsonb not null,
  category_id bigint references public.shared_expense_categories(id),
  created_at timestamptz not null default now(),
  primary key (group_id, id)
);

create index group_memberships_user_idx on public.group_memberships(user_id);
create index group_invitations_group_idx on public.group_invitations(group_id);

alter table public.shared_groups enable row level security;
alter table public.group_memberships enable row level security;
alter table public.group_invitations enable row level security;
alter table public.shared_expense_categories enable row level security;
alter table public.shared_group_operations enable row level security;

revoke all on public.shared_groups, public.group_memberships, public.group_invitations,
  public.shared_expense_categories, public.shared_group_operations from public, anon, authenticated;

create function public.is_shared_group_member(p_group_id uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.group_memberships m
    where m.group_id = p_group_id and m.user_id = (select auth.uid()));
$$;
revoke all on function public.is_shared_group_member(uuid) from public, anon;
grant execute on function public.is_shared_group_member(uuid) to authenticated;

-- Existing owner-only writes remain subject to the original policies. Shared data
-- is written exclusively by the authenticated RPCs below.
drop policy groups_select on public.expense_groups;
create policy groups_select on public.expense_groups for select to authenticated
  using (owner_id = (select auth.uid()) or public.is_shared_group_member(id));
drop policy participants_select on public.group_participants;
create policy participants_select on public.group_participants for select to authenticated
  using (public.is_shared_group_member(group_id) or exists (
    select 1 from public.expense_groups g where g.id = group_id and g.owner_id = (select auth.uid())
  ));

drop policy groups_update on public.expense_groups;
create policy groups_update on public.expense_groups for update to authenticated
  using (owner_id = (select auth.uid()) and not public.is_shared_group_member(id))
  with check (owner_id = (select auth.uid()) and not public.is_shared_group_member(id));
drop policy groups_delete on public.expense_groups;
create policy groups_delete on public.expense_groups for delete to authenticated
  using (owner_id = (select auth.uid()) and not public.is_shared_group_member(id));

drop policy participants_insert on public.group_participants;
create policy participants_insert on public.group_participants for insert to authenticated
  with check (not public.is_shared_group_member(group_id) and exists (
    select 1 from public.expense_groups g where g.id = group_id and g.owner_id = (select auth.uid())
  ));
drop policy participants_update on public.group_participants;
create policy participants_update on public.group_participants for update to authenticated
  using (not public.is_shared_group_member(group_id) and exists (
    select 1 from public.expense_groups g where g.id = group_id and g.owner_id = (select auth.uid())
  ))
  with check (not public.is_shared_group_member(group_id) and exists (
    select 1 from public.expense_groups g where g.id = group_id and g.owner_id = (select auth.uid())
  ));
drop policy participants_delete on public.group_participants;
create policy participants_delete on public.group_participants for delete to authenticated
  using (not public.is_shared_group_member(group_id) and exists (
    select 1 from public.expense_groups g where g.id = group_id and g.owner_id = (select auth.uid())
  ));

create policy shared_groups_select on public.shared_groups for select to authenticated
  using (public.is_shared_group_member(group_id));
create policy shared_operations_select on public.shared_group_operations for select to authenticated
  using (public.is_shared_group_member(group_id));
create policy shared_categories_select on public.shared_expense_categories for select to authenticated
  using (public.is_shared_group_member(group_id));
grant select on public.shared_groups, public.shared_group_operations, public.shared_expense_categories to authenticated;

create function group_sharing_private.participant_keys(p_participants jsonb) returns integer[]
language sql immutable set search_path = '' as $$
  select coalesce(array_agg((item->>'key')::integer order by ordinality), '{}'::integer[])
  from jsonb_array_elements(p_participants) with ordinality as entries(item, ordinality);
$$;

create function group_sharing_private.validate_group(p_group jsonb) returns void
language plpgsql set search_path = '' as $$
declare
  keys integer[];
  next_key integer;
  admin_key integer;
begin
  if jsonb_typeof(p_group->'participants') is distinct from 'array'
    or length(btrim(coalesce(p_group->>'name', ''))) = 0
    or length(btrim(coalesce(p_group->>'emoji', ''))) = 0
    or coalesce(p_group->>'currency_code', '') !~ '^[A-Z]{3}$' then
    raise exception 'Invalid group' using errcode = '22023';
  end if;
  keys := group_sharing_private.participant_keys(p_group->'participants');
  next_key := (p_group->>'next_key')::integer;
  admin_key := (p_group->>'admin_key')::integer;
  if next_key is null or next_key < 0 or exists (
    select 1 from jsonb_array_elements(p_group->'participants') item
    where item->>'key' is null or (item->>'key')::integer < 0
      or (item->>'key')::integer >= next_key or length(btrim(coalesce(item->>'name', ''))) = 0
  ) or cardinality(keys) <> (select count(distinct key) from unnest(keys) key)
    or (admin_key is not null and not admin_key = any(keys)) then
    raise exception 'Invalid participants' using errcode = '22023';
  end if;
end;
$$;

-- The legacy participant table remains a read-compatible projection.
create function group_sharing_private.update_group(p_id uuid, p_group jsonb) returns void
language plpgsql set search_path = '' as $$
begin
  update public.expense_groups set name = p_group->>'name', emoji = p_group->>'emoji',
    currency_code = p_group->>'currency_code' where id = p_id;
  delete from public.group_participants where group_id = p_id;
  insert into public.group_participants(group_id, position, name)
    select p_id, (ordinality - 1)::integer, item->>'name'
    from jsonb_array_elements(p_group->'participants') with ordinality as entries(item, ordinality);
end;
$$;

create function group_sharing_private.group_json(p_id uuid, p_user uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('id', g.id, 'name', g.name, 'emoji', g.emoji,
    'currency_code', g.currency_code, 'owner_id', g.owner_id, 'participants', s.participants,
    'next_key', s.next_key, 'admin_key', s.admin_key, 'revision', s.revision,
    'member_key', m.participant_key, 'is_admin', g.owner_id = p_user)
  from public.expense_groups g join public.shared_groups s on s.group_id = g.id
    join public.group_memberships m on m.group_id = g.id and m.user_id = p_user where g.id = p_id;
$$;

create function group_sharing_private.insert_operation(p_group_id uuid, p_operation jsonb) returns void
language plpgsql set search_path = '' as $$
declare
  keys integer[];
  splits integer[];
  payer integer;
  recipient integer;
  amount bigint;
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
    or p_operation->>'currency_code' is distinct from (
      select currency_code
      from public.expense_groups
      where id = p_group_id
    )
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

create function public.create_group_invitation(p_group_id uuid, p_group jsonb, p_operations jsonb, p_target_key integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  account uuid := auth.uid();
  owner uuid;
  shared public.shared_groups%rowtype;
  operation jsonb;
  token text;
  expiry timestamptz := now() + interval '7 days';
begin
  if account is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  -- Serialize first publication, subsequent invitations and membership changes.
  perform pg_advisory_xact_lock(hashtextextended(p_group_id::text, 0));
  select owner_id into owner from public.expense_groups where id = p_group_id for update;
  if found and owner <> account then raise exception 'Access denied' using errcode = '42501'; end if;
  select * into shared from public.shared_groups where group_id = p_group_id;
  if not found then
    perform group_sharing_private.validate_group(p_group);
    if jsonb_typeof(p_operations) is distinct from 'array' then raise exception 'Invalid operations' using errcode = '22023'; end if;
    insert into public.expense_groups(id, owner_id, name, emoji, currency_code)
      values (p_group_id, account, p_group->>'name', p_group->>'emoji', p_group->>'currency_code')
      on conflict (id) do nothing;
    if not exists (select 1 from public.expense_groups where id = p_group_id and owner_id = account) then
      raise exception 'Access denied' using errcode = '42501';
    end if;
    perform group_sharing_private.update_group(p_group_id, p_group);
    insert into public.shared_groups(group_id, participants, next_key, admin_key)
      values (p_group_id, p_group->'participants', (p_group->>'next_key')::integer, (p_group->>'admin_key')::integer)
      returning * into shared;
    insert into public.group_memberships(group_id, user_id, participant_key)
      values (p_group_id, account, shared.admin_key);
    for operation in select value from jsonb_array_elements(p_operations) loop
      perform group_sharing_private.insert_operation(p_group_id, operation);
    end loop;
  end if;
  if p_target_key is not null then
    if not p_target_key = any(group_sharing_private.participant_keys(shared.participants)) or exists (
      select 1 from public.group_memberships where group_id = p_group_id and participant_key = p_target_key
    ) then return jsonb_build_object('status', 'occupied'); end if;
  end if;
  token := replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  insert into public.group_invitations(token_hash, group_id, target_key, expires_at)
    values (sha256(convert_to(token, 'UTF8')), p_group_id, p_target_key, expiry);
  return jsonb_build_object('status', 'ok', 'token', token, 'expires_at', expiry,
    'group', group_sharing_private.group_json(p_group_id, account));
end;
$$;

create function public.revoke_group_invitations(p_group_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(p_group_id::text, 0));
  if not exists (select 1 from public.expense_groups where id = p_group_id and owner_id = auth.uid()) then
    raise exception 'Access denied' using errcode = '42501';
  end if;
  update public.group_invitations set revoked = true where group_id = p_group_id;
  return jsonb_build_object('status', 'ok');
end;
$$;

create function group_sharing_private.invitation_status(p_invitation public.group_invitations, p_user uuid) returns text
language plpgsql stable set search_path = '' as $$
begin
  if p_invitation.group_id is null then return 'invalid_link'; end if;
  if exists (select 1 from public.group_memberships where group_id = p_invitation.group_id and user_id = p_user) then
    return 'already_member';
  end if;
  if p_invitation.revoked then return 'revoked'; end if;
  if p_invitation.expires_at <= now() then return 'expired'; end if;
  if p_invitation.target_key is not null and (
    not exists (select 1 from public.shared_groups s where s.group_id = p_invitation.group_id
      and p_invitation.target_key = any(group_sharing_private.participant_keys(s.participants))) or exists (
      select 1 from public.group_memberships where group_id = p_invitation.group_id and participant_key = p_invitation.target_key
    )
  ) then return 'occupied'; end if;
  return 'ok';
end;
$$;

create function public.preview_group_invitation(p_token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  invitation public.group_invitations%rowtype;
  status text;
  preview jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  if p_token is null or p_token !~ '^[0-9a-f]{64}$' then return jsonb_build_object('status', 'invalid_link'); end if;
  select * into invitation from public.group_invitations where token_hash = sha256(convert_to(p_token, 'UTF8'));
  status := group_sharing_private.invitation_status(invitation, auth.uid());
  if status not in ('ok', 'already_member') then return jsonb_build_object('status', status); end if;
  select jsonb_build_object('status', status, 'name', g.name, 'emoji', g.emoji,
    'participant_name', (select item->>'name' from jsonb_array_elements(s.participants) item
      where (item->>'key')::integer = invitation.target_key)) into preview
    from public.expense_groups g join public.shared_groups s on s.group_id = g.id where g.id = invitation.group_id;
  return preview;
end;
$$;

create function public.join_shared_group(p_token text, p_name text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  account uuid := auth.uid();
  invitation public.group_invitations%rowtype;
  status text;
  member_key integer;
  shared public.shared_groups%rowtype;
begin
  if account is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  if p_token is null or p_token !~ '^[0-9a-f]{64}$' then return jsonb_build_object('status', 'invalid_link'); end if;
  select * into invitation from public.group_invitations where token_hash = sha256(convert_to(p_token, 'UTF8'));
  if not found then return jsonb_build_object('status', 'invalid_link'); end if;
  perform pg_advisory_xact_lock(hashtextextended(invitation.group_id::text, 0));
  select * into invitation from public.group_invitations where token_hash = sha256(convert_to(p_token, 'UTF8'));
  -- Membership is durable even if the link subsequently expires or is revoked.
  if exists (select 1 from public.group_memberships where group_id = invitation.group_id and user_id = account) then
    return jsonb_build_object('status', 'ok', 'group', group_sharing_private.group_json(invitation.group_id, account));
  end if;
  status := group_sharing_private.invitation_status(invitation, account);
  if status <> 'ok' then return jsonb_build_object('status', status); end if;
  member_key := invitation.target_key;
  if member_key is null then
    if length(btrim(coalesce(p_name, ''))) = 0 or length(p_name) > 200 then
      return jsonb_build_object('status', 'invalid_data');
    end if;
    select * into shared from public.shared_groups where group_id = invitation.group_id;
    member_key := shared.next_key;
    update public.shared_groups set participants = participants || jsonb_build_array(
      jsonb_build_object('key', member_key, 'name', btrim(p_name))), next_key = next_key + 1, revision = revision + 1
      where group_id = invitation.group_id;
    insert into public.group_participants(group_id, position, name)
      values (invitation.group_id, jsonb_array_length(shared.participants), btrim(p_name));
  end if;
  insert into public.group_memberships(group_id, user_id, participant_key)
    values (invitation.group_id, account, member_key);
  return jsonb_build_object('status', 'ok', 'group', group_sharing_private.group_json(invitation.group_id, account));
end;
$$;

create function public.list_shared_groups() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(group_sharing_private.group_json(group_id, auth.uid())), '[]'::jsonb)
    from public.group_memberships where user_id = auth.uid();
$$;

create function public.get_shared_group(p_group_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare result jsonb;
begin
  result := group_sharing_private.group_json(p_group_id, auth.uid());
  if result is null then raise exception 'Access denied' using errcode = '42501'; end if;
  return result;
end;
$$;

create function public.load_shared_operations(p_group_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_shared_group_member(p_group_id) then raise exception 'Access denied' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(o.payload || jsonb_build_object('category', case when c.id is null then null else
    jsonb_build_object('id', c.id, 'name', c.name, 'emoji', c.emoji, 'is_built_in', c.is_built_in) end)
    order by o.created_at desc, o.id) from public.shared_group_operations o
    left join public.shared_expense_categories c on c.id = o.category_id where o.group_id = p_group_id), '[]'::jsonb);
end;
$$;

create function public.add_shared_operation(p_group_id uuid, p_operation jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(p_group_id::text, 0));
  if not public.is_shared_group_member(p_group_id) then raise exception 'Access denied' using errcode = '42501'; end if;
  perform group_sharing_private.insert_operation(p_group_id, p_operation);
  return jsonb_build_object('status', 'ok');
end;
$$;

create function public.edit_shared_group(p_group_id uuid, p_revision integer, p_group jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  shared public.shared_groups%rowtype;
  keys integer[];
  old_keys integer[];
  new_next_key integer;
  new_admin_key integer;
begin
  perform pg_advisory_xact_lock(hashtextextended(p_group_id::text, 0));
  if not exists (select 1 from public.expense_groups where id = p_group_id and owner_id = auth.uid()) then
    raise exception 'Access denied' using errcode = '42501'; end if;
  select * into shared from public.shared_groups where group_id = p_group_id;
  if not found or shared.revision is distinct from p_revision then return jsonb_build_object('status', 'conflict'); end if;
  perform group_sharing_private.validate_group(p_group);
  keys := group_sharing_private.participant_keys(p_group->'participants');
  old_keys := group_sharing_private.participant_keys(shared.participants);
  new_next_key := (p_group->>'next_key')::integer;
  new_admin_key := (p_group->>'admin_key')::integer;
  if new_next_key < shared.next_key or exists (select 1 from unnest(keys) key
    where not key = any(old_keys) and key < shared.next_key) or p_group->>'currency_code' is distinct from (
      select currency_code from public.expense_groups where id = p_group_id) then
    return jsonb_build_object('status', 'invalid_data');
  end if;
  if shared.admin_key is not null and new_admin_key is distinct from shared.admin_key then
    return jsonb_build_object('status', 'permission');
  end if;
  if exists (select 1 from public.group_memberships m where m.group_id = p_group_id and m.participant_key is not null
    and not m.participant_key = any(keys)) then return jsonb_build_object('status', 'occupied'); end if;
  if exists (select 1 from public.shared_group_operations o where o.group_id = p_group_id and (
    not (o.payload->>'payer_key')::integer = any(keys) or
    ((o.payload->>'recipient_key') is not null and not (o.payload->>'recipient_key')::integer = any(keys)) or
    exists (select 1 from jsonb_array_elements_text(o.payload->'split_keys') k where not k::integer = any(keys))
  )) then return jsonb_build_object('status', 'history'); end if;
  if new_admin_key is not null and exists (select 1 from public.group_memberships
    where group_id = p_group_id and participant_key = new_admin_key and user_id <> auth.uid()) then
    return jsonb_build_object('status', 'occupied'); end if;
  perform group_sharing_private.update_group(p_group_id, p_group);
  update public.shared_groups set participants = p_group->'participants', next_key = new_next_key, admin_key = new_admin_key,
    revision = revision + 1 where group_id = p_group_id;
  update public.group_memberships set participant_key = new_admin_key where group_id = p_group_id and user_id = auth.uid();
  return jsonb_build_object('status', 'ok', 'group', group_sharing_private.group_json(p_group_id, auth.uid()));
end;
$$;

revoke all on all functions in schema group_sharing_private from public, anon, authenticated;
revoke all on function public.create_group_invitation(uuid,jsonb,jsonb,integer), public.revoke_group_invitations(uuid),
  public.preview_group_invitation(text), public.join_shared_group(text,text), public.list_shared_groups(),
  public.get_shared_group(uuid), public.load_shared_operations(uuid), public.add_shared_operation(uuid,jsonb),
  public.edit_shared_group(uuid,integer,jsonb) from public, anon;
grant execute on function public.create_group_invitation(uuid,jsonb,jsonb,integer), public.revoke_group_invitations(uuid),
  public.preview_group_invitation(text), public.join_shared_group(text,text), public.list_shared_groups(),
  public.get_shared_group(uuid), public.load_shared_operations(uuid), public.add_shared_operation(uuid,jsonb),
  public.edit_shared_group(uuid,integer,jsonb) to authenticated;

commit;
