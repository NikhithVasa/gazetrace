-- allow ios sources
-- The iOS companion app records sessions with the iPhone TrueDepth (Face ID) camera
-- ('truedepth') or, on devices without it, a finger-tracing simulation ('touch').
-- Replace the source check constraint whatever its generated name was.
do $$
declare c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.reading_sessions'::regclass and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%source%'
  loop
    execute format('alter table public.reading_sessions drop constraint %I', c.conname);
  end loop;
end $$;

alter table public.reading_sessions
  add constraint reading_sessions_source_check
  check (source in ('webcam', 'mouse', 'demo', 'truedepth', 'touch'));
