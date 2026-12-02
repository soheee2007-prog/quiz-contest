-- 2026-12-02 23:06 KST
-- PLAN 단계 2: 트리거 T1~T14(DESIGN 2.3절)
-- 트리거는 secret 키 요청과 SQL 편집기 요청에도 걸린다. 시각은 모두 DB의 now()로 판단한다.
--
-- 공통
-- - 트리거 함수는 SECURITY DEFINER로 만든다. 호출한 사용자의 RLS 때문에 검사에 필요한 행
--   (대회 시작 시각, 자료, 응시)이 안 보여 검사를 건너뛰는 일을 막기 위해서다.
--   T1, T4(자료 행 만들기)는 사용자가 직접 넣을 수 없는 테이블에 써야 하므로 꼭 필요하다.
-- - search_path는 ''로 고정하고 테이블은 public.까지 적는다.
-- - 트리거 함수는 직접 부를 일이 없으므로 맨 아래에서 EXECUTE 권한을 모두 회수한다.
--   (트리거가 걸릴 때는 EXECUTE 권한을 검사하지 않는다.)
-- - 오류 문구 앞에 트리거 ID를 붙인다. 서버가 이것을 「막힘: …」 문구로 바꾼다.

-- T1: 가입하면 qz_profiles 행을 role = NULL로 만든다(R-2.1-2)
create function public.qz_t1_handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  -- 표시 이름은 임시로 깃허브 사용자 이름, 없으면 '사용자'
  -- 이메일 앞부분은 쓰지 않는다(R-X-7 이메일 노출 없음).
  v_name := coalesce(
    nullif(btrim(new.raw_user_meta_data ->> 'user_name'), ''),
    '사용자'
  );
  insert into public.qz_profiles (user_id, display_name, role)
  values (new.id, left(v_name, 30), null);
  return new;
end;
$$;

create trigger qz_t1_on_auth_user_created
  after insert on auth.users
  for each row execute function public.qz_t1_handle_new_user();

-- T2: user_id 변경 거부, 이미 정한 role 변경 거부(NULL로 되돌리기 포함)(R-2.1-2, R-2.3-5)
create function public.qz_t2_profiles_before_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.user_id is distinct from old.user_id then
    raise exception 'T2: 사용자 번호는 바꿀 수 없습니다.';
  end if;
  if old.role is not null and new.role is distinct from old.role then
    raise exception 'T2: 이미 정한 역할은 바꿀 수 없습니다.';
  end if;
  return new;
end;
$$;

create trigger qz_t2_profiles_before_update
  before update on public.qz_profiles
  for each row execute function public.qz_t2_profiles_before_update();

-- T3: 프로필 지우기 거부(지우고 다시 만들어 역할을 바꾸는 길을 막음)(R-2.1-2)
create function public.qz_t3_profiles_before_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  raise exception 'T3: 프로필은 지울 수 없습니다.';
end;
$$;

create trigger qz_t3_profiles_before_delete
  before delete on public.qz_profiles
  for each row execute function public.qz_t3_profiles_before_delete();

-- T4(BEFORE): 출제자만 대회를 열고, 시작 시각은 지금보다 뒤여야 한다(R-2.2-1, R-2.2-3 b)
create function public.qz_t4_contests_before_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text;
begin
  select p.role into v_role
  from public.qz_profiles p
  where p.user_id = new.setter_id;

  if v_role is distinct from 'setter' then
    raise exception 'T4: 출제자만 대회를 열 수 있습니다.';
  end if;
  if new.starts_at is null or new.starts_at <= now() then
    raise exception 'T4: 시작 시각은 지금보다 뒤여야 합니다.';
  end if;
  return new;
end;
$$;

create trigger qz_t4_contests_before_insert
  before insert on public.qz_contests
  for each row execute function public.qz_t4_contests_before_insert();

-- T4(AFTER): 빈 자료 행을 함께 만든다
create function public.qz_t4_contests_after_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.qz_contest_sources (contest_id) values (new.id);
  return null;
end;
$$;

create trigger qz_t4_contests_after_insert
  after insert on public.qz_contests
  for each row execute function public.qz_t4_contests_after_insert();

-- T5: 시작한 대회는 고치기, 지우기 거부. 출제자 변경 거부. 바뀐 시작 시각도 지금보다 뒤여야 한다
--     (R-2.2-3 b, f)
create function public.qz_t5_contests_before_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.starts_at <= now() then
    raise exception 'T5: 시작한 대회는 고치거나 지울 수 없습니다.';
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  if new.setter_id is distinct from old.setter_id then
    raise exception 'T5: 대회의 출제자는 바꿀 수 없습니다.';
  end if;
  if new.starts_at is null or new.starts_at <= now() then
    raise exception 'T5: 시작 시각은 지금보다 뒤여야 합니다.';
  end if;
  return new;
end;
$$;

create trigger qz_t5_contests_before_change
  before update or delete on public.qz_contests
  for each row execute function public.qz_t5_contests_before_change();

-- T6: 시작한 대회의 자료 고치기 거부(R-2.2-3 f)
create function public.qz_t6_sources_before_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_starts timestamptz;
begin
  select c.starts_at into v_starts
  from public.qz_contests c
  where c.id = old.contest_id;

  if v_starts is null or v_starts <= now() then
    raise exception 'T6: 시작한 대회의 자료는 고칠 수 없습니다.';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

create trigger qz_t6_sources_before_update
  before update on public.qz_contest_sources
  for each row execute function public.qz_t6_sources_before_update();

-- T7: 시작한 대회에 문항 넣기 거부. approved는 언제나 false로 넣는다(R-2.2-2, R-2.2-3 f)
create function public.qz_t7_questions_before_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_starts timestamptz;
begin
  select c.starts_at into v_starts
  from public.qz_contests c
  where c.id = new.contest_id;

  if v_starts is null or v_starts <= now() then
    raise exception 'T7: 시작한 대회에는 문항을 넣을 수 없습니다.';
  end if;
  new.approved := false;
  return new;
end;
$$;

create trigger qz_t7_questions_before_insert
  before insert on public.qz_questions
  for each row execute function public.qz_t7_questions_before_insert();

-- T8: 시작한 대회의 문항 고치기 거부, 대회 변경 거부, 승인된 문항의 내용 변경 거부,
--     승인할 때(false → true) 승인 조건 4가지 검사(DESIGN 4.5절)(R-2.2-3 f, R-2.5-3)
create function public.qz_t8_questions_before_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_starts timestamptz;
  v_source text;
begin
  select c.starts_at into v_starts
  from public.qz_contests c
  where c.id = old.contest_id;

  if v_starts is null or v_starts <= now() then
    raise exception 'T8: 시작한 대회의 문항은 고칠 수 없습니다.';
  end if;
  if new.contest_id is distinct from old.contest_id then
    raise exception 'T8: 문항의 대회는 바꿀 수 없습니다.';
  end if;

  -- 승인된 문항은 승인을 취소한 뒤에 고친다
  if old.approved and (
       new.body            is distinct from old.body
    or new.choices         is distinct from old.choices
    or new.correct_choice  is distinct from old.correct_choice
    or new.criterion       is distinct from old.criterion
    or new.evidence        is distinct from old.evidence
    or new.evidence_source is distinct from old.evidence_source
  ) then
    raise exception 'T8: 승인된 문항은 승인을 취소한 뒤에 고칠 수 있습니다.';
  end if;

  -- 승인할 때 검사. 자료는 승인하는 순간의 자료로 본다.
  if not old.approved and new.approved then
    -- 1. 최상급 표현이 본문이나 선택지에 있으면 판단 기준이 있어야 한다
    if (
         new.body ~ '가장|최초|최고|제일|최대|최소'
      or exists (
           select 1 from unnest(new.choices) as ch(c)
           where ch.c ~ '가장|최초|최고|제일|최대|최소'
         )
    ) and btrim(new.criterion) = '' then
      raise exception 'T8: 최상급 표현이 있는 문항은 판단 기준을 적어야 합니다.';
    end if;

    -- 2. 근거 문장이 있고, 그 대회 자료 안에 그대로 있어야 한다
    if btrim(new.evidence) = '' then
      raise exception 'T8: 근거 문장이 비어 있습니다.';
    end if;
    select s.source_text into v_source
    from public.qz_contest_sources s
    where s.contest_id = new.contest_id;
    if strpos(coalesce(v_source, ''), btrim(new.evidence)) = 0 then
      raise exception 'T8: 근거 문장이 자료에 없습니다.';
    end if;

    -- 3. 근거의 출처가 있어야 한다
    if btrim(new.evidence_source) = '' then
      raise exception 'T8: 근거의 출처를 적어야 합니다.';
    end if;

    -- 4. 선택지 4개가 btrim 뒤 비어 있지 않고 서로 달라야 한다
    if (
      select count(distinct btrim(ch.c))
      from unnest(new.choices) as ch(c)
      where btrim(ch.c) <> ''
    ) <> 4 then
      raise exception 'T8: 선택지 4개는 비어 있지 않고 서로 달라야 합니다.';
    end if;
  end if;

  return new;
end;
$$;

create trigger qz_t8_questions_before_update
  before update on public.qz_questions
  for each row execute function public.qz_t8_questions_before_update();

-- T9: 시작한 대회의 문항 지우기 거부(R-2.2-3 f)
create function public.qz_t9_questions_before_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_starts timestamptz;
begin
  select c.starts_at into v_starts
  from public.qz_contests c
  where c.id = old.contest_id;

  -- 대회를 지워서 문항이 함께 지워질 때는 대회 행이 이미 없으므로 통과시킨다.
  -- 그 경우 대회 지우기는 T5가 먼저 검사했다. 그 밖에는 FK 때문에 대회 행이 언제나 있다.
  if v_starts is not null and v_starts <= now() then
    raise exception 'T9: 시작한 대회의 문항은 지울 수 없습니다.';
  end if;
  return old;
end;
$$;

create trigger qz_t9_questions_before_delete
  before delete on public.qz_questions
  for each row execute function public.qz_t9_questions_before_delete();

-- T10: 제출한 응시는 모든 변경 거부. id, contest_id, player_id, started_at 변경 거부.
--      leave_count는 그대로이거나 정확히 1 늘 때만 허용(R-2.2-4 b, R-2.3-5, R-X-3, R-X-5)
create function public.qz_t10_attempts_before_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.submitted_at is not null then
    raise exception 'T10: 제출한 응시는 바꿀 수 없습니다.';
  end if;
  if new.id         is distinct from old.id
  or new.contest_id is distinct from old.contest_id
  or new.player_id  is distinct from old.player_id
  or new.started_at is distinct from old.started_at then
    raise exception 'T10: 응시의 번호, 대회, 응시자, 시작 시각은 바꿀 수 없습니다.';
  end if;
  if new.leave_count is distinct from old.leave_count
     and new.leave_count is distinct from old.leave_count + 1 then
    raise exception 'T10: 화면 이탈 횟수는 1씩만 늘릴 수 있습니다.';
  end if;
  return new;
end;
$$;

create trigger qz_t10_attempts_before_update
  before update on public.qz_attempts
  for each row execute function public.qz_t10_attempts_before_update();

-- T11: 응시 지우기 거부(지우고 다시 응시하는 길을 막음)(R-2.2-4 a)
create function public.qz_t11_attempts_before_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  raise exception 'T11: 응시는 지울 수 없습니다.';
end;
$$;

create trigger qz_t11_attempts_before_delete
  before delete on public.qz_attempts
  for each row execute function public.qz_t11_attempts_before_delete();

-- T12: 섞은 순서 고치기, 지우기 거부(R-X-6)
create function public.qz_t12_attempt_items_before_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  raise exception 'T12: 섞은 순서는 바꾸거나 지울 수 없습니다.';
end;
$$;

create trigger qz_t12_attempt_items_before_change
  before update or delete on public.qz_attempt_items
  for each row execute function public.qz_t12_attempt_items_before_change();

-- T13: 제출한 응시, 제한 시간(started_at + 5분)이 지난 응시에 답 넣기, 고치기 거부.
--      UPDATE에서 attempt_id, question_id 변경 거부(R-2.2-4 b, R-X-4 c, d)
create function public.qz_t13_responses_before_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_started   timestamptz;
  v_submitted timestamptz;
begin
  if tg_op = 'UPDATE' and (
       new.attempt_id  is distinct from old.attempt_id
    or new.question_id is distinct from old.question_id
  ) then
    raise exception 'T13: 답안의 응시와 문항은 바꿀 수 없습니다.';
  end if;

  -- 같은 때 제출이 처리되며 이 답을 놓치지 않도록 응시 행을 잠근다(for share)
  select a.started_at, a.submitted_at into v_started, v_submitted
  from public.qz_attempts a
  where a.id = new.attempt_id
  for share;

  if not found then
    raise exception 'T13: 응시가 없습니다.';
  end if;
  if v_submitted is not null then
    raise exception 'T13: 이미 제출한 응시입니다.';
  end if;
  if now() > v_started + interval '5 minutes' then
    raise exception 'T13: 제한 시간이 지나 답을 고칠 수 없습니다.';
  end if;
  return new;
end;
$$;

create trigger qz_t13_responses_before_write
  before insert or update on public.qz_responses
  for each row execute function public.qz_t13_responses_before_write();

-- T14: 답안 지우기 거부(R-2.3-5 a)
create function public.qz_t14_responses_before_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  raise exception 'T14: 답안은 지울 수 없습니다.';
end;
$$;

create trigger qz_t14_responses_before_delete
  before delete on public.qz_responses
  for each row execute function public.qz_t14_responses_before_delete();

-- 트리거 함수는 API(rpc)로 부를 일이 없으므로 실행 권한을 모두 회수한다.
-- Supabase는 public 스키마의 새 함수에 anon, authenticated 실행 권한을 기본으로 주므로 함께 회수한다.
revoke execute on function
  public.qz_t1_handle_new_user(),
  public.qz_t2_profiles_before_update(),
  public.qz_t3_profiles_before_delete(),
  public.qz_t4_contests_before_insert(),
  public.qz_t4_contests_after_insert(),
  public.qz_t5_contests_before_change(),
  public.qz_t6_sources_before_update(),
  public.qz_t7_questions_before_insert(),
  public.qz_t8_questions_before_update(),
  public.qz_t9_questions_before_delete(),
  public.qz_t10_attempts_before_update(),
  public.qz_t11_attempts_before_delete(),
  public.qz_t12_attempt_items_before_change(),
  public.qz_t13_responses_before_write(),
  public.qz_t14_responses_before_delete()
from public, anon, authenticated;
