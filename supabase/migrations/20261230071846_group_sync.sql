begin;

-- Keep sync metadata out of the exposed schema. A deleted group retains only its
-- identity and revision, so an offline writer cannot recreate it accidentally.
create table group_sharing_private.personal_versions (
  id uuid primary key,
  owner_id uuid not null references auth.users(id) on delete cascade,
  revision integer not null check (revision > 0),
  change_id uuid not null,
  snapshot jsonb
);
create index personal_versions_owner on group_sharing_private.personal_versions(owner_id);
revoke all on group_sharing_private.personal_versions from public, anon, authenticated;

-- Once a group is versioned, legacy direct writes would bypass the revision check.
create function group_sharing_private.unversioned(p_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from group_sharing_private.personal_versions where id = p_id);
$$;
revoke all on function group_sharing_private.unversioned(uuid) from public, anon;
grant execute on function group_sharing_private.unversioned(uuid) to authenticated;

create policy versioned_group_insert on public.expense_groups as restrictive for insert to authenticated
  with check (group_sharing_private.unversioned(id));
create policy versioned_group_update on public.expense_groups as restrictive for update to authenticated
  using (group_sharing_private.unversioned(id));
create policy versioned_group_delete on public.expense_groups as restrictive for delete to authenticated
  using (group_sharing_private.unversioned(id));
create policy versioned_participant_insert on public.group_participants as restrictive for insert to authenticated
  with check (group_sharing_private.unversioned(group_id));
create policy versioned_participant_update on public.group_participants as restrictive for update to authenticated
  using (group_sharing_private.unversioned(group_id));
create policy versioned_participant_delete on public.group_participants as restrictive for delete to authenticated
  using (group_sharing_private.unversioned(group_id));

create function group_sharing_private.validate_snapshot(p_snapshot jsonb)
returns void language plpgsql set search_path = '' as $$
declare
  details jsonb := p_snapshot->'group';
  operations jsonb := p_snapshot->'operations';
  keys integer[];
  operation jsonb;
  payer integer;
  recipient integer;
  splits integer[];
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
    payer := (operation->>'payer_key')::integer;
    recipient := (operation->>'recipient_key')::integer;
    if payer is null or not payer = any(keys)
      or coalesce((operation->>'amount')::bigint, 0) not between 1 and 9007199254740991
      or operation->>'currency_code' is distinct from details->>'currency_code'
      or nullif(btrim(operation->>'title'), '') is null
      or nullif(btrim(operation->>'category_emoji'), '') is null
      or (operation->>'day')::date is null
      or jsonb_typeof(operation->'split_keys') is distinct from 'array' then
      raise exception 'Invalid operation' using errcode = '22023';
    end if;

    splits := array(select value::integer from jsonb_array_elements_text(operation->'split_keys'));
    if recipient is null then
      if cardinality(splits) = 0 or not splits <@ keys
        or cardinality(splits) <> (select count(distinct k) from unnest(splits) k) then
        raise exception 'Invalid split' using errcode = '22023';
      end if;
    elsif recipient = payer or not recipient = any(keys) or cardinality(splits) <> 0 then
      raise exception 'Invalid transfer' using errcode = '22023';
    end if;
  end loop;
end;
$$;
revoke all on function group_sharing_private.validate_snapshot(jsonb) from public, anon, authenticated;

-- Serialize against publication using the same advisory lock as the sharing RPCs.
create function group_sharing_private.sync_personal_group(
  p_account uuid, p_id uuid, p_revision integer, p_change uuid, p_snapshot jsonb
) returns integer language plpgsql security definer set search_path = '' as $$
declare
  current_version group_sharing_private.personal_versions%rowtype;
  details jsonb := p_snapshot->'group';
  owner uuid;
  next_revision integer;
begin
  if auth.uid() is null or auth.uid() is distinct from p_account then
    raise exception 'Access denied' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_id::text, 0));
  select owner_id into owner from public.expense_groups where id = p_id for update;
  if found and owner <> p_account then
    raise exception 'Access denied' using errcode = '42501';
  end if;
  if exists (select 1 from public.shared_groups where group_id = p_id) then
    raise exception 'Group published' using errcode = '23505';
  end if;

  select * into current_version from group_sharing_private.personal_versions where id = p_id;
  if found then
    if current_version.owner_id <> p_account then
      raise exception 'Access denied' using errcode = '42501';
    end if;
    if current_version.change_id = p_change and current_version.snapshot is not distinct from p_snapshot then
      return current_version.revision;
    end if;
    if current_version.snapshot is null or current_version.change_id = p_change then
      raise exception 'Obsolete change' using errcode = '23505';
    end if;
  end if;
  if p_revision is distinct from coalesce(current_version.revision, 0) then
    raise exception 'Version conflict' using errcode = '23505';
  end if;

  if p_snapshot is null then
    delete from public.expense_groups where id = p_id and owner_id = p_account;
  else
    perform group_sharing_private.validate_snapshot(p_snapshot);
    if owner is null then
      insert into public.expense_groups(id, owner_id, name, emoji, currency_code)
        values (p_id, p_account, details->>'name', details->>'emoji', details->>'currency_code');
    end if;
    perform group_sharing_private.update_group(p_id, details);
  end if;
  next_revision := p_revision + 1;
  insert into group_sharing_private.personal_versions(id, owner_id, revision, change_id, snapshot)
    values (p_id, p_account, next_revision, p_change, p_snapshot)
    on conflict (id) do update set revision = excluded.revision,
      change_id = excluded.change_id, snapshot = excluded.snapshot;
  return next_revision;
end;
$$;

create function group_sharing_private.list_personal_groups(p_account uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  with personal as (
    select v.id, v.revision, v.change_id, v.snapshot
    from group_sharing_private.personal_versions v
    where v.owner_id = auth.uid() and v.owner_id = p_account
      and not exists (select 1 from public.shared_groups s where s.group_id = v.id)
    union all
    -- Legacy create-only clients have no revision or server-side operations.
    select g.id, 0, null::uuid, jsonb_build_object(
      'group', jsonb_build_object('name', g.name, 'emoji', g.emoji, 'currency_code', g.currency_code,
        'participants', coalesce(jsonb_agg(jsonb_build_object('key', p.position, 'name', p.name)
          order by p.position) filter (where p.position is not null), '[]'::jsonb),
        'next_key', coalesce(max(p.position) + 1, 0)),
      'operations', '[]'::jsonb)
    from public.expense_groups g left join public.group_participants p on p.group_id = g.id
    where g.owner_id = auth.uid() and g.owner_id = p_account
      and not exists (select 1 from public.shared_groups s where s.group_id = g.id)
      and not exists (select 1 from group_sharing_private.personal_versions v where v.id = g.id)
    group by g.id
  )
  select coalesce(jsonb_agg(coalesce(snapshot, '{}'::jsonb) ||
    jsonb_build_object('id', id, 'revision', revision, 'change_id', change_id, 'deleted', snapshot is null)), '[]'::jsonb)
  from personal;
$$;

create function public.sync_personal_group(
  p_account uuid, p_id uuid, p_revision integer, p_change uuid, p_snapshot jsonb
) returns integer language sql security invoker set search_path = '' as $$
  select group_sharing_private.sync_personal_group(p_account, p_id, p_revision, p_change, p_snapshot);
$$;
create function public.list_personal_groups(p_account uuid)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select group_sharing_private.list_personal_groups(p_account);
$$;

-- A stale publication must not turn a newer private snapshot into an older shared group.
alter function public.create_group_invitation(uuid,jsonb,jsonb,integer) set schema group_sharing_private;
revoke all on function group_sharing_private.create_group_invitation(uuid,jsonb,jsonb,integer)
  from public, anon, authenticated;
create function group_sharing_private.publish_group(
  p_group_id uuid, p_group jsonb, p_operations jsonb, p_target_key integer
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  stored group_sharing_private.personal_versions%rowtype;
  result jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended(p_group_id::text, 0));
  select * into stored from group_sharing_private.personal_versions where id = p_group_id;
  if found then
    if stored.owner_id is distinct from auth.uid() then
      raise exception 'Access denied' using errcode = '42501';
    end if;
    if stored.snapshot is null or (
      stored.revision is distinct from (p_group->>'sync_revision')::integer
      and stored.change_id::text is distinct from p_group->>'change_id'
    ) then
      return jsonb_build_object('status', 'conflict');
    end if;
  end if;
  result := group_sharing_private.create_group_invitation(p_group_id, p_group, p_operations, p_target_key);
  delete from group_sharing_private.personal_versions where id = p_group_id and owner_id = auth.uid();
  return result;
end;
$$;
create function public.create_group_invitation(
  p_group_id uuid, p_group jsonb, p_operations jsonb, p_target_key integer
) returns jsonb language sql security invoker set search_path = '' as $$
  select group_sharing_private.publish_group(p_group_id, p_group, p_operations, p_target_key);
$$;

grant usage on schema group_sharing_private to authenticated;
revoke all on function group_sharing_private.sync_personal_group(uuid,uuid,integer,uuid,jsonb),
  group_sharing_private.list_personal_groups(uuid), group_sharing_private.publish_group(uuid,jsonb,jsonb,integer),
  public.sync_personal_group(uuid,uuid,integer,uuid,jsonb), public.list_personal_groups(uuid),
  public.create_group_invitation(uuid,jsonb,jsonb,integer) from public, anon;
grant execute on function group_sharing_private.sync_personal_group(uuid,uuid,integer,uuid,jsonb),
  group_sharing_private.list_personal_groups(uuid), group_sharing_private.publish_group(uuid,jsonb,jsonb,integer),
  public.sync_personal_group(uuid,uuid,integer,uuid,jsonb), public.list_personal_groups(uuid),
  public.create_group_invitation(uuid,jsonb,jsonb,integer) to authenticated;

commit;
