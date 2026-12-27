-- Initial cloud schema for C.
-- Run this migration in the Supabase SQL editor before connecting the iOS app.

create table public.profiles (
    id uuid primary key references auth.users (id) on delete cascade,
    username text not null unique check (username ~ '^[a-z0-9_]{3,24}$'),
    display_name text not null check (char_length(display_name) between 1 and 40),
    created_at timestamptz not null default now()
);

create or replace function public.create_profile_for_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    requested_username text;
    requested_display_name text;
begin
    requested_username := lower(coalesce(new.raw_user_meta_data ->> 'username', ''));
    requested_display_name := trim(coalesce(new.raw_user_meta_data ->> 'display_name', requested_username));

    if requested_username !~ '^[a-z0-9_]{3,24}$' then
        raise exception 'Username must be 3–24 characters using letters, numbers, or underscores.';
    end if;
    if char_length(requested_display_name) < 1 or char_length(requested_display_name) > 40 then
        raise exception 'Display name must be 1–40 characters.';
    end if;

    insert into public.profiles (id, username, display_name)
    values (new.id, requested_username, requested_display_name);
    return new;
end;
$$;

create trigger on_auth_user_created_profile
    after insert on auth.users
    for each row execute function public.create_profile_for_new_user();

create table public.prompt_catalog (
    slot smallint primary key check (slot between 0 and 20),
    item text not null
);

insert into public.prompt_catalog (slot, item) values
    (0, 'Take a picture with someone you love.'),
    (1, 'Take a picture of something you find beautiful.'),
    (2, 'Take a picture of yourself doing something you enjoy.'),
    (3, 'Capture a moment that made you smile.'),
    (4, 'Photograph something that reminds you of your childhood.'),
    (5, 'Capture something you are grateful for.'),
    (6, 'Take a picture of somewhere you feel at peace.'),
    (7, 'Photograph something most people would walk past.'),
    (8, 'Capture a moment you wish could last forever.'),
    (9, 'Take a picture of something that feels like home.'),
    (10, 'Photograph something that inspires you.'),
    (11, 'Capture a little thing that made today better.'),
    (12, 'Take a picture of something that makes you feel alive.'),
    (13, 'Photograph something you would miss if it were gone.'),
    (14, 'Capture an ordinary moment worth remembering.'),
    (15, 'Take a picture of something you are proud of.'),
    (16, 'Photograph a place that holds a special memory.'),
    (17, 'Capture something that brings you comfort.'),
    (18, 'Take a picture of someone who makes your life better.'),
    (19, 'Photograph a moment of stillness.'),
    (20, 'Capture something you never want to forget.')
on conflict (slot) do update set item = excluded.item;

create or replace function public.get_today_prompt()
returns table (prompt_id text, item text, deadline timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
    with utc_day as (
        select timezone('UTC', now())::date as day
    ),
    daily_slot as (
        select
            day,
            mod(day - date '1970-01-01', 21)::smallint as slot
        from utc_day
    )
    select
        (daily_slot.day - date '1970-01-01')::text as prompt_id,
        prompt_catalog.item,
        ((daily_slot.day + 1)::timestamp at time zone 'UTC') as deadline
    from daily_slot
    join public.prompt_catalog on prompt_catalog.slot = daily_slot.slot;
$$;

create table public.blocks (
    blocker_id uuid not null references public.profiles (id) on delete cascade,
    blocked_id uuid not null references public.profiles (id) on delete cascade,
    created_at timestamptz not null default now(),
    primary key (blocker_id, blocked_id),
    check (blocker_id <> blocked_id)
);

create table public.friend_requests (
    id uuid primary key default gen_random_uuid(),
    user_low uuid not null references public.profiles (id) on delete cascade,
    user_high uuid not null references public.profiles (id) on delete cascade,
    requested_by uuid not null references public.profiles (id) on delete cascade,
    status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    check (user_low < user_high),
    check (requested_by in (user_low, user_high)),
    unique (user_low, user_high)
);

create index friend_requests_incoming_idx
    on public.friend_requests (user_high, status, created_at desc);
create index friend_requests_low_idx
    on public.friend_requests (user_low, status, created_at desc);

create or replace function public.end_friendship_when_blocked()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    update public.friend_requests
    set status = 'declined', updated_at = now()
    where user_low = least(new.blocker_id, new.blocked_id)
      and user_high = greatest(new.blocker_id, new.blocked_id)
      and status in ('pending', 'accepted');
    return new;
end;
$$;

create trigger block_ends_friendship
    after insert on public.blocks
    for each row execute function public.end_friendship_when_blocked();

create or replace function public.is_friend(other_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select auth.uid() is not null
       and other_user <> auth.uid()
       and exists (
            select 1
            from public.friend_requests as request
            where request.status = 'accepted'
              and request.user_low = least(auth.uid(), other_user)
              and request.user_high = greatest(auth.uid(), other_user)
       )
       and not exists (
            select 1 from public.blocks as block
            where (block.blocker_id = auth.uid() and block.blocked_id = other_user)
               or (block.blocker_id = other_user and block.blocked_id = auth.uid())
       );
$$;

create or replace function public.find_profile_by_username(search_username text)
returns table (id uuid, username text, display_name text)
language sql
stable
security definer
set search_path = ''
as $$
    select profile.id, profile.username, profile.display_name
    from public.profiles as profile
    where auth.uid() is not null
      and lower(profile.username) = lower(trim(search_username))
      and profile.id <> auth.uid()
      and not exists (
          select 1 from public.blocks as block
          where (block.blocker_id = auth.uid() and block.blocked_id = profile.id)
             or (block.blocker_id = profile.id and block.blocked_id = auth.uid())
      )
    limit 1;
$$;

create or replace function public.send_friend_request(search_username text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    target_id uuid;
    current_low uuid;
    current_high uuid;
    new_request_id uuid;
    existing_request public.friend_requests%rowtype;
begin
    if auth.uid() is null then
        raise exception 'Sign in before adding friends.';
    end if;

    select profile.id into target_id
    from public.profiles as profile
    where lower(profile.username) = lower(trim(search_username));

    if target_id is null then
        raise exception 'No account has that username.';
    end if;
    if target_id = auth.uid() then
        raise exception 'You cannot add yourself as a friend.';
    end if;
    if exists (
        select 1 from public.blocks as block
        where (block.blocker_id = auth.uid() and block.blocked_id = target_id)
           or (block.blocker_id = target_id and block.blocked_id = auth.uid())
    ) then
        raise exception 'Friend requests are unavailable for this account.';
    end if;

    current_low := least(auth.uid(), target_id);
    current_high := greatest(auth.uid(), target_id);

    select * into existing_request
    from public.friend_requests
    where user_low = current_low and user_high = current_high
    for update;

    if found then
        if existing_request.status = 'accepted' then
            raise exception 'You are already friends.';
        elsif existing_request.status = 'pending' and existing_request.requested_by = target_id then
            update public.friend_requests
            set status = 'accepted', updated_at = now()
            where id = existing_request.id;
            return existing_request.id;
        elsif existing_request.status = 'pending' then
            raise exception 'A friend request is already waiting for a response.';
        else
            update public.friend_requests
            set requested_by = auth.uid(), status = 'pending', created_at = now(), updated_at = now()
            where id = existing_request.id;
            return existing_request.id;
        end if;
    end if;

    insert into public.friend_requests (user_low, user_high, requested_by)
    values (current_low, current_high, auth.uid())
    returning id into new_request_id;
    return new_request_id;
end;
$$;

create or replace function public.respond_to_friend_request(request_id uuid, accept_request boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    update public.friend_requests as request
    set status = case when accept_request then 'accepted' else 'declined' end,
        updated_at = now()
    where request.id = request_id
      and request.status = 'pending'
      and request.requested_by <> auth.uid()
      and auth.uid() in (request.user_low, request.user_high);

    if not found then
        raise exception 'This friend request is no longer available.';
    end if;
end;
$$;

create table public.submissions (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references public.profiles (id) on delete cascade,
    prompt_id text not null check (prompt_id ~ '^\d+$'),
    item text not null,
    submitted_at timestamptz not null default now(),
    photo_path text not null,
    caption text not null default '' check (char_length(caption) <= 500),
    unique (user_id, prompt_id)
);

create index submissions_friend_feed_idx on public.submissions (submitted_at desc);

create table public.reports (
    id uuid primary key default gen_random_uuid(),
    reporter_id uuid not null references public.profiles (id) on delete cascade,
    reported_user_id uuid references public.profiles (id) on delete set null,
    submission_id uuid references public.submissions (id) on delete set null,
    reason text not null check (reason in ('spam', 'harassment', 'inappropriate', 'other')),
    details text not null default '' check (char_length(details) <= 1000),
    created_at timestamptz not null default now(),
    check (reported_user_id is null or reported_user_id <> reporter_id)
);

alter table public.profiles enable row level security;
alter table public.prompt_catalog enable row level security;
alter table public.friend_requests enable row level security;
alter table public.blocks enable row level security;
alter table public.submissions enable row level security;
alter table public.reports enable row level security;

create policy "profiles visible to self and friends"
    on public.profiles for select to authenticated
    using (
        id = auth.uid()
        or public.is_friend(id)
        or exists (
            select 1 from public.blocks as block
            where block.blocker_id = auth.uid()
              and block.blocked_id = profiles.id
        )
        or exists (
            select 1 from public.friend_requests as request
            where request.status = 'pending'
              and request.requested_by = profiles.id
              and auth.uid() in (request.user_low, request.user_high)
        )
        or exists (
            select 1 from public.friend_requests as request
            where request.status = 'pending'
              and request.requested_by = auth.uid()
              and profiles.id in (request.user_low, request.user_high)
              and profiles.id <> auth.uid()
        )
    );

create policy "users can update their own profile"
    on public.profiles for update to authenticated
    using (id = auth.uid())
    with check (id = auth.uid());

create policy "authenticated users can read prompt catalog"
    on public.prompt_catalog for select to authenticated using (true);

create policy "users can view their friend requests"
    on public.friend_requests for select to authenticated
    using (auth.uid() in (user_low, user_high));

create policy "users can remove a pending request they sent"
    on public.friend_requests for delete to authenticated
    using (
        (requested_by = auth.uid() and status = 'pending')
        or (status = 'accepted' and auth.uid() in (user_low, user_high))
    );

create policy "users can read their blocks"
    on public.blocks for select to authenticated
    using (blocker_id = auth.uid());

create policy "users can block other accounts"
    on public.blocks for insert to authenticated
    with check (blocker_id = auth.uid() and blocked_id <> auth.uid());

create policy "users can unblock accounts"
    on public.blocks for delete to authenticated
    using (blocker_id = auth.uid());

create policy "submissions visible to owner and accepted friends"
    on public.submissions for select to authenticated
    using (user_id = auth.uid() or public.is_friend(user_id));

create policy "users can add their own submission for today's prompt"
    on public.submissions for insert to authenticated
    with check (
        user_id = auth.uid()
        and prompt_id = (select prompt_id from public.get_today_prompt())
        and item = (select item from public.get_today_prompt())
        and photo_path like auth.uid()::text || '/%'
    );

create policy "users can edit only their own caption"
    on public.submissions for update to authenticated
    using (user_id = auth.uid())
    with check (user_id = auth.uid());

create policy "users can send reports"
    on public.reports for insert to authenticated
    with check (
        reporter_id = auth.uid()
        and submission_id is not null
        and reported_user_id is not null
        and exists (
            select 1 from public.submissions as submission
            where submission.id = reports.submission_id
              and submission.user_id = reports.reported_user_id
        )
    );

create policy "users can read their own reports"
    on public.reports for select to authenticated
    using (reporter_id = auth.uid());

grant select on public.profiles, public.prompt_catalog, public.friend_requests, public.blocks, public.submissions to authenticated;
grant update (display_name) on public.profiles to authenticated;
grant insert, delete on public.blocks to authenticated;
revoke insert, update on public.submissions from authenticated;
grant insert (user_id, prompt_id, item, photo_path, caption) on public.submissions to authenticated;
grant update (caption) on public.submissions to authenticated;
grant select, delete on public.friend_requests to authenticated;
grant select on public.reports to authenticated;
revoke insert on public.reports from authenticated;
grant insert (reporter_id, reported_user_id, submission_id, reason, details) on public.reports to authenticated;
grant execute on function public.get_today_prompt() to authenticated;
grant execute on function public.is_friend(uuid) to authenticated;
grant execute on function public.find_profile_by_username(text) to authenticated;
grant execute on function public.send_friend_request(text) to authenticated;
grant execute on function public.respond_to_friend_request(uuid, boolean) to authenticated;

revoke all on function public.get_today_prompt() from public, anon;
revoke all on function public.is_friend(uuid) from public, anon;
revoke all on function public.find_profile_by_username(text) from public, anon;
revoke all on function public.send_friend_request(text) from public, anon;
revoke all on function public.respond_to_friend_request(uuid, boolean) from public, anon;
revoke all on function public.create_profile_for_new_user() from public, anon, authenticated;
revoke all on function public.end_friendship_when_blocked() from public, anon, authenticated;

create or replace function public.touch_friend_request_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    new.updated_at := now();
    return new;
end;
$$;

revoke all on function public.touch_friend_request_updated_at() from public, anon, authenticated;

create trigger friend_request_updated_at
    before update on public.friend_requests
    for each row execute function public.touch_friend_request_updated_at();

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('moments', 'moments', false, 15728640, array['image/jpeg'])
on conflict (id) do update
set public = false, file_size_limit = 15728640, allowed_mime_types = array['image/jpeg'];

create policy "owners and friends can view shared moment photos"
    on storage.objects for select to authenticated
    using (
        bucket_id = 'moments'
        and (
            (storage.foldername(name))[1] = auth.uid()::text
            or public.is_friend(((storage.foldername(name))[1])::uuid)
        )
    );

create policy "users can upload their own moment photos"
    on storage.objects for insert to authenticated
    with check (
        bucket_id = 'moments'
        and (storage.foldername(name))[1] = auth.uid()::text
        and lower(storage.extension(name)) = 'jpg'
    );

create policy "users can delete their own moment photos"
    on storage.objects for delete to authenticated
    using (
        bucket_id = 'moments'
        and (storage.foldername(name))[1] = auth.uid()::text
    );
