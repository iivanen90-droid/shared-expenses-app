begin;

-- Realtime only invalidates an account's cache. Data still comes from authorized RPCs.
create table public.group_sync_signals (
  account_id uuid primary key references auth.users(id) on delete cascade,
  version bigint not null default 1
);
alter table public.group_sync_signals enable row level security;
revoke all on public.group_sync_signals from public, anon, authenticated;
grant select on public.group_sync_signals to authenticated;
create policy read_own_signal on public.group_sync_signals for select to authenticated
  using (account_id = (select auth.uid()));

-- Internal triggers must also notify other members and users whose membership just ended.
create function group_sharing_private.notify_group_sync()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  recipient uuid;
begin
  if tg_table_name = 'personal_versions' then
    recipient := new.owner_id;
  elsif tg_table_name = 'group_memberships' then
    if tg_op = 'DELETE' then
      recipient := old.user_id;
    else
      recipient := new.user_id;
    end if;
  else
    -- A generic invitation updates the group before inserting the joining member.
    -- Lock the current members and the caller together before either trigger writes.
    if tg_table_name = 'shared_groups' then
      perform account_id from public.group_sync_signals
        where account_id in (
          select user_id from public.group_memberships where group_id = new.group_id
          union all select auth.uid()
        )
        order by account_id
        for no key update;
    end if;

    insert into public.group_sync_signals as signals(account_id)
      select user_id from public.group_memberships where group_id = new.group_id order by user_id
      on conflict (account_id) do update set version = signals.version + 1;
    return null;
  end if;

  insert into public.group_sync_signals as signals(account_id)
    select id from auth.users where id = recipient
    on conflict (account_id) do update set version = signals.version + 1;
  return null;
end $$;
revoke all on function group_sharing_private.notify_group_sync() from public, anon, authenticated;

create trigger personal_signal after insert or update on group_sharing_private.personal_versions
  for each row execute function group_sharing_private.notify_group_sync();
create trigger membership_signal after insert or delete on public.group_memberships
  for each row execute function group_sharing_private.notify_group_sync();
create trigger group_signal after update on public.shared_groups
  for each row execute function group_sharing_private.notify_group_sync();
create trigger operation_signal after insert on public.shared_group_operations
  for each row execute function group_sharing_private.notify_group_sync();

-- Existing members also need a lockable row before their first simultaneous joins.
insert into public.group_sync_signals(account_id, version)
  select distinct user_id, 0 from public.group_memberships
  on conflict (account_id) do nothing;

alter publication supabase_realtime add table public.group_sync_signals;
commit;
