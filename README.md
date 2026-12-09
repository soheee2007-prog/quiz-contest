<!-- 2026-12-09 15:31 KST -->

# 공정한 온라인 퀴즈 대회 웹 앱

기말 과제(공고 `docs/기말 과제 공고 261126.md`, 보완판 `docs/기말 과제 공고 261204.pdf`)로 만든 퀴즈 대회 앱이다.

- 앱 주소: https://quiz-contest-chi.vercel.app
- 스택: Next.js(App Router), Vercel, Supabase(Postgres, Auth, RLS), 깃허브 로그인과 채점용 이메일 로그인, 오픈라우터(AI 초안)

## 1. 쓰는 법

**외부인(로그인하지 않은 사람)**
1. 첫 화면의 대회 목록(시작 전, 진행 중, 끝난 대회 모두)에서 대회 링크를 누른다.
2. 대회 화면에서 시작 시각과 종료 시각, 순위표(순위, 이름, 점수, 걸린 초)를 본다.
3. 대회를 열거나 응시하려면 첫 화면에서 이메일이나 깃허브로 로그인한다(깃허브 첫 로그인이면 표시 이름과 역할을 한 번만 고른다).

**출제자**
1. 첫 화면의 「대회 열기」 링크로 가서 이름, 시작 시각, 종료 시각(한국 시각, 길이 6분~24시간)을 넣고 저장한다.
2. 대회 화면에서 자료를 붙여 넣어 저장하고, AI 초안 단추나 손으로 넣는 칸으로 문항을 저장한다. 저장한 문항은 초안이다.
3. 초안마다 판단 기준, 근거 문장(자료에서 그대로 따옴), 근거의 출처를 채워 승인한다. 시작 전까지 승인 문항을 5~20개로 맞추고, 대회 중에는 응시 목록에서 응시마다 화면을 벗어난 횟수를 본다.

**응시자**
1. 진행 중인 대회의 대회 화면에서 「응시 시작」을 누른다. 대회마다 한 번만 응시할 수 있다.
2. 응시 화면에서 섞인 문항을 5분 안에 풀고 제출한다. 새로 고치거나 다시 들어오면 같은 응시를 이어 푼다.
3. 대회 화면의 내 답안에서 점수를 바로 보고, 정답 공개 시각(종료 시각 + 5분) 뒤에는 내 답안과 정답을 함께 본다.

## 2. 접근 제한 방식: 2가지 방식을 함께 씀

브라우저는 publishable 키로 Supabase에 직접 요청할 수 있다고 보고, 규칙을 DB에서 먼저 막고 서버에서 한 번 더 검사한다.

- **강의 8장 방식(DB, 첫째 방어)**: Supabase 로그인과 RLS
  - 모든 `qz_` 테이블에 RLS를 켜고, 테이블과 열 권한을 필요한 만큼만 준다(예: 응시와 답안 테이블에는 직접 쓰기 권한이 없음).
  - 제약(CHECK, UNIQUE, 외래 키)과 트리거 T1~T14가 역할 바꾸기, 시작 뒤 수정, 규칙에 어긋난 승인, 제출 뒤 답안 수정 같은 요청을 막는다.
  - 응시 시작, 답안 저장, 제출, 순위표, 내 결과는 `SECURITY DEFINER` DB 함수가 맡는다. 함수 안에서 `auth.uid()`, 역할, 소유자, DB 시각(`now()`)을 직접 검사하고 `search_path`를 비워 둔다.
- **강의 7장 방식(서버, 둘째 방어)**: Next.js 서버 코드
  - Server Action이 로그인, 역할, 소유자, 시각을 다시 검사하고, 화면마다 그 사용자가 볼 수 있는 데이터만 골라 보낸다(정답, 남의 답안, 출제 자료는 볼 권한이 없는 사용자에게 보내지 않음).
- 오픈라우터 키는 서버 환경 변수에만 두고, 앱은 Supabase secret 키를 쓰지 않는다.
- 자세한 대응표: `docs/DESIGN.md` 5장, DB 정의 전체: `db/schema.sql`

## 3. DB 구조 변경(공고 2.7.3항 대비)

2.7.3항의 테이블과 열은 이름과 위치를 모두 그대로 두었다(`qz_profiles.role`도 그대로). 아래를 더했다.

**더한 테이블**

| 테이블 | 열 | 쓰임 |
|---|---|---|
| `qz_contest_sources` | `contest_id`(기본 키, `qz_contests.id` 참조), `source_text`, `updated_at` | 대회의 자료(붙여 넣은 글). 출제자 본인만 읽음 |
| `qz_attempt_items` | `attempt_id`, `question_id`, `position`, `choice_order` | 응시마다 섞은 문항 순서와 문항별 선택지 순서. `qz_responses`가 (`attempt_id`, `question_id`)로 이 테이블을 참조함 |

**더한 열**

| 테이블 | 더한 열 | 쓰임 |
|---|---|---|
| `qz_profiles` | `created_at` | 만든 시각 |
| `qz_contests` | `created_at` | 만든 시각 |
| `qz_questions` | `criterion`, `evidence`, `evidence_source` | 판단 기준, 근거 문장, 근거의 출처(공고 2.5절 3번, 4번) |
| `qz_questions` | `origin`, `created_at` | 손으로 넣음(`manual`)인지 AI 초안(`ai`)인지, 만든 시각 |
| `qz_attempts` | `is_late` | 지각 제출 여부(DB 시각으로 판단, 지각이면 점수 0) |
| `qz_attempts` | `leave_count` | 응시 화면을 벗어난 횟수 |
| `qz_attempts` | `elapsed_seconds` | `submitted_at - started_at`의 초(소수점 아래 버림). DB가 계산하는 생성 열 |

- 바꾼 성질: `qz_profiles.role`은 역할을 정하기 전 상태를 위해 NULL을 허용한다. NULL일 때 한 번만 `setter`나 `player`로 정할 수 있고, 정한 뒤에는 바꿀 수 없다.

## 4. 문서와 파일 경로

| 문서 | 경로 |
|---|---|
| PRD | `docs/PRD.md` |
| 설계 | `docs/DESIGN.md` |
| 구현 계획 | `docs/PLAN.md` |
| 시험 계획 | `docs/TEST-PLAN.md` |
| 증거 사례 목록 | `docs/evidence.md` |
| 시험 결과와 원문 | `report/evidence/` |
| DB 정의 | `db/schema.sql` |
| 마이그레이션 | `supabase/migrations/` |
| 프로젝트 지침 | `CLAUDE.md` |

| 종류 | 이름 | 경로 |
|---|---|---|
| 커스텀 명령어 | `/attack` | `.claude/commands/attack.md` |
| 서브에이전트 | `security-reviewer` | `.claude/agents/security-reviewer.md` |
| 서브에이전트 | `test-runner` | `.claude/agents/test-runner.md` |
| 스킬 | `testid-check` | `.claude/skills/testid-check/SKILL.md` |
| 스킬 | `evidence` | `.claude/skills/evidence/SKILL.md` |
