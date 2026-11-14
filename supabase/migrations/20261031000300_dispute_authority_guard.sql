-- Keep dispute submission immutable and prevent a participating manager from
-- resolving their own dispute when the same account also organizes the event.
do $$
begin
  if not exists (
    select 1 from pg_catalog.pg_policies
    where schemaname = 'public' and tablename = 'result_disputes'
      and policyname = 'disputes_no_self_resolution_guard'
  ) then
    create policy disputes_no_self_resolution_guard
      on public.result_disputes as restrictive for update to authenticated
      using (
        exists (
          select 1 from public.matches m
          join public.tournaments t on t.id = m.tournament_id
          where m.id = result_disputes.match_id
            and t.organizer_id = (select auth.uid())
            and result_disputes.submitted_by <> (select auth.uid())
        )
      )
      with check (
        exists (
          select 1 from public.matches m
          join public.tournaments t on t.id = m.tournament_id
          where m.id = result_disputes.match_id
            and t.organizer_id = (select auth.uid())
            and result_disputes.submitted_by <> (select auth.uid())
        )
      );
  end if;
end;
$$;
