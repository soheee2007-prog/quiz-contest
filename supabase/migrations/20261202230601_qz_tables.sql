-- 2026-12-02 23:06 KST
-- PLAN 단계 2: qz_ 테이블과 제약(DESIGN 2.1절, 공고 2.7.3항)
-- 모든 qz_ 테이블은 만들자마자 RLS를 켠다. 정책은 단계 3에서 만든다.
-- 정책이 없는 동안에는 anon, authenticated가 아무 행도 읽거나 쓸 수 없다.

-- 사용자 1명당 1행
create table public.qz_profiles (
  user_id      uuid primary key references auth.users (id),
  display_name text not null check (char_length(display_name) between 1 and 30),
  role         text check (role in ('setter', 'player')),  -- NULL이면 아직 안 정함
  created_at   timestamptz not null default now()
);
alter table public.qz_profiles enable row level security;

-- 대회
create table public.qz_contests (
  id         uuid primary key default gen_random_uuid(),
  setter_id  uuid not null references public.qz_profiles (user_id),
  title      text not null check (char_length(title) between 1 and 100),
  starts_at  timestamptz not null,
  ends_at    timestamptz not null,
  created_at timestamptz not null default now(),
  -- R-2.2-3 c: 대회 길이 6분 이상 24시간 이하
  constraint qz_contests_length_check
    check (ends_at - starts_at between interval '6 minutes' and interval '24 hours')
);
alter table public.qz_contests enable row level security;

-- 대회 자료(추가 테이블). 대회마다 1행, T4가 대회를 만들 때 함께 만든다.
create table public.qz_contest_sources (
  contest_id  uuid primary key references public.qz_contests (id) on delete cascade,
  source_text text not null default '' check (char_length(source_text) <= 20000),
  updated_at  timestamptz not null default now()
);
alter table public.qz_contest_sources enable row level security;

-- 문항
create table public.qz_questions (
  id              uuid primary key default gen_random_uuid(),
  contest_id      uuid not null references public.qz_contests (id) on delete cascade,
  body            text not null check (char_length(body) between 1 and 1000),
  -- 선택지 4개(출제자가 넣은 순서). 2차원 배열을 막으려고 차원 수도 검사한다.
  choices         text[] not null
    check (array_ndims(choices) = 1 and array_length(choices, 1) = 4),
  correct_choice  smallint not null check (correct_choice between 1 and 4),  -- 섞기 전 번호
  approved        boolean not null default false,
  criterion       text not null default '' check (char_length(criterion) <= 1000),
  evidence        text not null default '' check (char_length(evidence) <= 2000),
  evidence_source text not null default '' check (char_length(evidence_source) <= 500),
  origin          text not null check (origin in ('manual', 'ai')),
  created_at      timestamptz not null default now()
);
alter table public.qz_questions enable row level security;

-- 응시
create table public.qz_attempts (
  id              uuid primary key default gen_random_uuid(),
  contest_id      uuid not null references public.qz_contests (id),
  player_id       uuid not null references public.qz_profiles (user_id),
  started_at      timestamptz not null default now(),  -- DB 시각
  submitted_at    timestamptz,                         -- NULL이면 미제출
  score           smallint check (score between 0 and 20),
  is_late         boolean,
  leave_count     integer not null default 0 check (leave_count >= 0),
  -- 풀이 시간(초, 버림). 생성 열이라 직접 넣을 수 없다.
  elapsed_seconds integer generated always as
    (floor(extract(epoch from (submitted_at - started_at)))::integer) stored,
  -- R-2.2-4 a: 한 대회에 한 번만 응시
  constraint qz_attempts_one_per_contest unique (contest_id, player_id),
  -- 제출 전에는 셋 다 NULL, 제출 뒤에는 셋 다 값이 있다
  constraint qz_attempts_submit_fields_check check (
    (submitted_at is null and score is null and is_late is null)
    or (submitted_at is not null and score is not null and is_late is not null)
  ),
  constraint qz_attempts_submitted_after_start check (submitted_at >= started_at),
  -- R-2.2-5 b: 지각이면 0점
  constraint qz_attempts_late_zero check (not is_late or score = 0)
);
alter table public.qz_attempts enable row level security;

-- 응시마다 섞은 순서(추가 테이블). 응시를 시작할 때 한 번 만들고 바꾸지 않는다.
create table public.qz_attempt_items (
  attempt_id   uuid not null references public.qz_attempts (id) on delete cascade,
  question_id  uuid not null references public.qz_questions (id),
  position     smallint not null check (position between 1 and 20),
  -- 화면의 k번째 선택지 = 원래 choice_order[k]번. 1~4를 한 번씩 담은 1차원 배열이어야 한다.
  choice_order smallint[] not null check (
    array_ndims(choice_order) = 1
    and array_length(choice_order, 1) = 4
    and choice_order @> array[1, 2, 3, 4]::smallint[]
  ),
  primary key (attempt_id, question_id),
  constraint qz_attempt_items_position_unique unique (attempt_id, position)
);
alter table public.qz_attempt_items enable row level security;

-- 답안. 그 응시에 나온 문항에만 답할 수 있다(R-X-4).
create table public.qz_responses (
  attempt_id  uuid not null,
  question_id uuid not null,
  choice      smallint not null check (choice between 1 and 4),  -- 섞기 전 번호
  primary key (attempt_id, question_id),
  constraint qz_responses_item_fkey foreign key (attempt_id, question_id)
    references public.qz_attempt_items (attempt_id, question_id)
);
alter table public.qz_responses enable row level security;
