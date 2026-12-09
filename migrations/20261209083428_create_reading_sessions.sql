-- create reading sessions
-- One row per completed reading test. Gaze analysis runs entirely in the browser;
-- only the derived session (fixations, word layout, metrics) is stored here.
create table public.reading_sessions (
  id bigint generated always as identity primary key,
  owner_id text not null default auth.uid(),
  passage_id text not null,
  passage_title text not null,
  word_count integer not null,
  wpm numeric(6,1),
  fixations_per_100 numeric(6,1),
  regression_rate numeric(5,1),
  avg_fixation_ms numeric(6,1),
  accuracy_deg numeric(4,2),
  source text not null default 'webcam' check (source in ('webcam', 'mouse', 'demo')),
  payload jsonb not null,
  created_at timestamptz not null default now()
);

create index reading_sessions_owner_created_idx on public.reading_sessions (owner_id, created_at desc);

alter table public.reading_sessions enable row level security;

create policy "own_select" on public.reading_sessions for select to authenticated
  using ((select auth.uid()) = owner_id);
create policy "own_insert" on public.reading_sessions for insert to authenticated
  with check ((select auth.uid()) = owner_id);
create policy "own_delete" on public.reading_sessions for delete to authenticated
  using ((select auth.uid()) = owner_id);

grant select, insert, delete on public.reading_sessions to authenticated;
