-- 2026-12-09 15:12 KST
-- 공격 시험에서 막지 못한 F1, F3 고치기(docs/evidence.md 사례 4, 6)
--
-- 1. 공백류 도우미 함수 3개
--    - btrim(x)은 스페이스만 잘라, 탭, 줄바꿈, 전각 공백(U+3000), 폭 없는 공백(U+200B) 등이 남았다.
--    - 공백류: [[:space:]], U+0085, U+00A0, U+1680, U+180E, U+2000~U+200F, U+2028~U+202F, U+205F~U+2064, U+3000, U+FEFF
--    - 폭 없는 글자: U+00AD, U+180E, U+200B~U+200F, U+202A~U+202E, U+2060~U+2064, U+FEFF
-- 2. T8(승인 조건 검사)
--    - 판단 기준, 근거의 출처: 공백류를 모두 지운 뒤 비었으면 빈 칸으로 본다.
--    - 최상급 표현: 폭 없는 글자를 지운 뒤 찾는다. 보통 공백은 지우지 않는다(「숙제 일부」가 「제일」로 잡히지 않게).
--    - 근거 문장: 앞뒤 공백류를 잘라 자료에서 찾는다. 글자(한글, 영문, 숫자)가 4자 이상이어야 한다.
--    - 선택지: 공백류를 모두 지운 값이 비지 않고 서로 달라야 한다.
-- 3. T6(자료 고치기): 승인한 문항이 있으면, 그 근거 문장이 새 자료에 모두 그대로 있을 때만 허용한다.
-- create or replace는 트리거 연결과 실행 권한을 그대로 둔다.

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

-- 트리거 안에서만 쓴다. 바깥에서 RPC로 부를 까닭이 없으므로 실행 권한을 회수한다.
revoke execute on function
  public.qz_ws_strip(text),
  public.qz_ws_trim(text),
  public.qz_zw_strip(text)
from public, anon, authenticated;

-- T6: 시작한 대회의 자료 고치기 거부(R-2.2-3 f).
--     승인한 문항의 근거 문장이 새 자료에 없으면 거부(R-2.5-3 b).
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

-- T8: 시작한 대회의 문항 고치기 거부, 대회 변경 거부, 승인된 문항의 내용 변경 거부,
--     승인할 때(false → true) 승인 조건 4가지 검사(DESIGN 4.5절)(R-2.2-3 f, R-2.5-3)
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
