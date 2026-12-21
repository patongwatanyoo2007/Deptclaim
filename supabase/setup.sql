insert into storage.buckets (id, name, public)
values ('profile-photos', 'profile-photos', true)
on conflict (id) do update set public = true;

drop policy if exists "Profile photos are publicly readable" on storage.objects;
create policy "Profile photos are publicly readable"
on storage.objects for select
to public
using (bucket_id = 'profile-photos');

drop policy if exists "Users upload their own profile photos" on storage.objects;
create policy "Users upload their own profile photos"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'profile-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "Users delete their own profile photos" on storage.objects;
create policy "Users delete their own profile photos"
on storage.objects for delete
to authenticated
using (
  bucket_id = 'profile-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

create table if not exists public.departments (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null unique,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

insert into public.departments (code, name)
values
  ('HQ', 'ส่วนกลาง'),
  ('IT', 'เทคโนโลยีสารสนเทศ'),
  ('ADM', 'ธุรการและจัดซื้อ'),
  ('FIN', 'การเงินและบัญชี')
on conflict (code) do update
set name = excluded.name, active = true;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text,
  display_name text not null,
  department_id uuid not null references public.departments(id),
  role text not null default 'staff'
    check (role in ('staff', 'approver', 'finance', 'admin')),
  created_at timestamptz not null default now()
);

alter table public.profiles
  add column if not exists username text;

do $$
declare
  existing_profile record;
  base_username text;
  assigned_username text;
begin
  for existing_profile in
    select profiles.id, users.email
    from public.profiles as profiles
    left join auth.users as users on users.id = profiles.id
    where profiles.username is null
    order by profiles.id
  loop
    base_username := lower(split_part(coalesce(existing_profile.email, ''), '@', 1));
    if base_username !~ '^[a-z0-9][a-z0-9._-]{2,31}$'
       or exists (
         select 1
         from public.profiles
         where lower(username) = base_username
           and id <> existing_profile.id
       ) then
      loop
        assigned_username :=
          'user_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 27);
        exit when not exists (
          select 1
          from public.profiles
          where lower(username) = assigned_username
            and id <> existing_profile.id
        );
      end loop;
    else
      assigned_username := base_username;
    end if;

    update public.profiles
    set username = assigned_username
    where id = existing_profile.id;
  end loop;
end;
$$;

alter table public.profiles
  drop constraint if exists profiles_username_format_check;
alter table public.profiles
  add constraint profiles_username_format_check
  check (
    username is null
    or username ~ '^[a-z0-9][a-z0-9._-]{2,31}$'
  );
create unique index if not exists profiles_username_lower_unique
  on public.profiles (lower(username))
  where username is not null;

create or replace function public.create_profile_for_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  assigned_department uuid;
  assigned_username text;
begin
  assigned_username := lower(btrim(coalesce(new.raw_user_meta_data ->> 'username', '')));
  if assigned_username = '' then
    assigned_username :=
      'user_' || substr(replace(new.id::text, '-', ''), 1, 27);
  end if;

  select id into assigned_department
  from public.departments
  where id::text = new.raw_user_meta_data ->> 'department_id'
    and active;

  if assigned_department is null then
    select id into assigned_department
    from public.departments
    where code = 'HQ' and active;
  end if;

  insert into public.profiles (id, username, display_name, department_id)
  values (
    new.id,
    assigned_username,
    coalesce(
      nullif(new.raw_user_meta_data ->> 'display_name', ''),
      nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
      'ผู้ใช้ DeptClaim'
    ),
    assigned_department
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists create_profile_after_signup on auth.users;
create trigger create_profile_after_signup
after insert on auth.users
for each row execute function public.create_profile_for_auth_user();

insert into public.profiles (id, username, display_name, department_id)
select
  users.id,
  coalesce(
    nullif(lower(btrim(users.raw_user_meta_data ->> 'username')), ''),
    'user_' || substr(replace(users.id::text, '-', ''), 1, 27)
  ),
  coalesce(
    nullif(users.raw_user_meta_data ->> 'display_name', ''),
    nullif(split_part(coalesce(users.email, ''), '@', 1), ''),
    'ผู้ใช้ DeptClaim'
  ),
  departments.id
from auth.users as users
cross join public.departments
where departments.code = 'HQ'
on conflict (id) do nothing;

create or replace function public.lookup_auth_email_for_username(input_username text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select users.email
  from public.profiles as profiles
  join auth.users as users on users.id = profiles.id
  where lower(profiles.username) = lower(btrim(input_username))
     or lower(users.raw_user_meta_data ->> 'username') =
        lower(btrim(input_username))
  order by case
    when lower(profiles.username) = lower(btrim(input_username)) then 0
    else 1
  end
  limit 1;
$$;

revoke all on function public.lookup_auth_email_for_username(text)
  from public, anon, authenticated;
grant execute on function public.lookup_auth_email_for_username(text)
  to service_role;

create sequence if not exists public.request_code_seq start with 250;

create table if not exists public.requests (
  id uuid primary key default gen_random_uuid(),
  request_code text not null unique
    default ('REQ-' || lpad(nextval('public.request_code_seq')::text, 4, '0')),
  requester_id uuid not null references public.profiles(id),
  requester_name text not null,
  department_id uuid not null references public.departments(id),
  item text not null,
  category text not null,
  quantity integer not null check (quantity > 0),
  unit text not null,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'paid')),
  action_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.requests
  drop constraint if exists requests_requester_id_fkey;
alter table public.requests
  alter column requester_id drop not null;
alter table public.requests
  add constraint requests_requester_id_fkey
  foreign key (requester_id) references public.profiles(id) on delete set null;

alter table public.requests
  drop constraint if exists requests_action_by_fkey;
alter table public.requests
  add constraint requests_action_by_fkey
  foreign key (action_by) references public.profiles(id) on delete set null;

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  request_id uuid references public.requests(id) on delete set null,
  event_type text not null,
  title text not null,
  body text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz
);

alter table public.notifications
  drop constraint if exists notifications_event_type_check;
alter table public.notifications
  add constraint notifications_event_type_check
  check (event_type in (
    'request_submitted',
    'request_approved',
    'request_rejected',
    'request_paid',
    'request_ready_for_payment'
  ));

create index if not exists requests_requester_created_idx
  on public.requests (requester_id, created_at desc);
create index if not exists requests_department_status_idx
  on public.requests (department_id, status, created_at desc);
create index if not exists notifications_recipient_created_idx
  on public.notifications (recipient_id, created_at desc);

create or replace function public.update_own_display_name(new_display_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_user_id uuid := auth.uid();
  normalized_name text := btrim(new_display_name);
begin
  if current_user_id is null then
    raise exception 'กรุณาเข้าสู่ระบบก่อนแก้ไขโปรไฟล์';
  end if;

  if normalized_name is null or char_length(normalized_name) not between 1 and 100 then
    raise exception 'ชื่อต้องมีความยาว 1 ถึง 100 ตัวอักษร';
  end if;

  update public.profiles
  set display_name = normalized_name
  where id = current_user_id;

  if not found then
    raise exception 'ไม่พบโปรไฟล์ผู้ใช้';
  end if;

  update auth.users
  set raw_user_meta_data =
    coalesce(raw_user_meta_data, '{}'::jsonb)
    || jsonb_build_object('display_name', normalized_name)
  where id = current_user_id;
end;
$$;

create or replace function public.can_delete_own_account()
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_user_id uuid := auth.uid();
begin
  if current_user_id is null then
    raise exception 'กรุณาเข้าสู่ระบบก่อนลบบัญชี';
  end if;

  return not (
    exists (
      select 1 from public.profiles
      where id = current_user_id and role = 'admin'
    )
    and (
      select count(*) from public.profiles where role = 'admin'
    ) <= 1
  );
end;
$$;

create or replace function public.delete_own_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_user_id uuid := auth.uid();
begin
  if current_user_id is null then
    raise exception 'กรุณาเข้าสู่ระบบก่อนลบบัญชี';
  end if;

  if not public.can_delete_own_account() then
    raise exception 'ไม่สามารถลบบัญชีผู้ดูแลระบบคนสุดท้ายได้';
  end if;

  update public.requests
  set requester_name = 'Deleted user',
      requester_id = null
  where requester_id = current_user_id;

  delete from auth.users
  where id = current_user_id;

  if not found then
    raise exception 'ไม่พบบัญชีผู้ใช้';
  end if;
end;
$$;

create or replace function public.prepare_request()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  requester_profile public.profiles%rowtype;
begin
  select * into requester_profile
  from public.profiles
  where id = auth.uid();

  if requester_profile.id is null then
    raise exception 'ไม่พบโปรไฟล์ผู้ใช้ กรุณาออกจากระบบแล้วเข้าสู่ระบบใหม่';
  end if;

  if tg_op = 'INSERT' then
    if requester_profile.role not in ('staff', 'admin') then
      raise exception 'บัญชีนี้ไม่มีสิทธิ์สร้างคำขอ';
    end if;
    new.requester_id := auth.uid();
    new.requester_name := requester_profile.display_name;
    new.department_id := requester_profile.department_id;
    new.status := 'pending';
    new.action_by := null;
  else
    new.action_by := auth.uid();
    new.updated_at := now();
  end if;

  return new;
end;
$$;

drop trigger if exists prepare_request_before_write on public.requests;
create trigger prepare_request_before_write
before insert or update on public.requests
for each row execute function public.prepare_request();

create or replace function public.notify_request_submitted()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.notifications (recipient_id, request_id, event_type, title, body)
  select
    profiles.id,
    new.id,
    'request_submitted',
    'มีคำขอเบิกใหม่',
    new.request_code || ' · ' || new.item
  from public.profiles as profiles
  where profiles.id <> new.requester_id
    and (
      profiles.role = 'admin'
      or (
        profiles.role = 'approver'
        and profiles.department_id = new.department_id
      )
    );

  return new;
end;
$$;

create or replace function public.notify_request_status_changed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  notification_type text;
  notification_title text;
  notification_body text;
begin
  if old.status is not distinct from new.status then
    return new;
  end if;

  notification_type := case new.status
    when 'approved' then 'request_approved'
    when 'rejected' then 'request_rejected'
    when 'paid' then 'request_paid'
    else null
  end;
  if notification_type is null then
    return new;
  end if;

  notification_title := case new.status
    when 'approved' then 'คำขอได้รับการอนุมัติ'
    when 'rejected' then 'คำขอไม่ได้รับการอนุมัติ'
    when 'paid' then 'ดำเนินการจ่ายเงินแล้ว'
  end;
  notification_body := new.request_code || ' · ' || new.item;

  if new.requester_id is not null then
    insert into public.notifications (recipient_id, request_id, event_type, title, body)
    values (
      new.requester_id,
      new.id,
      notification_type,
      notification_title,
      notification_body
    );
  end if;

  if new.status = 'approved' then
    insert into public.notifications (recipient_id, request_id, event_type, title, body)
    select
      profiles.id,
      new.id,
      'request_ready_for_payment',
      'มีคำขอรอจ่ายเงิน',
      new.request_code || ' · ' || new.item
    from public.profiles as profiles
    where profiles.role in ('finance', 'admin')
      and profiles.id is distinct from new.requester_id;
  end if;

  return new;
end;
$$;

drop trigger if exists notify_approvers_after_request_insert on public.requests;
create trigger notify_approvers_after_request_insert
after insert on public.requests
for each row execute function public.notify_request_submitted();

drop trigger if exists notify_requester_after_status_update on public.requests;
create trigger notify_requester_after_status_update
after update of status on public.requests
for each row execute function public.notify_request_status_changed();

alter table public.departments enable row level security;
alter table public.profiles enable row level security;
alter table public.requests enable row level security;
alter table public.notifications enable row level security;

drop policy if exists "Authenticated users can view active departments" on public.departments;
drop policy if exists "Anyone can view active departments" on public.departments;
create policy "Anyone can view active departments"
on public.departments for select
to anon, authenticated
using (active);

drop policy if exists "Users can view their own profile" on public.profiles;
create policy "Users can view their own profile"
on public.profiles for select
to authenticated
using (id = auth.uid());

drop policy if exists "Users can view permitted requests" on public.requests;
create policy "Users can view permitted requests"
on public.requests for select
to authenticated
using (
  requester_id = auth.uid()
  or exists (
    select 1
    from public.profiles as viewer
    where viewer.id = auth.uid()
      and (
        viewer.role = 'admin'
        or (
          viewer.role = 'approver'
          and viewer.department_id = requests.department_id
        )
        or (
          viewer.role = 'finance'
          and requests.status in ('approved', 'paid')
        )
      )
  )
);

drop policy if exists "Staff can create their own requests" on public.requests;
create policy "Staff can create their own requests"
on public.requests for insert
to authenticated
with check (
  requester_id = auth.uid()
  and status = 'pending'
  and exists (
    select 1
    from public.profiles as requester
    where requester.id = auth.uid()
      and requester.role in ('staff', 'admin')
      and requester.department_id = requests.department_id
  )
);

drop policy if exists "Approvers can decide pending requests" on public.requests;
create policy "Approvers can decide pending requests"
on public.requests for update
to authenticated
using (
  status = 'pending'
  and exists (
    select 1
    from public.profiles as reviewer
    where reviewer.id = auth.uid()
      and (
        reviewer.role = 'admin'
        or (
          reviewer.role = 'approver'
          and reviewer.department_id = requests.department_id
        )
      )
  )
)
with check (
  status in ('approved', 'rejected')
  and action_by = auth.uid()
);

drop policy if exists "Finance can mark approved requests as paid" on public.requests;
create policy "Finance can mark approved requests as paid"
on public.requests for update
to authenticated
using (
  status = 'approved'
  and exists (
    select 1 from public.profiles as finance_user
    where finance_user.id = auth.uid()
      and finance_user.role in ('finance', 'admin')
  )
)
with check (status = 'paid' and action_by = auth.uid());

drop policy if exists "Users can view their own notifications" on public.notifications;
create policy "Users can view their own notifications"
on public.notifications for select
to authenticated
using (recipient_id = auth.uid());

drop policy if exists "Users can mark their own notifications as read" on public.notifications;
create policy "Users can mark their own notifications as read"
on public.notifications for update
to authenticated
using (recipient_id = auth.uid())
with check (recipient_id = auth.uid());

revoke all on public.departments, public.profiles, public.requests, public.notifications
from anon, authenticated;
grant select on public.departments to anon, authenticated;
grant select on public.profiles, public.requests, public.notifications
to authenticated;
grant insert (item, category, quantity, unit) on public.requests to authenticated;
grant update (status) on public.requests to authenticated;
grant update (read_at) on public.notifications to authenticated;
grant usage, select on sequence public.request_code_seq to authenticated;
revoke all on function public.update_own_display_name(text) from public, anon, authenticated;
revoke all on function public.can_delete_own_account() from public, anon, authenticated;
revoke all on function public.delete_own_account() from public, anon, authenticated;
grant execute on function public.update_own_display_name(text) to authenticated;
grant execute on function public.can_delete_own_account() to authenticated;
grant execute on function public.delete_own_account() to authenticated;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'requests'
  ) then
    alter publication supabase_realtime add table public.requests;
  end if;
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'notifications'
  ) then
    alter publication supabase_realtime add table public.notifications;
  end if;
end;
$$;

-- New accounts are staff by default. Assign elevated roles only to trusted users:
-- update public.profiles
-- set role = 'approver'
-- where id = (select id from auth.users where email = 'approver@example.com');
-- Use 'finance' for finance users and 'admin' only for trusted administrators.

notify pgrst, 'reload schema';
