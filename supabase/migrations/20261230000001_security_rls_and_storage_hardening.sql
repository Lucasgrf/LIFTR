-- ===========================================================================
-- LIFTR Big Tech Hardening: Storage privacy, RLS InitPlan optimization & FKs
-- Date: 2026-12-30
-- Idempotent forward migration safe on both fresh databases and production.
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 1. P0: Enforce private progress-photos bucket & owner-only storage policies
-- ---------------------------------------------------------------------------
update storage.buckets
set public = false,
    file_size_limit = 5242880,
    allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']
where id = 'progress-photos';

drop policy if exists "progress_photos_bucket_read" on storage.objects;
drop policy if exists "progress_photos_bucket_insert_own" on storage.objects;
drop policy if exists "progress_photos_bucket_update_own" on storage.objects;
drop policy if exists "progress_photos_bucket_delete_own" on storage.objects;
drop policy if exists "Users can view own progress photos" on storage.objects;
drop policy if exists "Users can upload own progress photos" on storage.objects;
drop policy if exists "Users can update own progress photos" on storage.objects;
drop policy if exists "Users can delete own progress photos" on storage.objects;

create policy "progress_photos_select_own" on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'progress-photos'
    and (select auth.uid())::text = (storage.foldername(name))[1]
  );

create policy "progress_photos_insert_own" on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'progress-photos'
    and (select auth.uid())::text = (storage.foldername(name))[1]
  );

create policy "progress_photos_update_own" on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'progress-photos'
    and (select auth.uid())::text = (storage.foldername(name))[1]
  )
  with check (
    bucket_id = 'progress-photos'
    and (select auth.uid())::text = (storage.foldername(name))[1]
  );

create policy "progress_photos_delete_own" on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'progress-photos'
    and (select auth.uid())::text = (storage.foldername(name))[1]
  );

-- ---------------------------------------------------------------------------
-- 2. P1: Rewrite bare auth.uid() policies to (select auth.uid()) + TO authenticated
-- ---------------------------------------------------------------------------

-- Catalog: exercises (public base exercises readable, personal rows owner-only)
drop policy if exists "exercises_select_global_or_own" on public.exercises;
create policy "exercises_select_global_or_own" on public.exercises
  for select
  to anon, authenticated
  using (user_id is null or (select auth.uid()) = user_id);

drop policy if exists "exercises_insert_own" on public.exercises;
create policy "exercises_insert_own" on public.exercises
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "exercises_update_own" on public.exercises;
create policy "exercises_update_own" on public.exercises
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "exercises_delete_own" on public.exercises;
create policy "exercises_delete_own" on public.exercises
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

-- Direct user-owned active tables
drop policy if exists "training_plans_own_all" on public.training_plans;
create policy "training_plans_own_all" on public.training_plans
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "workout_sessions_own_all" on public.workout_sessions;
create policy "workout_sessions_own_all" on public.workout_sessions
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "weight_entries_own_all" on public.weight_entries;
create policy "weight_entries_own_all" on public.weight_entries
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "body_measurements_own_all" on public.body_measurements;
create policy "body_measurements_own_all" on public.body_measurements
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "progress_photos_own_all" on public.progress_photos;
create policy "progress_photos_own_all" on public.progress_photos
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "goals_own_all" on public.goals;
create policy "goals_own_all" on public.goals
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Child tables inheriting ownership via parent FK
drop policy if exists "workouts_own_all" on public.workouts;
create policy "workouts_own_all" on public.workouts
  for all
  to authenticated
  using (
    exists (
      select 1 from public.training_plans tp
      where tp.id = workouts.training_plan_id
        and tp.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.training_plans tp
      where tp.id = workouts.training_plan_id
        and tp.user_id = (select auth.uid())
    )
  );

drop policy if exists "workout_exercises_own_all" on public.workout_exercises;
create policy "workout_exercises_own_all" on public.workout_exercises
  for all
  to authenticated
  using (
    exists (
      select 1
      from public.workouts w
      join public.training_plans tp on tp.id = w.training_plan_id
      where w.id = workout_exercises.workout_id
        and tp.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.workouts w
      join public.training_plans tp on tp.id = w.training_plan_id
      where w.id = workout_exercises.workout_id
        and tp.user_id = (select auth.uid())
    )
  );

drop policy if exists "set_templates_own_all" on public.set_templates;
create policy "set_templates_own_all" on public.set_templates
  for all
  to authenticated
  using (
    exists (
      select 1
      from public.workout_exercises we
      join public.workouts w on w.id = we.workout_id
      join public.training_plans tp on tp.id = w.training_plan_id
      where we.id = set_templates.workout_exercise_id
        and tp.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.workout_exercises we
      join public.workouts w on w.id = we.workout_id
      join public.training_plans tp on tp.id = w.training_plan_id
      where we.id = set_templates.workout_exercise_id
        and tp.user_id = (select auth.uid())
    )
  );

drop policy if exists "workout_session_exercises_own_all" on public.workout_session_exercises;
create policy "workout_session_exercises_own_all" on public.workout_session_exercises
  for all
  to authenticated
  using (
    exists (
      select 1 from public.workout_sessions ws
      where ws.id = workout_session_exercises.session_id
        and ws.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.workout_sessions ws
      where ws.id = workout_session_exercises.session_id
        and ws.user_id = (select auth.uid())
    )
  );

drop policy if exists "logged_sets_own_all" on public.logged_sets;
create policy "logged_sets_own_all" on public.logged_sets
  for all
  to authenticated
  using (
    exists (
      select 1
      from public.workout_session_exercises wse
      join public.workout_sessions ws on ws.id = wse.session_id
      where wse.id = logged_sets.session_exercise_id
        and ws.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.workout_session_exercises wse
      join public.workout_sessions ws on ws.id = wse.session_id
      where wse.id = logged_sets.session_exercise_id
        and ws.user_id = (select auth.uid())
    )
  );

drop policy if exists "goal_checkpoints_own_all" on public.goal_checkpoints;
create policy "goal_checkpoints_own_all" on public.goal_checkpoints
  for all
  to authenticated
  using (
    exists (
      select 1 from public.goals g
      where g.id = goal_checkpoints.goal_id
        and g.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.goals g
      where g.id = goal_checkpoints.goal_id
        and g.user_id = (select auth.uid())
    )
  );

-- Drift-reconciled tables (explicit WITH CHECK + InitPlan)
drop policy if exists "Users manage own custom measurements" on public.custom_measurements;
create policy "Users manage own custom measurements" on public.custom_measurements
  for all
  to authenticated
  using (
    exists (
      select 1 from public.body_measurements bm
      where bm.id = custom_measurements.body_measurement_id
        and bm.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.body_measurements bm
      where bm.id = custom_measurements.body_measurement_id
        and bm.user_id = (select auth.uid())
    )
  );

drop policy if exists "Users manage own performances" on public.exercise_performances;
create policy "Users manage own performances" on public.exercise_performances
  for all
  to authenticated
  using (
    exists (
      select 1 from public.workout_sessions ws
      where ws.id = exercise_performances.workout_session_id
        and ws.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.workout_sessions ws
      where ws.id = exercise_performances.workout_session_id
        and ws.user_id = (select auth.uid())
    )
  );

drop policy if exists "Users manage own set performances" on public.set_performances;
create policy "Users manage own set performances" on public.set_performances
  for all
  to authenticated
  using (
    exists (
      select 1
      from public.exercise_performances ep
      join public.workout_sessions ws on ws.id = ep.workout_session_id
      where ep.id = set_performances.exercise_performance_id
        and ws.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.exercise_performances ep
      join public.workout_sessions ws on ws.id = ep.workout_session_id
      where ep.id = set_performances.exercise_performance_id
        and ws.user_id = (select auth.uid())
    )
  );

-- ---------------------------------------------------------------------------
-- 3. P2: Add missing FK indexes & remove verified duplicate indexes
-- ---------------------------------------------------------------------------
create index if not exists idx_workout_exercises_exercise_id
  on public.workout_exercises (exercise_id);

create index if not exists idx_workout_sessions_training_plan_id
  on public.workout_sessions (training_plan_id);

create index if not exists idx_exercise_performances_workout_exercise_id
  on public.exercise_performances (workout_exercise_id);

create index if not exists idx_set_performances_set_template_id
  on public.set_performances (set_template_id);

create index if not exists idx_custom_measurements_body_measurement_id
  on public.custom_measurements (body_measurement_id);

drop index if exists public.idx_foods_user;
drop index if exists public.idx_weight_user_date;
drop index if exists public.idx_body_user_date;
drop index if exists public.idx_photos_user_date;
drop index if exists public.idx_nutrition_goals_user;
drop index if exists public.idx_daily_nutrition_user;
drop index if exists public.idx_goals_user;
drop index if exists public.idx_checkpoints_goal;
