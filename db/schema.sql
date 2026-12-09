-- 2026-12-09 15:30 KST
-- 퀴즈 대회 앱의 DB 정의(공고 2.7.2항, PRD R-2.7-5). 배포 앱이 쓰는 Supabase DB의 지금 상태를 Supabase MCP로 내보냈다.
-- - 표, 제약, RLS, 정책, 트리거, 표 권한: 시스템 카탈로그(pg_attribute, pg_get_constraintdef, pg_policies,
--   pg_get_triggerdef, relacl, attacl)에서 만든 SQL을 그대로 옮기고, 절마다 DB에서 계산한 md5와 같은지 확인했다.
-- - 함수 27개: DB의 함수 본문 md5와 언어, security definer, 변동성, search_path가 같은 마지막 마이그레이션 정의를 옮겼다.
-- - 함수 실행 권한: DB의 proacl과 같다(트리거 함수와 공백류 도우미는 실행 권한 없음).
-- - 만든 순서: supabase/migrations/ 6개 파일. 이 파일은 그 결과를 한곳에 모은 것이다.
-- - Supabase 프로젝트(auth 스키마, anon, authenticated 역할이 있음)에서 돌리는 것을 전제로 한다.
-- - 구조 변경(공고 2.7.3항 대비): qz_contest_sources, qz_attempt_items 테이블과 추가 열은 README.md를 본다.

-- 정책, 외래 키, 트리거의 이름에 스키마가 빠진 곳(DB가 내보낸 그대로)이 public을 가리키게 한다.
set search_path = public;

-- ===== 1. 테이블 =====

create table public.qz_profiles (
  user_id uuid not null,
  display_name text not null,
  role text,
  created_at timestamp with time zone default now() not null
);

create table public.qz_contests (
  id uuid default gen_random_uuid() not null,
  setter_id uuid not null,
  title text not null,
  starts_at timestamp with time zone not null,
  ends_at timestamp with time zone not null,
  created_at timestamp with time zone default now() not null
);

create table public.qz_contest_sources (
  contest_id uuid not null,
  source_text text default ''::text not null,
  updated_at timestamp with time zone default now() not null
);

create table public.qz_questions (
  id uuid default gen_random_uuid() not null,
  contest_id uuid not null,
  body text not null,
  choices text[] not null,
  correct_choice smallint not null,
  approved boolean default false not null,
  criterion text default ''::text not null,
  evidence text default ''::text not null,
  evidence_source text default ''::text not null,
  origin text not null,
  created_at timestamp with time zone default now() not null
);

create table public.qz_attempts (
  id uuid default gen_random_uuid() not null,
  contest_id uuid not null,
  player_id uuid not null,
  started_at timestamp with time zone default now() not null,
  submitted_at timestamp with time zone,
  score smallint,
  is_late boolean,
  leave_count integer default 0 not null,
  elapsed_seconds integer generated always as ((floor(EXTRACT(epoch FROM (submitted_at - started_at))))::integer) stored
);

create table public.qz_attempt_items (
  attempt_id uuid not null,
  question_id uuid not null,
  "position" smallint not null,
  choice_order smallint[] not null
);

create table public.qz_responses (
  attempt_id uuid not null,
  question_id uuid not null,
  choice smallint not null
);

-- ===== 2. 제약(기본 키, UNIQUE, CHECK, 외래 키) =====

alter table public.qz_profiles add constraint qz_profiles_pkey PRIMARY KEY (user_id);
alter table public.qz_contests add constraint qz_contests_pkey PRIMARY KEY (id);
alter table public.qz_contest_sources add constraint qz_contest_sources_pkey PRIMARY KEY (contest_id);
alter table public.qz_questions add constraint qz_questions_pkey PRIMARY KEY (id);
alter table public.qz_attempts add constraint qz_attempts_pkey PRIMARY KEY (id);
alter table public.qz_attempt_items add constraint qz_attempt_items_pkey PRIMARY KEY (attempt_id, question_id);
alter table public.qz_responses add constraint qz_responses_pkey PRIMARY KEY (attempt_id, question_id);
alter table public.qz_attempts add constraint qz_attempts_one_per_contest UNIQUE (contest_id, player_id);
alter table public.qz_attempt_items add constraint qz_attempt_items_position_unique UNIQUE (attempt_id, "position");
alter table public.qz_profiles add constraint qz_profiles_display_name_check CHECK (((char_length(display_name) >= 1) AND (char_length(display_name) <= 30)));
alter table public.qz_profiles add constraint qz_profiles_role_check CHECK ((role = ANY (ARRAY['setter'::text, 'player'::text])));
alter table public.qz_contests add constraint qz_contests_length_check CHECK ((((ends_at - starts_at) >= '00:06:00'::interval) AND ((ends_at - starts_at) <= '24:00:00'::interval)));
alter table public.qz_contests add constraint qz_contests_title_check CHECK (((char_length(title) >= 1) AND (char_length(title) <= 100)));
alter table public.qz_contest_sources add constraint qz_contest_sources_source_text_check CHECK ((char_length(source_text) <= 20000));
alter table public.qz_questions add constraint qz_questions_body_check CHECK (((char_length(body) >= 1) AND (char_length(body) <= 1000)));
alter table public.qz_questions add constraint qz_questions_choices_check CHECK (((array_ndims(choices) = 1) AND (array_length(choices, 1) = 4)));
alter table public.qz_questions add constraint qz_questions_choices_length_check CHECK (((array_lower(choices, 1) = 1) AND (char_length(choices[1]) <= 200) AND (char_length(choices[2]) <= 200) AND (char_length(choices[3]) <= 200) AND (char_length(choices[4]) <= 200)));
alter table public.qz_questions add constraint qz_questions_correct_choice_check CHECK (((correct_choice >= 1) AND (correct_choice <= 4)));
alter table public.qz_questions add constraint qz_questions_criterion_check CHECK ((char_length(criterion) <= 1000));
alter table public.qz_questions add constraint qz_questions_evidence_check CHECK ((char_length(evidence) <= 2000));
alter table public.qz_questions add constraint qz_questions_evidence_source_check CHECK ((char_length(evidence_source) <= 500));
alter table public.qz_questions add constraint qz_questions_origin_check CHECK ((origin = ANY (ARRAY['manual'::text, 'ai'::text])));
alter table public.qz_attempts add constraint qz_attempts_late_zero CHECK (((NOT is_late) OR (score = 0)));
alter table public.qz_attempts add constraint qz_attempts_leave_count_check CHECK ((leave_count >= 0));
alter table public.qz_attempts add constraint qz_attempts_score_check CHECK (((score >= 0) AND (score <= 20)));
alter table public.qz_attempts add constraint qz_attempts_submit_fields_check CHECK ((((submitted_at IS NULL) AND (score IS NULL) AND (is_late IS NULL)) OR ((submitted_at IS NOT NULL) AND (score IS NOT NULL) AND (is_late IS NOT NULL))));
alter table public.qz_attempts add constraint qz_attempts_submitted_after_start CHECK ((submitted_at >= started_at));
alter table public.qz_attempt_items add constraint qz_attempt_items_choice_order_check CHECK (((array_ndims(choice_order) = 1) AND (array_length(choice_order, 1) = 4) AND (choice_order @> ARRAY[(1)::smallint, (2)::smallint, (3)::smallint, (4)::smallint])));
alter table public.qz_attempt_items add constraint qz_attempt_items_position_check CHECK ((("position" >= 1) AND ("position" <= 20)));
alter table public.qz_responses add constraint qz_responses_choice_check CHECK (((choice >= 1) AND (choice <= 4)));
alter table public.qz_profiles add constraint qz_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id);
alter table public.qz_contests add constraint qz_contests_setter_id_fkey FOREIGN KEY (setter_id) REFERENCES qz_profiles(user_id);
alter table public.qz_contest_sources add constraint qz_contest_sources_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE;
alter table public.qz_questions add constraint qz_questions_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE;
alter table public.qz_attempts add constraint qz_attempts_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id);
alter table public.qz_attempts add constraint qz_attempts_player_id_fkey FOREIGN KEY (player_id) REFERENCES qz_profiles(user_id);
alter table public.qz_attempt_items add constraint qz_attempt_items_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES qz_attempts(id) ON DELETE CASCADE;
alter table public.qz_attempt_items add constraint qz_attempt_items_question_id_fkey FOREIGN KEY (question_id) REFERENCES qz_questions(id);
alter table public.qz_responses add constraint qz_responses_item_fkey FOREIGN KEY (attempt_id, question_id) REFERENCES qz_attempt_items(attempt_id, question_id);

-- ===== 3. 함수(RPC, 트리거 함수, 공백류 도우미) =====

create function public.qz_ws_strip(x text)
returns text
language sql
immutable
set search_path = ''
as $$
  select regexp_replace(coalesce(x, ''), U&'[[:space:]\0085\00a0\1680\180e\2000-\200f\2028-\202f\205f-\2064\3000\feff]', '', 'g');
$$;

create function public.qz_ws_trim(x text)
returns text
language sql
immutable
set search_path = ''
as $$
  select regexp_replace(coalesce(x, ''), U&'^[[:space:]\0085\00a0\1680\180e\2000-\200f\2028-\202f\205f-\2064\3000\feff]+|[[:space:]\0085\00a0\1680\180e\2000-\200f\2028-\202f\205f-\2064\3000\feff]+$', '', 'g');
$$;

create function public.qz_zw_strip(x text)
returns text
language sql
immutable
set search_path = ''
as $$
  select regexp_replace(coalesce(x, ''), U&'[\00ad\180e\200b-\200f\202a-\202e\2060-\2064\feff]', '', 'g');
$$;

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

create or replace function public.qz_t6_sources_before_update()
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

  if new.source_text is distinct from old.source_text and exists (
    select 1
    from public.qz_questions q
    where q.contest_id = old.contest_id
      and q.approved
      and strpos(coalesce(new.source_text, ''), public.qz_ws_trim(q.evidence)) = 0
  ) then
    raise exception 'T6: 승인한 문항의 근거 문장이 새 자료에 없습니다. 그 문항의 승인을 취소한 뒤 자료를 고쳐 주세요.';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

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

create or replace function public.qz_t8_questions_before_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_starts timestamptz;
  v_source text;
  v_evidence text;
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
    -- 1. 최상급 표현이 본문이나 선택지에 있으면(폭 없는 글자를 지운 뒤) 판단 기준이 있어야 한다
    if (
         public.qz_zw_strip(new.body) ~ '가장|최초|최고|제일|최대|최소'
      or exists (
           select 1 from unnest(new.choices) as ch(c)
           where public.qz_zw_strip(ch.c) ~ '가장|최초|최고|제일|최대|최소'
         )
    ) and public.qz_ws_strip(new.criterion) = '' then
      raise exception 'T8: 최상급 표현이 있는 문항은 판단 기준을 적어야 합니다.';
    end if;

    -- 2. 근거 문장이 있고(글자 4자 이상), 그 대회 자료 안에 그대로 있어야 한다
    v_evidence := public.qz_ws_trim(new.evidence);
    if public.qz_ws_strip(v_evidence) = '' then
      raise exception 'T8: 근거 문장이 비어 있습니다.';
    end if;
    if length(regexp_replace(v_evidence, '[^0-9A-Za-z가-힣]', '', 'g')) < 4 then
      raise exception 'T8: 근거 문장은 글자(한글, 영문, 숫자)가 4자 이상이어야 합니다.';
    end if;
    select s.source_text into v_source
    from public.qz_contest_sources s
    where s.contest_id = new.contest_id;
    if strpos(coalesce(v_source, ''), v_evidence) = 0 then
      raise exception 'T8: 근거 문장이 자료에 없습니다.';
    end if;

    -- 3. 근거의 출처가 있어야 한다(공백류만 있으면 빈 칸)
    if public.qz_ws_strip(new.evidence_source) = '' then
      raise exception 'T8: 근거의 출처를 적어야 합니다.';
    end if;

    -- 4. 선택지 4개가 공백류를 모두 지운 뒤 비어 있지 않고 서로 달라야 한다
    if (
      select count(distinct public.qz_ws_strip(ch.c))
      from unnest(new.choices) as ch(c)
      where public.qz_ws_strip(ch.c) <> ''
    ) <> 4 then
      raise exception 'T8: 선택지 4개는 비어 있지 않고 서로 달라야 합니다.';
    end if;
  end if;

  return new;
end;
$$;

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

-- ===== 4. 트리거(T1~T14) =====

CREATE TRIGGER qz_t1_on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION qz_t1_handle_new_user();
CREATE TRIGGER qz_t12_attempt_items_before_change BEFORE DELETE OR UPDATE ON public.qz_attempt_items FOR EACH ROW EXECUTE FUNCTION qz_t12_attempt_items_before_change();
CREATE TRIGGER qz_t10_attempts_before_update BEFORE UPDATE ON public.qz_attempts FOR EACH ROW EXECUTE FUNCTION qz_t10_attempts_before_update();
CREATE TRIGGER qz_t11_attempts_before_delete BEFORE DELETE ON public.qz_attempts FOR EACH ROW EXECUTE FUNCTION qz_t11_attempts_before_delete();
CREATE TRIGGER qz_t6_sources_before_update BEFORE UPDATE ON public.qz_contest_sources FOR EACH ROW EXECUTE FUNCTION qz_t6_sources_before_update();
CREATE TRIGGER qz_t4_contests_after_insert AFTER INSERT ON public.qz_contests FOR EACH ROW EXECUTE FUNCTION qz_t4_contests_after_insert();
CREATE TRIGGER qz_t4_contests_before_insert BEFORE INSERT ON public.qz_contests FOR EACH ROW EXECUTE FUNCTION qz_t4_contests_before_insert();
CREATE TRIGGER qz_t5_contests_before_change BEFORE DELETE OR UPDATE ON public.qz_contests FOR EACH ROW EXECUTE FUNCTION qz_t5_contests_before_change();
CREATE TRIGGER qz_t2_profiles_before_update BEFORE UPDATE ON public.qz_profiles FOR EACH ROW EXECUTE FUNCTION qz_t2_profiles_before_update();
CREATE TRIGGER qz_t3_profiles_before_delete BEFORE DELETE ON public.qz_profiles FOR EACH ROW EXECUTE FUNCTION qz_t3_profiles_before_delete();
CREATE TRIGGER qz_t7_questions_before_insert BEFORE INSERT ON public.qz_questions FOR EACH ROW EXECUTE FUNCTION qz_t7_questions_before_insert();
CREATE TRIGGER qz_t8_questions_before_update BEFORE UPDATE ON public.qz_questions FOR EACH ROW EXECUTE FUNCTION qz_t8_questions_before_update();
CREATE TRIGGER qz_t9_questions_before_delete BEFORE DELETE ON public.qz_questions FOR EACH ROW EXECUTE FUNCTION qz_t9_questions_before_delete();
CREATE TRIGGER qz_t13_responses_before_write BEFORE INSERT OR UPDATE ON public.qz_responses FOR EACH ROW EXECUTE FUNCTION qz_t13_responses_before_write();
CREATE TRIGGER qz_t14_responses_before_delete BEFORE DELETE ON public.qz_responses FOR EACH ROW EXECUTE FUNCTION qz_t14_responses_before_delete();

-- ===== 5. RLS =====

alter table public.qz_profiles enable row level security;
alter table public.qz_contests enable row level security;
alter table public.qz_contest_sources enable row level security;
alter table public.qz_questions enable row level security;
alter table public.qz_attempts enable row level security;
alter table public.qz_attempt_items enable row level security;
alter table public.qz_responses enable row level security;

-- ===== 6. 정책 =====

create policy qz_profiles_select_own on public.qz_profiles as permissive for select to authenticated
  using ((user_id = ( SELECT auth.uid() AS uid)));

create policy qz_profiles_update_own_before_role on public.qz_profiles as permissive for update to authenticated
  using (((user_id = ( SELECT auth.uid() AS uid)) AND (role IS NULL)))
  with check ((user_id = ( SELECT auth.uid() AS uid)));

create policy qz_contests_delete_own_before_start on public.qz_contests as permissive for delete to authenticated
  using (((setter_id = ( SELECT auth.uid() AS uid)) AND (starts_at > now())));

create policy qz_contests_insert_setter on public.qz_contests as permissive for insert to authenticated
  with check (((setter_id = ( SELECT auth.uid() AS uid)) AND (EXISTS ( SELECT 1
   FROM qz_profiles p
  WHERE ((p.user_id = ( SELECT auth.uid() AS uid)) AND (p.role = 'setter'::text))))));

create policy qz_contests_select_all on public.qz_contests as permissive for select to anon, authenticated
  using (true);

create policy qz_contests_update_own_before_start on public.qz_contests as permissive for update to authenticated
  using (((setter_id = ( SELECT auth.uid() AS uid)) AND (starts_at > now())))
  with check ((setter_id = ( SELECT auth.uid() AS uid)));

create policy qz_sources_select_own on public.qz_contest_sources as permissive for select to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_contest_sources.contest_id) AND (c.setter_id = ( SELECT auth.uid() AS uid))))));

create policy qz_sources_update_own_before_start on public.qz_contest_sources as permissive for update to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_contest_sources.contest_id) AND (c.setter_id = ( SELECT auth.uid() AS uid)) AND (c.starts_at > now())))))
  with check ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_contest_sources.contest_id) AND (c.setter_id = ( SELECT auth.uid() AS uid))))));

create policy qz_questions_delete_own_before_start on public.qz_questions as permissive for delete to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_questions.contest_id) AND (c.setter_id = ( SELECT auth.uid() AS uid)) AND (c.starts_at > now())))));

create policy qz_questions_insert_own_before_start on public.qz_questions as permissive for insert to authenticated
  with check ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_questions.contest_id) AND (c.setter_id = ( SELECT auth.uid() AS uid)) AND (c.starts_at > now())))));

create policy qz_questions_select_own on public.qz_questions as permissive for select to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_questions.contest_id) AND (c.setter_id = ( SELECT auth.uid() AS uid))))));

create policy qz_questions_update_own_before_start on public.qz_questions as permissive for update to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_questions.contest_id) AND (c.setter_id = ( SELECT auth.uid() AS uid)) AND (c.starts_at > now())))))
  with check ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_questions.contest_id) AND (c.setter_id = ( SELECT auth.uid() AS uid))))));

create policy qz_attempts_select_own_or_setter on public.qz_attempts as permissive for select to authenticated
  using (((player_id = ( SELECT auth.uid() AS uid)) OR (EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_attempts.contest_id) AND (c.setter_id = ( SELECT auth.uid() AS uid)))))));

-- ===== 7. 테이블, 열 권한 =====

revoke all on table public.qz_profiles from public, anon, authenticated;
grant select on table public.qz_profiles to authenticated;
grant update (display_name) on table public.qz_profiles to authenticated;
grant update (role) on table public.qz_profiles to authenticated;

revoke all on table public.qz_contests from public, anon, authenticated;
grant select on table public.qz_contests to anon;
grant delete on table public.qz_contests to authenticated;
grant select on table public.qz_contests to authenticated;
grant insert (setter_id) on table public.qz_contests to authenticated;
grant insert (title) on table public.qz_contests to authenticated;
grant insert (starts_at) on table public.qz_contests to authenticated;
grant insert (ends_at) on table public.qz_contests to authenticated;
grant update (title) on table public.qz_contests to authenticated;
grant update (starts_at) on table public.qz_contests to authenticated;
grant update (ends_at) on table public.qz_contests to authenticated;

revoke all on table public.qz_contest_sources from public, anon, authenticated;
grant select on table public.qz_contest_sources to authenticated;
grant update (source_text) on table public.qz_contest_sources to authenticated;

revoke all on table public.qz_questions from public, anon, authenticated;
grant delete on table public.qz_questions to authenticated;
grant select on table public.qz_questions to authenticated;
grant insert (contest_id) on table public.qz_questions to authenticated;
grant insert (body) on table public.qz_questions to authenticated;
grant insert (choices) on table public.qz_questions to authenticated;
grant insert (correct_choice) on table public.qz_questions to authenticated;
grant insert (approved) on table public.qz_questions to authenticated;
grant insert (criterion) on table public.qz_questions to authenticated;
grant insert (evidence) on table public.qz_questions to authenticated;
grant insert (evidence_source) on table public.qz_questions to authenticated;
grant insert (origin) on table public.qz_questions to authenticated;
grant update (body) on table public.qz_questions to authenticated;
grant update (choices) on table public.qz_questions to authenticated;
grant update (correct_choice) on table public.qz_questions to authenticated;
grant update (approved) on table public.qz_questions to authenticated;
grant update (criterion) on table public.qz_questions to authenticated;
grant update (evidence) on table public.qz_questions to authenticated;
grant update (evidence_source) on table public.qz_questions to authenticated;

revoke all on table public.qz_attempts from public, anon, authenticated;
grant select on table public.qz_attempts to authenticated;

revoke all on table public.qz_attempt_items from public, anon, authenticated;

revoke all on table public.qz_responses from public, anon, authenticated;

-- ===== 8. 함수 실행 권한 =====

revoke execute on function
  public.qz_ws_strip(text),
  public.qz_ws_trim(text),
  public.qz_zw_strip(text),
  public.qz_approved_count(uuid),
  public.qz_contest_attempts(uuid),
  public.qz_get_attempt(uuid),
  public.qz_leaderboard(uuid),
  public.qz_my_result(uuid),
  public.qz_record_leave(uuid),
  public.qz_save_response(uuid, uuid, integer),
  public.qz_start_attempt(uuid),
  public.qz_submit_attempt(uuid),
  public.qz_t10_attempts_before_update(),
  public.qz_t11_attempts_before_delete(),
  public.qz_t12_attempt_items_before_change(),
  public.qz_t13_responses_before_write(),
  public.qz_t14_responses_before_delete(),
  public.qz_t1_handle_new_user(),
  public.qz_t2_profiles_before_update(),
  public.qz_t3_profiles_before_delete(),
  public.qz_t4_contests_after_insert(),
  public.qz_t4_contests_before_insert(),
  public.qz_t5_contests_before_change(),
  public.qz_t6_sources_before_update(),
  public.qz_t7_questions_before_insert(),
  public.qz_t8_questions_before_update(),
  public.qz_t9_questions_before_delete()
from public, anon, authenticated;

grant execute on function
  public.qz_approved_count(uuid),
  public.qz_leaderboard(uuid)
to anon, authenticated;

grant execute on function
  public.qz_contest_attempts(uuid),
  public.qz_get_attempt(uuid),
  public.qz_my_result(uuid),
  public.qz_record_leave(uuid),
  public.qz_save_response(uuid, uuid, integer),
  public.qz_start_attempt(uuid),
  public.qz_submit_attempt(uuid)
to authenticated;
