-- 2026-12-02 23:25 KST
-- PLAN 단계 3: DB 함수 9개(DESIGN 3.3절, 4.2절~4.9절)
--
-- 공통 규칙(DESIGN 3.3.1절)
-- - 모두 SECURITY DEFINER, set search_path = ''. 테이블은 public.까지 적는다.
-- - 함수 안에서 auth.uid() 본인, 역할, 시각, 대회 소유자를 직접 검사한다.
-- - 시각은 DB의 now()로만 판단한다. 브라우저가 보낸 시각, 점수, 지각 여부, 횟수는 인자로 받지 않는다.
-- - 인자 이름은 REST 호출 이름(contest_id, attempt_id …)과 같게 하고, 함수 안에서는
--   "함수이름.인자"로 쓴다. 열 이름과 헷갈리지 않게 #variable_conflict use_column을 둔다.
-- - EXECUTE는 public, anon, authenticated에서 모두 회수한 뒤 정해진 역할에만 준다(맨 아래).
--
-- 오류 코드(서버가 「막힘: …」 문구로 바꾼다)
-- - QZ401 로그인이 필요함
-- - QZ403 권한 없음(본인 응시가 아님, 역할 없음, 대회 소유자 아님, 자기 대회 응시)
-- - QZ404 대상이 없음
-- - QZ409 지금 상태에서 할 수 없음(이미 냈음, 제한 시간 지남, 응시 시간 아님, 문항 수)
-- - QZ422 값이 올바르지 않음(선택지 위치)

-- 1. 승인 문항 수(외부인도 호출). 수 말고는 돌려주지 않는다.
create function public.qz_approved_count(contest_id uuid)
returns integer
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  return (
    select count(*)::integer
    from public.qz_questions q
    where q.contest_id = qz_approved_count.contest_id and q.approved
  );
end;
$$;

-- 2. 응시 시작. 이미 응시가 있으면 새로 만들지 않고 그 응시를 돌려준다(이어 풀기).
create function public.qz_start_attempt(contest_id uuid)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid       uuid := auth.uid();
  v_role      text;
  v_setter    uuid;
  v_starts    timestamptz;
  v_ends      timestamptz;
  v_approved  integer;
  v_attempt   uuid;
begin
  if v_uid is null then
    raise exception '로그인이 필요합니다.' using errcode = 'QZ401';
  end if;

  select p.role into v_role from public.qz_profiles p where p.user_id = v_uid;
  if v_role is null then
    raise exception '역할을 먼저 정해 주세요.' using errcode = 'QZ403';
  end if;

  select c.setter_id, c.starts_at, c.ends_at into v_setter, v_starts, v_ends
  from public.qz_contests c
  where c.id = qz_start_attempt.contest_id;
  if not found then
    raise exception '대회가 없습니다.' using errcode = 'QZ404';
  end if;

  -- R-2.1-5: 자기가 만든 대회에는 응시할 수 없다
  if v_setter = v_uid then
    raise exception '자기가 만든 대회에는 응시할 수 없습니다.' using errcode = 'QZ403';
  end if;

  -- 이미 응시가 있으면 그 응시(R-2.2-4 a, c)
  select a.id into v_attempt
  from public.qz_attempts a
  where a.contest_id = qz_start_attempt.contest_id and a.player_id = v_uid;
  if found then
    return v_attempt;
  end if;

  -- R-2.2-3 d: 시작 시각과 종료 시각 사이에만
  if not (now() >= v_starts and now() < v_ends) then
    raise exception '지금은 이 대회에 응시할 수 있는 시간이 아닙니다.' using errcode = 'QZ409';
  end if;

  -- R-2.2-3 e: 승인 문항 5~20개
  select count(*) into v_approved
  from public.qz_questions q
  where q.contest_id = qz_start_attempt.contest_id and q.approved;
  if v_approved < 5 or v_approved > 20 then
    raise exception '승인된 문항이 5개 이상 20개 이하일 때만 응시할 수 있습니다.' using errcode = 'QZ409';
  end if;

  -- started_at은 기본값 now(). 같은 때 두 번 불러도 응시는 하나만 생긴다.
  insert into public.qz_attempts (contest_id, player_id)
  values (qz_start_attempt.contest_id, v_uid)
  on conflict on constraint qz_attempts_one_per_contest do nothing
  returning id into v_attempt;

  if v_attempt is null then
    select a.id into v_attempt
    from public.qz_attempts a
    where a.contest_id = qz_start_attempt.contest_id and a.player_id = v_uid;
    return v_attempt;
  end if;

  -- 문항 순서와 선택지 순서를 DB 안에서 섞는다(DESIGN 4.2절).
  -- lateral 안에서 q.id를 참조해야 문항마다 따로 섞인다(참조가 없으면 한 번만 계산될 수 있음).
  insert into public.qz_attempt_items (attempt_id, question_id, position, choice_order)
  select v_attempt,
         q.id,
         (row_number() over (order by random()))::smallint,
         o.ord
  from public.qz_questions q
  cross join lateral (
    select array_agg(x.v order by random()) as ord
    from unnest(array[1, 2, 3, 4]::smallint[]) as x(v)
    where q.id is not null
  ) o
  where q.contest_id = qz_start_attempt.contest_id and q.approved;

  return v_attempt;
end;
$$;

-- 3. 응시 화면 데이터. 정답, 근거, 원래 선택지 번호는 보내지 않는다.
create function public.qz_get_attempt(attempt_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_attempt public.qz_attempts%rowtype;
  v_items   jsonb;
begin
  if v_uid is null then
    raise exception '로그인이 필요합니다.' using errcode = 'QZ401';
  end if;

  select a.* into v_attempt from public.qz_attempts a where a.id = qz_get_attempt.attempt_id;
  if not found or v_attempt.player_id <> v_uid then
    raise exception '본인 응시가 아닙니다.' using errcode = 'QZ403';
  end if;

  select coalesce(jsonb_agg(
           jsonb_build_object(
             'question_id', i.question_id,
             'position',    i.position,
             'body',        q.body,
             -- 화면 k번째 선택지 글 = 원래 choice_order[k]번 선택지 글
             'choices',     (select jsonb_agg(q.choices[o.k] order by o.n)
                             from unnest(i.choice_order) with ordinality as o(k, n)),
             -- 이미 고른 답의 화면 위치(없으면 null)
             'selected',    array_position(i.choice_order, r.choice)
           ) order by i.position), '[]'::jsonb)
  into v_items
  from public.qz_attempt_items i
  join public.qz_questions q on q.id = i.question_id
  left join public.qz_responses r
    on r.attempt_id = i.attempt_id and r.question_id = i.question_id
  where i.attempt_id = v_attempt.id;

  return jsonb_build_object(
    'attempt_id',  v_attempt.id,
    'started_at',  v_attempt.started_at,
    'deadline',    v_attempt.started_at + interval '5 minutes',
    'now',         now(),
    'leave_count', v_attempt.leave_count,
    'submitted',   v_attempt.submitted_at is not null,
    'items',       v_items
  );
end;
$$;

-- 4. 답 고르기. 화면 위치(1~4)를 받아 원래 번호로 바꿔 저장한다(DESIGN 4.9절).
create function public.qz_save_response(attempt_id uuid, question_id uuid, "position" integer)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_attempt public.qz_attempts%rowtype;
  v_order   smallint[];
begin
  if v_uid is null then
    raise exception '로그인이 필요합니다.' using errcode = 'QZ401';
  end if;

  select a.* into v_attempt from public.qz_attempts a where a.id = qz_save_response.attempt_id;
  if not found or v_attempt.player_id <> v_uid then
    raise exception '본인 응시가 아닙니다.' using errcode = 'QZ403';
  end if;
  if v_attempt.submitted_at is not null then
    raise exception '이미 냈음' using errcode = 'QZ409';
  end if;
  if now() > v_attempt.started_at + interval '5 minutes' then
    raise exception '제한 시간이 지나 답을 고칠 수 없습니다. 제출 단추를 눌러 주세요.' using errcode = 'QZ409';
  end if;
  if qz_save_response."position" is null or qz_save_response."position" not between 1 and 4 then
    raise exception '선택지 위치가 올바르지 않습니다.' using errcode = 'QZ422';
  end if;

  select i.choice_order into v_order
  from public.qz_attempt_items i
  where i.attempt_id = v_attempt.id and i.question_id = qz_save_response.question_id;
  if not found then
    raise exception '이 응시에 나온 문항이 아닙니다.' using errcode = 'QZ404';
  end if;

  insert into public.qz_responses (attempt_id, question_id, choice)
  values (v_attempt.id, qz_save_response.question_id, v_order[qz_save_response."position"])
  on conflict on constraint qz_responses_pkey
  do update set choice = excluded.choice;
end;
$$;

-- 5. 화면 이탈 1번 기록. 횟수를 인자로 받지 않고 정확히 1만 올린다(DESIGN 4.7절).
create function public.qz_record_leave(attempt_id uuid)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_attempt public.qz_attempts%rowtype;
  v_count   integer;
begin
  if v_uid is null then
    raise exception '로그인이 필요합니다.' using errcode = 'QZ401';
  end if;

  -- 같은 때 제출과 겹치지 않게 응시 행을 잠근다
  select a.* into v_attempt
  from public.qz_attempts a
  where a.id = qz_record_leave.attempt_id
  for update;
  if not found or v_attempt.player_id <> v_uid then
    raise exception '본인 응시가 아닙니다.' using errcode = 'QZ403';
  end if;
  if v_attempt.submitted_at is not null then
    raise exception '이미 냈음' using errcode = 'QZ409';
  end if;
  if now() > v_attempt.started_at + interval '5 minutes' then
    raise exception '제한 시간이 지났습니다.' using errcode = 'QZ409';
  end if;

  update public.qz_attempts a
  set leave_count = a.leave_count + 1
  where a.id = v_attempt.id
  returning a.leave_count into v_count;

  return v_count;
end;
$$;

-- 6. 제출. 저장된 답으로 채점하고 submitted_at, is_late, score를 한 번에 저장한다(DESIGN 4.3절).
create function public.qz_submit_attempt(attempt_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_attempt public.qz_attempts%rowtype;
  v_now     timestamptz := now();
  v_late    boolean;
  v_score   smallint;
begin
  if v_uid is null then
    raise exception '로그인이 필요합니다.' using errcode = 'QZ401';
  end if;

  -- 응시 행을 잠근다. 같은 때 들어온 답 저장(T13이 for share로 잠금)이 끝난 뒤에 채점한다.
  select a.* into v_attempt
  from public.qz_attempts a
  where a.id = qz_submit_attempt.attempt_id
  for update;
  if not found or v_attempt.player_id <> v_uid then
    raise exception '본인 응시가 아닙니다.' using errcode = 'QZ403';
  end if;
  if v_attempt.submitted_at is not null then
    raise exception '이미 냈음' using errcode = 'QZ409';
  end if;

  -- 종료 시각은 보지 않고 started_at + 5분만 본다(R-2.2-5 d). 지나도 지각으로 접수한다(R-2.2-5 c).
  v_late := v_now > v_attempt.started_at + interval '5 minutes';

  if v_late then
    v_score := 0;
  else
    select count(*)::smallint into v_score
    from public.qz_responses r
    join public.qz_attempt_items i
      on i.attempt_id = r.attempt_id and i.question_id = r.question_id
    join public.qz_questions q on q.id = r.question_id
    where r.attempt_id = v_attempt.id and r.choice = q.correct_choice;
  end if;

  update public.qz_attempts a
  set submitted_at = v_now, is_late = v_late, score = v_score
  where a.id = v_attempt.id;

  return jsonb_build_object('score', v_score, 'is_late', v_late);
end;
$$;

-- 7. 내 결과. 정답 선택지 글은 공개 시각(ends_at + 5분) 뒤에만 넣는다(DESIGN 4.4절).
--    공개 전에는 맞고 틀림을 알 수 있는 값을 하나도 넣지 않는다.
create function public.qz_my_result(contest_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid      uuid := auth.uid();
  v_attempt  public.qz_attempts%rowtype;
  v_ends     timestamptz;
  v_revealed boolean;
  v_rows     jsonb;
begin
  if v_uid is null then
    raise exception '로그인이 필요합니다.' using errcode = 'QZ401';
  end if;

  select c.ends_at into v_ends from public.qz_contests c where c.id = qz_my_result.contest_id;
  if not found then
    raise exception '대회가 없습니다.' using errcode = 'QZ404';
  end if;

  select a.* into v_attempt
  from public.qz_attempts a
  where a.contest_id = qz_my_result.contest_id and a.player_id = v_uid;
  if not found or v_attempt.submitted_at is null then
    raise exception '제출한 응시가 없습니다.' using errcode = 'QZ404';
  end if;

  v_revealed := now() >= v_ends + interval '5 minutes';

  select coalesce(jsonb_agg(
           jsonb_build_object(
             'position',         i.position,
             'body',             q.body,
             'my_choice_text',   case when r.choice is null then null else q.choices[r.choice] end
           )
           || case when v_revealed
                   then jsonb_build_object('correct_choice_text', q.choices[q.correct_choice])
                   else '{}'::jsonb end
           order by i.position), '[]'::jsonb)
  into v_rows
  from public.qz_attempt_items i
  join public.qz_questions q on q.id = i.question_id
  left join public.qz_responses r
    on r.attempt_id = i.attempt_id and r.question_id = i.question_id
  where i.attempt_id = v_attempt.id;

  return jsonb_build_object(
    'score',           v_attempt.score,
    'is_late',         v_attempt.is_late,
    'elapsed_seconds', v_attempt.elapsed_seconds,
    'revealed',        v_revealed,
    'rows',            v_rows
  );
end;
$$;

-- 8. 순위표(외부인도 호출). 제한 시간 안에 제출한 응시만, 네 값만 돌려준다(R-2.3-4).
--    rank()는 같은 값이면 같은 순위, 다음 순위는 건너뛴다(1, 1, 3).
create function public.qz_leaderboard(contest_id uuid)
returns table ("rank" bigint, display_name text, score smallint, elapsed_seconds integer)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  return query
  select rank() over (order by a.score desc, a.elapsed_seconds asc),
         p.display_name,
         a.score,
         a.elapsed_seconds
  from public.qz_attempts a
  join public.qz_profiles p on p.user_id = a.player_id
  where a.contest_id = qz_leaderboard.contest_id
    and a.submitted_at is not null
    and a.is_late = false
  order by a.score desc, a.elapsed_seconds asc, p.display_name;
end;
$$;

-- 9. 응시 목록(그 대회 출제자만). 이메일, 답안은 돌려주지 않는다.
create function public.qz_contest_attempts(contest_id uuid)
returns table (display_name text, started_at timestamptz, submitted boolean,
               is_late boolean, score smallint, leave_count integer)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid    uuid := auth.uid();
  v_setter uuid;
begin
  if v_uid is null then
    raise exception '로그인이 필요합니다.' using errcode = 'QZ401';
  end if;

  select c.setter_id into v_setter from public.qz_contests c where c.id = qz_contest_attempts.contest_id;
  if not found then
    raise exception '대회가 없습니다.' using errcode = 'QZ404';
  end if;
  if v_setter <> v_uid then
    raise exception '그 대회의 출제자만 응시 목록을 볼 수 있습니다.' using errcode = 'QZ403';
  end if;

  return query
  select p.display_name, a.started_at, a.submitted_at is not null, a.is_late, a.score, a.leave_count
  from public.qz_attempts a
  join public.qz_profiles p on p.user_id = a.player_id
  where a.contest_id = qz_contest_attempts.contest_id
  order by a.started_at;
end;
$$;

-- 실행 권한: 모두 회수한 뒤 정해진 역할에만 준다(DESIGN 3.3.2절 표)
revoke execute on function
  public.qz_approved_count(uuid),
  public.qz_start_attempt(uuid),
  public.qz_get_attempt(uuid),
  public.qz_save_response(uuid, uuid, integer),
  public.qz_record_leave(uuid),
  public.qz_submit_attempt(uuid),
  public.qz_my_result(uuid),
  public.qz_leaderboard(uuid),
  public.qz_contest_attempts(uuid)
from public, anon, authenticated;

-- 외부인도 부르는 함수는 두 개뿐
grant execute on function
  public.qz_approved_count(uuid),
  public.qz_leaderboard(uuid)
to anon, authenticated;

grant execute on function
  public.qz_start_attempt(uuid),
  public.qz_get_attempt(uuid),
  public.qz_save_response(uuid, uuid, integer),
  public.qz_record_leave(uuid),
  public.qz_submit_attempt(uuid),
  public.qz_my_result(uuid),
  public.qz_contest_attempts(uuid)
to authenticated;
