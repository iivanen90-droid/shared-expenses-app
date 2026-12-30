begin;
insert into auth.users(id) values ('10000000-0000-0000-0000-000000000011'), ('10000000-0000-0000-0000-000000000012');
set local role authenticated;
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000011', true);
do $$
declare
  account uuid := auth.uid();
  other uuid := '10000000-0000-0000-0000-000000000012';
  group_id uuid := gen_random_uuid();
  change_id uuid := gen_random_uuid();
  payload jsonb := '{
    "group":{"name":"Trip","emoji":"T","currency_code":"UAH","next_key":8,
      "participants":[{"key":2,"name":"A"},{"key":7,"name":"B"}]},
    "operations":[{"id":"30000000-0000-0000-0000-000000000011","title":"Bus","category_emoji":"B",
      "currency_code":"UAH","amount":101,"day":"2026-01-01","payer_key":2,"split_keys":[2,7]}]
  }';
  changed jsonb;
  rows jsonb;
  response jsonb;
begin
  assert public.sync_personal_group(account, group_id, 0, change_id, payload) = 1;
  assert public.sync_personal_group(account, group_id, 0, change_id, payload) = 1;
  rows := public.list_personal_groups(account);
  assert jsonb_array_length(rows) = 1;
  assert rows->0->'operations' = payload->'operations';
  assert public.list_personal_groups(other) = '[]'::jsonb;
  delete from public.expense_groups where id = group_id;
  assert not found;
  begin
    perform public.sync_personal_group(other, group_id, 1, gen_random_uuid(), null);
    raise exception 'Spoofed account accepted';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claim.sub', other::text, true);
  assert public.list_personal_groups(other) = '[]'::jsonb;
  begin
    perform public.sync_personal_group(other, group_id, 1, gen_random_uuid(), null);
    raise exception 'Foreign delete accepted';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claim.sub', account::text, true);
  begin
    changed := jsonb_set(payload, '{operations,0,split_keys}', '[2,2]');
    perform public.sync_personal_group(account, group_id, 1, gen_random_uuid(), changed);
    raise exception 'Invalid participants accepted';
  exception when invalid_parameter_value then null;
  end;
  changed := jsonb_set(payload, '{operations}', '[]');
  assert public.sync_personal_group(account, group_id, 1, gen_random_uuid(), changed) = 2;
  assert public.list_personal_groups(account)->0->'operations' = '[]'::jsonb;
  begin
    perform public.sync_personal_group(account, group_id, 1, gen_random_uuid(), payload);
    raise exception 'Stale revision accepted';
  exception when unique_violation then null;
  end;
  response := public.create_group_invitation(group_id, payload->'group', payload->'operations', null);
  assert response->>'status' = 'conflict';
  change_id := gen_random_uuid();
  assert public.sync_personal_group(account, group_id, 2, change_id, null) = 3;
  assert public.sync_personal_group(account, group_id, 2, change_id, null) = 3;
  assert public.list_personal_groups(account)->0->>'deleted' = 'true';
  begin
    perform public.sync_personal_group(account, group_id, 0, gen_random_uuid(), payload);
    raise exception 'Deleted group resurrected';
  exception when unique_violation then null;
  end;
  group_id := gen_random_uuid();
  assert public.sync_personal_group(account, group_id, 0, gen_random_uuid(), payload) = 1;
  changed := (payload->'group') || jsonb_build_object('sync_revision', 1);
  response := public.create_group_invitation(group_id, changed, payload->'operations', null);
  assert response->>'status' = 'ok';
  assert jsonb_array_length(public.load_shared_operations(group_id)) = 1;
  begin
    perform public.sync_personal_group(account, group_id, 0, gen_random_uuid(), null);
    raise exception 'Shared group overwritten';
  exception when unique_violation then null;
  end;
end;
$$;
rollback;
