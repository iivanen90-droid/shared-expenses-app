begin;
do $$
declare
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  g uuid := gen_random_uuid();
begin
  insert into auth.users(id) values (a), (b);
  perform set_config('request.jwt.claim.sub', a::text, true);
  perform public.create_expense_group(g, a, 'Trip', 'T', 'UAH', array['A','B']);
  insert into group_sharing_private.personal_versions(id, owner_id, revision, change_id)
    values (g, a, 1, gen_random_uuid());
  assert (select version from public.group_sync_signals where account_id = a) = 1;
  insert into public.shared_groups(group_id, participants, next_key) values (g,'[]',2);
  insert into public.group_memberships(group_id,user_id) values (g,a),(g,b);
  insert into public.shared_group_operations(group_id,id,payload) values (g,gen_random_uuid(),'{}');
  assert (select version from public.group_sync_signals where account_id = b) = 2;
  delete from public.group_memberships where group_id = g and user_id = b;
  update public.shared_groups set revision = 2 where group_id = g;
  assert (select version from public.group_sync_signals where account_id = b) = 3;
  assert (select version from public.group_sync_signals where account_id = a) = 4;
end $$;
set local role authenticated;
do $$
begin
  assert (select count(*) from public.group_sync_signals) = 1;
  assert (select account_id from public.group_sync_signals) = auth.uid();
  assert not has_table_privilege('anon','public.group_sync_signals','select');
  assert not has_table_privilege('authenticated','public.group_sync_signals','update');
end $$;
rollback;
