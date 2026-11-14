-- MATCHDAY_ID manual SQL stage: 06_announcements_and_notifications.sql
-- Run only after all preceding numbered stages succeeded.

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  organizer_id uuid not null references public.profiles(id) on delete restrict,
  title text not null check (length(btrim(title)) > 0),
  content text not null check (length(btrim(content)) > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (tournament_id, organizer_id) references public.tournaments(id, organizer_id) on delete cascade
);
create index if not exists announcements_tournament_created_idx on public.announcements(tournament_id, created_at desc);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (length(btrim(title)) > 0),
  message text not null check (length(btrim(message)) > 0),
  notification_type text not null check (length(btrim(notification_type)) > 0),
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists notifications_user_created_idx on public.notifications(user_id, created_at desc);
create index if not exists notifications_unread_idx on public.notifications(user_id) where not is_read;
