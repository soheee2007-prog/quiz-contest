-- 2026-12-08 14:48 KST
-- 공고 보완(12/4) 2.2절 5번 반영: 제한 시간이 지난 뒤에도 응시 화면에 다시 들어와
-- 답을 고르고 submit-answers로 낼 수 있어야 한다.
--
-- 바꾸는 것(제출 전이면 제한 시간이 지나도 허용, 제출 뒤에는 그대로 거부)
-- 1. qz_save_response: 시각 검사를 뺀다.
-- 2. qz_record_leave: 시각 검사를 뺀다.
-- 3. T13(qz_t13_responses_before_write): 제한 시간 조건을 뺀다.
--
-- 안전한 까닭: 제한 시간 뒤에 저장한 답은 그보다 늦게 제출되므로 언제나 지각(0점)이다.
-- 지각 판정과 점수는 qz_submit_attempt가 submitted_at = now()로 정하며, 이 파일은 그 함수를 바꾸지 않는다.
-- 이탈 횟수는 점수에 쓰지 않는다(공고 2.2절 8번).
-- create or replace는 함수의 실행 권한(GRANT)을 그대로 둔다.

-- 1. 답 고르기. 화면 위치(1~4)를 받아 원래 번호로 바꿔 저장한다(DESIGN 4.9절).
create or replace function public.qz_save_response(attempt_id uuid, question_id uuid, "position" integer)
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
  -- 제한 시간이 지나도 제출 전이면 저장한다(공고 보완 12/4). 제출하면 지각 0점이 된다.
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

-- 2. 화면 이탈 1번 기록. 횟수를 인자로 받지 않고 정확히 1만 올린다(DESIGN 4.7절).
create or replace function public.qz_record_leave(attempt_id uuid)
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
  -- 제한 시간이 지나도 제출 전이면 기록한다(사용자 결정 12/8).

  update public.qz_attempts a
  set leave_count = a.leave_count + 1
  where a.id = v_attempt.id
  returning a.leave_count into v_count;

  return v_count;
end;
$$;

-- 3. T13: 제출한 응시에 답 넣기, 고치기 거부. UPDATE에서 attempt_id, question_id 변경 거부.
--    제한 시간 조건은 뺐다(공고 보완 12/4).
create or replace function public.qz_t13_responses_before_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_submitted timestamptz;
begin
  if tg_op = 'UPDATE' and (
       new.attempt_id  is distinct from old.attempt_id
    or new.question_id is distinct from old.question_id
  ) then
    raise exception 'T13: 답안의 응시와 문항은 바꿀 수 없습니다.';
  end if;

  -- 같은 때 제출이 처리되며 이 답을 놓치지 않도록 응시 행을 잠근다(for share)
  select a.submitted_at into v_submitted
  from public.qz_attempts a
  where a.id = new.attempt_id
  for share;

  if not found then
    raise exception 'T13: 응시가 없습니다.';
  end if;
  if v_submitted is not null then
    raise exception 'T13: 이미 제출한 응시입니다.';
  end if;
  return new;
end;
$$;
