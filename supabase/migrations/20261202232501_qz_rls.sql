-- 2026-12-02 23:25 KST
-- PLAN 단계 3: RLS 정책과 테이블 권한(DESIGN 3.1절, 3.2절)
-- RLS는 단계 2(qz_tables)에서 이미 켰다. 여기서는 정책과 권한(GRANT)을 정한다.
--
-- 원칙
-- - 권한(GRANT)과 정책(RLS)을 둘 다 좁힌다. 정책이 실수로 넓어도 권한에서 한 번 더 막힌다.
-- - 먼저 anon, authenticated의 모든 테이블 권한을 회수하고, 필요한 것만 열 단위로 다시 준다.
-- - 브라우저가 정하면 안 되는 열(started_at, submitted_at, score, is_late, leave_count, 섞은 순서, 답안)은
--   어느 역할에도 쓰기 권한을 주지 않는다. 이 열들은 단계 3의 DB 함수로만 바뀐다(DESIGN 3.4절).
-- - 시각은 DB의 now()로 판단한다.
-- - auth.uid()는 (select auth.uid())로 써서 행마다 다시 계산하지 않게 한다.

-- 1. 권한 회수(모든 qz_ 테이블)
revoke all on table
  public.qz_profiles,
  public.qz_contests,
  public.qz_contest_sources,
  public.qz_questions,
  public.qz_attempts,
  public.qz_attempt_items,
  public.qz_responses
from anon, authenticated;

-- 2. 필요한 권한만 다시 주기
-- qz_profiles: 본인 행 읽기, 역할을 정하기 전 role, display_name 고치기
grant select on public.qz_profiles to authenticated;
grant update (role, display_name) on public.qz_profiles to authenticated;

-- qz_contests: 누구나 읽기. 출제자는 넣기, 고치기, 지우기(정책과 T4, T5가 더 좁힘)
grant select on public.qz_contests to anon, authenticated;
grant insert (setter_id, title, starts_at, ends_at) on public.qz_contests to authenticated;
grant update (title, starts_at, ends_at) on public.qz_contests to authenticated;
grant delete on public.qz_contests to authenticated;

-- qz_contest_sources: 출제자가 자기 대회 자료 읽기, 고치기(행은 T4가 만듦)
grant select on public.qz_contest_sources to authenticated;
grant update (source_text) on public.qz_contest_sources to authenticated;

-- qz_questions: 출제자가 자기 대회 문항 읽기, 넣기, 고치기, 지우기
-- approved를 넣을 수는 있지만 T7이 언제나 false로 바꾼다(TEST-PLAN A31).
grant select on public.qz_questions to authenticated;
grant insert (contest_id, body, choices, correct_choice, approved,
              criterion, evidence, evidence_source, origin)
  on public.qz_questions to authenticated;
grant update (body, choices, correct_choice, approved,
              criterion, evidence, evidence_source)
  on public.qz_questions to authenticated;
grant delete on public.qz_questions to authenticated;

-- qz_attempts: 읽기만. 만들기, 고치기는 함수로만(qz_start_attempt, qz_record_leave, qz_submit_attempt)
grant select on public.qz_attempts to authenticated;

-- qz_attempt_items: 권한 없음. 함수로만 읽고 만든다.

-- qz_responses: 본인 답안 읽기만. 넣기, 고치기는 함수로만(qz_save_response)
grant select on public.qz_responses to authenticated;

-- 3. 정책
-- qz_profiles
create policy qz_profiles_select_own on public.qz_profiles
  for select to authenticated
  using (user_id = (select auth.uid()));

-- 역할을 정하기 전(role IS NULL)에만 본인 행을 고친다. 정한 뒤의 변경은 T2도 막는다.
create policy qz_profiles_update_own_before_role on public.qz_profiles
  for update to authenticated
  using (user_id = (select auth.uid()) and role is null)
  with check (user_id = (select auth.uid()));

-- qz_contests
create policy qz_contests_select_all on public.qz_contests
  for select to anon, authenticated
  using (true);

create policy qz_contests_insert_setter on public.qz_contests
  for insert to authenticated
  with check (
    setter_id = (select auth.uid())
    and exists (
      select 1 from public.qz_profiles p
      where p.user_id = (select auth.uid()) and p.role = 'setter'
    )
  );

create policy qz_contests_update_own_before_start on public.qz_contests
  for update to authenticated
  using (setter_id = (select auth.uid()) and starts_at > now())
  with check (setter_id = (select auth.uid()));

create policy qz_contests_delete_own_before_start on public.qz_contests
  for delete to authenticated
  using (setter_id = (select auth.uid()) and starts_at > now());

-- qz_contest_sources
create policy qz_sources_select_own on public.qz_contest_sources
  for select to authenticated
  using (exists (
    select 1 from public.qz_contests c
    where c.id = contest_id and c.setter_id = (select auth.uid())
  ));

create policy qz_sources_update_own_before_start on public.qz_contest_sources
  for update to authenticated
  using (exists (
    select 1 from public.qz_contests c
    where c.id = contest_id and c.setter_id = (select auth.uid()) and c.starts_at > now()
  ))
  with check (exists (
    select 1 from public.qz_contests c
    where c.id = contest_id and c.setter_id = (select auth.uid())
  ));

-- qz_questions: 그 대회 출제자만. 응시자는 함수(qz_get_attempt)로 정답, 근거를 뺀 열만 받는다.
create policy qz_questions_select_own on public.qz_questions
  for select to authenticated
  using (exists (
    select 1 from public.qz_contests c
    where c.id = contest_id and c.setter_id = (select auth.uid())
  ));

create policy qz_questions_insert_own_before_start on public.qz_questions
  for insert to authenticated
  with check (exists (
    select 1 from public.qz_contests c
    where c.id = contest_id and c.setter_id = (select auth.uid()) and c.starts_at > now()
  ));

create policy qz_questions_update_own_before_start on public.qz_questions
  for update to authenticated
  using (exists (
    select 1 from public.qz_contests c
    where c.id = contest_id and c.setter_id = (select auth.uid()) and c.starts_at > now()
  ))
  with check (exists (
    select 1 from public.qz_contests c
    where c.id = contest_id and c.setter_id = (select auth.uid())
  ));

create policy qz_questions_delete_own_before_start on public.qz_questions
  for delete to authenticated
  using (exists (
    select 1 from public.qz_contests c
    where c.id = contest_id and c.setter_id = (select auth.uid()) and c.starts_at > now()
  ));

-- qz_attempts: 본인 응시, 그리고 출제자는 자기 대회의 응시
create policy qz_attempts_select_own_or_setter on public.qz_attempts
  for select to authenticated
  using (
    player_id = (select auth.uid())
    or exists (
      select 1 from public.qz_contests c
      where c.id = contest_id and c.setter_id = (select auth.uid())
    )
  );

-- qz_responses: 본인 응시의 답안만(출제자도 응시자의 답안은 읽지 않는다, DESIGN 3.2절)
create policy qz_responses_select_own on public.qz_responses
  for select to authenticated
  using (exists (
    select 1 from public.qz_attempts a
    where a.id = attempt_id and a.player_id = (select auth.uid())
  ));

-- qz_attempt_items: 정책 없음(권한도 없음). 함수로만 읽고 만든다.
