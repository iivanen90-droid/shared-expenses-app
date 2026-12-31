-- Run against a local/test database after the migrations. All fixtures roll back.
begin;
insert into auth.users(id, email) values
  ('10000000-0000-0000-0000-000000000001', 'owner@invalid.example'),
  ('10000000-0000-0000-0000-000000000002', 'member@invalid.example'),
  ('10000000-0000-0000-0000-000000000003', 'other@invalid.example'),
  ('10000000-0000-0000-0000-000000000004', 'fourth@invalid.example');

create temporary table invite_fixtures(name text primary key, token text not null);
grant select, insert on invite_fixtures to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000001', true);
do $$
declare
  test_group_id uuid := '20000000-0000-0000-0000-000000000001';
  details jsonb := '{
    "name": "Trip",
    "emoji": "T",
    "currency_code": "UAH",
    "participants": [
      {"key": 0, "name": "Owner"},
      {"key": 7, "name": "Alex"}
    ],
    "next_key": 8,
    "admin_key": 0
  }';
  operation jsonb := '{
    "id": "30000000-0000-0000-0000-000000000001",
    "title": "Coffee",
    "category_emoji": "Cup",
    "category_key": "builtin:coffee",
    "category_name": "coffee",
    "category_builtin": true,
    "payer_key": 0,
    "recipient_key": null,
    "split_keys": [7],
    "day": "2026-12-10",
    "amount": 101,
    "currency_code": "UAH"
  }';
  invitation jsonb;
begin
  invitation := public.create_group_invitation(test_group_id, details, jsonb_build_array(operation), 7);
  if invitation->>'status' is distinct from 'ok' then
    raise exception 'Publication failed';
  end if;
  insert into invite_fixtures values ('target', invitation->>'token');
  invitation := public.create_group_invitation(test_group_id, details, jsonb_build_array(operation), null);
  if invitation->>'status' is distinct from 'ok' then
    raise exception 'Retry publication failed';
  end if;
  insert into invite_fixtures values ('generic', invitation->>'token');
  if jsonb_array_length(public.load_shared_operations(test_group_id)) is distinct from 1 then
    raise exception 'Publication duplicated expense';
  end if;
end $$;

-- Knowing a group UUID cannot reveal metadata or operations.
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000002', true);
do $$
declare test_group_id uuid := '20000000-0000-0000-0000-000000000001'; token text; result jsonb;
begin
  if exists (select 1 from public.expense_groups where id = test_group_id) then raise exception 'RLS exposed group'; end if;
  if exists (select 1 from public.shared_group_operations o where o.group_id = test_group_id) then raise exception 'RLS exposed operations'; end if;
  begin
    perform public.get_shared_group(test_group_id);
    raise exception 'Outsider read allowed';
  exception when insufficient_privilege then null;
  end;
  select f.token into token from invite_fixtures f where f.name = 'target';
  result := public.preview_group_invitation(token);
  if result->>'participant_name' is distinct from 'Alex' then
    raise exception 'Target preview failed';
  end if;
  if exists (select 1 from public.expense_groups where id = test_group_id) then raise exception 'Preview granted access'; end if;
  result := public.join_shared_group(token, 'Unrelated name');
  if (result->'group'->>'member_key')::integer is distinct from 7 then
    raise exception 'Participant identity lost';
  end if;
  result := public.join_shared_group(token, 'Unrelated name');
  if jsonb_array_length(result->'group'->'participants') is distinct from 2 then
    raise exception 'Join duplicated participant';
  end if;
  if (public.load_shared_operations(test_group_id)->0->>'amount')::integer is distinct from 101 then
    raise exception 'History not visible';
  end if;

  -- A denied action must not skip either of the other permission checks.
  begin
    update public.expense_groups
    set currency_code = 'USD'
    where id = test_group_id;

    if (select currency_code from public.expense_groups where id = test_group_id) is distinct from 'UAH' then
      raise exception 'Shared currency could be changed directly';
    end if;
  exception when insufficient_privilege then null;
  end;

  begin
    perform public.create_group_invitation(test_group_id, '{}'::jsonb, '[]'::jsonb, null);
    raise exception 'Member created invitation';
  exception when insufficient_privilege then null;
  end;

  begin
    perform public.revoke_group_invitations(test_group_id);
    raise exception 'Member revoked invitations';
  exception when insufficient_privilege then null;
  end;
end $$;

select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000003', true);
do $$
declare
  test_group_id uuid := '20000000-0000-0000-0000-000000000001';
  token text;
  result jsonb;
  operations jsonb;
  transfer jsonb := '{
    "id": "30000000-0000-0000-0000-000000000002",
    "title": "Transfer",
    "category_emoji": "T",
    "payer_key": 8,
    "recipient_key": 7,
    "split_keys": [],
    "day": "2026-12-11",
    "amount": 25,
    "currency_code": "UAH"
  }';
begin
  select f.token into token from invite_fixtures f where f.name = 'target';
  if public.join_shared_group(token, 'Alex')->>'status' is distinct from 'occupied' then
    raise exception 'Target link reused';
  end if;
  select f.token into token from invite_fixtures f where f.name = 'generic';
  result := public.join_shared_group(token, 'Alex');
  if (result->'group'->>'member_key')::integer is distinct from 8 then
    raise exception 'Name matched existing participant';
  end if;
  if jsonb_array_length(public.list_shared_groups()) is distinct from 1 then
    raise exception 'Joined group missing';
  end if;

  perform public.add_shared_operation(test_group_id, transfer);
  perform public.add_shared_operation(test_group_id, transfer);

  begin
    perform public.add_shared_operation(test_group_id, transfer || '{"amount": 50}'::jsonb);
    raise exception 'Changed retry accepted';
  exception when unique_violation then
    if sqlerrm <> 'Operation conflict' then raise; end if;
  end;

  operations := public.load_shared_operations(test_group_id);
  if jsonb_array_length(operations) is distinct from 2 then
    raise exception 'Operation retry duplicated';
  end if;
  if not operations @> jsonb_build_array(transfer) then
    raise exception 'Retry changed the original transfer';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000001', true);
do $$
declare
  test_group_id uuid := '20000000-0000-0000-0000-000000000001';
  result jsonb;
  updated_details jsonb := '{
    "name": "Trip renamed",
    "emoji": "T",
    "currency_code": "UAH",
    "participants": [
      {"key": 8, "name": "Alex"},
      {"key": 7, "name": "Alex"},
      {"key": 0, "name": "Owner"}
    ],
    "next_key": 9,
    "admin_key": 0
  }';
begin
  result := public.edit_shared_group(test_group_id, 1, '{}'::jsonb);
  if result->>'status' is distinct from 'conflict' then
    raise exception 'Stale group edit accepted';
  end if;
  result := public.edit_shared_group(test_group_id, 2, updated_details);
  if result->>'status' is distinct from 'ok' then
    raise exception 'Stable-key edit failed: %', result->>'status';
  end if;
  -- The old tables must not allow the shared snapshot to be bypassed.
  update public.expense_groups set currency_code = 'USD' where id = test_group_id;
  if (select currency_code from public.expense_groups where id = test_group_id) is distinct from 'UAH' then
    raise exception 'Shared currency could be changed directly';
  end if;
  insert into invite_fixtures values ('expired', public.create_group_invitation(test_group_id, '{}'::jsonb, '[]'::jsonb, null)->>'token');
  perform public.revoke_group_invitations(test_group_id);
end $$;

-- Every case uses a fresh operation ID so replay checks cannot mask validation.
do $$
declare
  test_group_id uuid := '20000000-0000-0000-0000-000000000001';
  expense jsonb := '{
    "title": "Lunch",
    "category_emoji": "Food",
    "payer_key": 0,
    "split_keys": [0, 7],
    "day": "2026-12-12",
    "amount": 100,
    "currency_code": "UAH"
  }';
  invalid_case record;
  valid_amount bigint;
  candidate jsonb;
begin
  for invalid_case in
    select * from (values
      ('missing payer', '{"payer_key": null}'),
      ('unknown payer', '{"payer_key": 99}'),
      ('missing amount', '{"amount": null}'),
      ('negative amount', '{"amount": -1}'),
      ('zero amount', '{"amount": 0}'),
      ('amount above limit', '{"amount": 9007199254740992}'),
      ('blank title', '{"title": " "}'),
      ('missing emoji', '{"category_emoji": null}'),
      ('missing day', '{"day": null}'),
      ('wrong currency', '{"currency_code": "USD"}'),
      ('missing currency', '{"currency_code": null}'),
      ('empty split', '{"split_keys": []}'),
      ('duplicate participant', '{"split_keys": [7, 7]}'),
      ('unknown participant', '{"split_keys": [99]}'),
      ('null participant', '{"split_keys": [null]}'),
      ('self transfer', '{"recipient_key": 0, "split_keys": []}'),
      ('unknown recipient', '{"recipient_key": 99, "split_keys": []}'),
      ('transfer with split', '{"recipient_key": 7, "split_keys": [7]}')
    ) as cases(label, changes)
  loop
    candidate := expense || invalid_case.changes::jsonb;
    candidate := candidate || jsonb_build_object('id', gen_random_uuid());
    begin
      perform public.add_shared_operation(test_group_id, candidate);
      raise exception 'Accepted invalid operation: %', invalid_case.label;
    exception when sqlstate '22023' then
      if sqlerrm <> 'Invalid operation' then raise; end if;
    end;
  end loop;

  -- Both ends of the allowed range are inclusive.
  foreach valid_amount in array array[1, 9007199254740991] loop
    candidate := expense || jsonb_build_object('id', gen_random_uuid(), 'amount', valid_amount);
    perform public.add_shared_operation(test_group_id, candidate);
  end loop;
  if jsonb_array_length(public.load_shared_operations(test_group_id)) is distinct from 4 then
    raise exception 'Expected two existing operations and two valid boundary amounts';
  end if;
end $$;

reset role;
update public.group_invitations set revoked = false, expires_at = now() - interval '1 minute'
  where token_hash = sha256(convert_to((select token from invite_fixtures where name = 'expired'), 'UTF8'));
set local role authenticated;
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000004', true);
do $$
declare token text;
begin
  select f.token into token from invite_fixtures f where f.name = 'generic';
  if public.preview_group_invitation(token)->>'status' is distinct from 'revoked' then
    raise exception 'Revoked link accepted';
  end if;
  select f.token into token from invite_fixtures f where f.name = 'expired';
  if public.preview_group_invitation(token)->>'status' is distinct from 'expired' then
    raise exception 'Expired link accepted';
  end if;
end $$;

reset role;
rollback;
