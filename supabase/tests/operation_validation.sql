-- Exercise both authenticated entry points with identical operation payloads.
begin;
insert into auth.users(id) values ('10000000-0000-0000-0000-000000000071');
set local role authenticated;
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000071', true);
do $$
declare
  details jsonb := '{
    "name":"Trip","emoji":"T","currency_code":"UAH","next_key":2,"admin_key":0,
    "participants":[{"key":0,"name":"Alex"},{"key":1,"name":"Sam"}]
  }';
  expense jsonb := '{
    "title":"Bus","category_emoji":"B","currency_code":"UAH","amount":101,
    "day":"2026-01-01","payer_key":0,"split_keys":[0,1]
  }';
  category jsonb := '{"category_key":"bus","category_name":"Bus","category_builtin":true}';
  transfer jsonb := '{"recipient_key":1,"split_keys":[]}';
  sample record;
  operation jsonb;
  snapshot jsonb;
  shared_id uuid := gen_random_uuid();
  personal_ok boolean;
  shared_ok boolean;
begin
  perform public.create_group_invitation(shared_id, details, '[]', null);
  for sample in select * from (values
    ('legacy expense', '{}'::jsonb, true),
    ('category', category, true),
    ('legacy category', category - 'category_builtin', true),
    ('transfer', transfer, true),
    ('transfer category', transfer || category, false),
    ('blank category', category || '{"category_name":" "}', false),
    ('duplicate split', '{"split_keys":[0,0]}', false),
    ('unknown payer', '{"payer_key":3}', false),
    ('self transfer', transfer || '{"recipient_key":0}', false),
    ('wrong currency', '{"currency_code":"USD"}', false),
    ('zero amount', '{"amount":0}', false),
    ('missing title', '{"title":null}', false)
  ) as cases(label, patch, expected) loop
    operation := expense || sample.patch || jsonb_build_object('id', gen_random_uuid());
    snapshot := jsonb_build_object('group', details, 'operations', jsonb_build_array(operation));
    begin
      perform public.sync_personal_group(auth.uid(), gen_random_uuid(), 0, gen_random_uuid(), snapshot);
      personal_ok := true;
    exception when invalid_parameter_value then personal_ok := false;
    end;
    begin
      perform public.add_shared_operation(shared_id, operation);
      shared_ok := true;
    exception when invalid_parameter_value then shared_ok := false;
    end;
    if personal_ok <> sample.expected or shared_ok <> sample.expected then
      raise exception '%: personal %, shared %, expected %', sample.label, personal_ok, shared_ok, sample.expected;
    end if;
  end loop;
end;
$$;
rollback;
