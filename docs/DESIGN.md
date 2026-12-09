<!-- 2026-12-02 21:56 KST -->

# 설계: 공정한 온라인 퀴즈 대회 웹 앱

- 근거 문서: `docs/PRD.md`, `docs/기말 과제 공고 261126.md`(커밋 `c486932`, 이하 "공고")
- 규칙 ID(R-2.2-3 등)는 PRD 4장의 ID를 그대로 쓴다.
- 표기: `[설계 결정]`은 PRD에 없던 것을 이 문서에서 새로 정한 것이다. 8장에서 검토를 요청한다.
- 접근 제한 방식: **"2가지 방식을 함께 씀"**(RLS + 서버 검사). PRD R-2.7-2, 7.2절과 같다.

---

## 0. 설계 원칙

1. **DB가 마지막 방어선이다.** 브라우저는 publishable 키와 사용자 세션을 갖고 있으므로, 누구든 우리 화면과 서버를 거치지 않고 Supabase에 직접 요청할 수 있다. 그래서 공고 2장의 모든 금지 규칙은 DB(RLS, 제약, 트리거, DB 함수)만으로도 지켜져야 한다.
2. **서버 코드는 두 번째 검사다.** Next.js Server Action이 로그인, 역할, 소유자, 시각을 다시 확인한 뒤 DB를 호출한다. 잘못된 요청에 알맞은 「막힘」 안내를 만들어 주는 역할도 한다.
3. **화면 표시는 방어가 아니다.** 단추를 숨기거나 끄는 것은 사용 편의와 공고 2.4절 표시 기준을 위한 것이다.
4. **"남에게 보이면 안 되는 열"은 표를 나누거나 DB 함수로만 꺼낸다.** RLS는 행 단위로만 막기 때문이다(정답, 자료, 근거).
5. **값은 DB가 정한다.** `started_at`, `submitted_at`, `score`, 지각 여부(`is_late`)는 브라우저가 보낸 값을 쓰지 않고, DB 시각(`now()`)과 DB 계산으로만 정해진다. 섞은 순서와 이탈 횟수도 DB 함수가 정한다(3.4절).
6. **앱은 secret 키를 쓰지 않는다.** 모든 요청은 사용자 세션으로 보내 RLS를 거친다. RLS를 건너뛰어야 하는 일은 검사를 내장한 `SECURITY DEFINER` DB 함수가 맡는다. 그래서 Vercel에 secret 키를 두지 않는다(6장).

## 1. 폴더 구조와 화면별 경로

### 1.1 화면별 경로

| 화면 ID | 경로 | 파일 | 비고 |
|---|---|---|---|
| S0 | (공통 꼬리말) | `app/layout.tsx` + `components/Footer.tsx` | `build-sha`, `submitter`, `logout` |
| S1 | `/` | `app/page.tsx` | 대회 목록, `contest-new` |
| S2 | (S1 안) | `components/LoginForm.tsx` | 이메일 로그인, 깃허브 로그인. 로그인하지 않았을 때만 보임 |
| (콜백) | `/auth/callback` | `app/auth/callback/route.ts` | 깃허브 인증 뒤 코드 교환, 화면 없음 |
| S3 | `/onboarding` | `app/onboarding/page.tsx` | 역할이 NULL인 사용자의 역할, 표시 이름 선택 |
| S4 | `/contests/new` | `app/contests/new/page.tsx` | 대회 개최 |
| S5 | `/contests/[id]` | `app/contests/[id]/page.tsx` | 대회 화면. 아래 영역을 모두 이 화면에 둔다 |
| S5-a | (S5 안) | `components/contest/ContestInfo.tsx` | 이름, 시작 시각, 종료 시각(한국 시각 표시) |
| S5-b | (S5 안) | `components/contest/SetterPanel.tsx`, `SourceForm.tsx`, `QuestionForm.tsx`, `DraftList.tsx` | 출제 영역(그 대회 출제자, 시작 전) |
| S5-c | (S5 안) | `components/contest/AttemptList.tsx` | 응시 목록(그 대회 출제자) |
| S5-d | (S5 안) | `components/contest/AttemptButton.tsx` | `start-attempt` 또는 이어 풀기 |
| S5-e | (S5 안) | `components/contest/MyAnswers.tsx` | 내 답안(그 대회에 제출한 본인) |
| S5-f | (S5 안) | `components/contest/Leaderboard.tsx` | 순위표(모두) |
| S6 | `/contests/[id]/attempt` | `app/contests/[id]/attempt/page.tsx` + `components/attempt/AttemptRunner.tsx` | 응시 화면(클라이언트 컴포넌트: 선택, 타이머, 이탈 감지) |

- 내 답안, 순위표, 응시 목록이 S5 안에 있으므로 `my-answers-link`, `leaderboard-link`, 「응시 목록」 링크는 만들지 않는다.
- S5는 서버 컴포넌트다. 서버가 사용자(외부인, 역할 NULL, 응시자, 그 대회 출제자, 남의 대회의 출제자)를 판별해, 그 사용자가 볼 수 있는 영역의 데이터만 DB에서 읽어 HTML로 보낸다.

### 1.2 폴더 구조

```
quiz-contest/
├─ app/
│  ├─ layout.tsx                 # 공통 틀 + 꼬리말(S0)
│  ├─ page.tsx                   # S1 첫 화면
│  ├─ auth/callback/route.ts     # 깃허브 OAuth 코드 교환
│  ├─ onboarding/page.tsx        # S3
│  └─ contests/
│     ├─ new/page.tsx            # S4
│     └─ [id]/
│        ├─ page.tsx             # S5(S5-a~f)
│        └─ attempt/page.tsx     # S6
├─ actions/                      # Server Action(서버에서만 실행)
│  ├─ auth.ts                    # 이메일 로그인, 깃허브 로그인 시작, 로그아웃
│  ├─ profile.ts                 # 역할, 표시 이름 정하기
│  ├─ contest.ts                 # 대회 개최, 수정, 자료 저장
│  ├─ question.ts                # 문항 저장, 수정, 삭제, 승인, 승인 취소, AI 초안
│  └─ attempt.ts                 # 응시 시작, 답 저장, 이탈 기록, 제출
├─ components/
│  ├─ Footer.tsx
│  ├─ LoginForm.tsx              # S2(첫 화면 안)
│  ├─ Result.tsx                 # data-testid="result" 안내 상자
│  ├─ contest/…                  # S5 영역 컴포넌트(1.1절 표)
│  └─ attempt/AttemptRunner.tsx
├─ lib/
│  ├─ supabase/server.ts         # 쿠키 세션을 쓰는 서버용 클라이언트(@supabase/ssr)
│  ├─ supabase/cookie-options.ts # 로그인 쿠키 설정
│  ├─ auth.ts                    # 현재 사용자와 qz_profiles 행 읽기
│  ├─ time.ts                    # 한국 시각 해석과 표시
│  ├─ rules.ts                   # 승인 조건 검사(서버 쪽 2차 검사, DB와 같은 규칙)
│  ├─ ai.ts                      # 오픈라우터 호출과 응답 검증
│  └─ result.ts                  # 「제출」, 「지각」, 「막힘」, 「실패」 문구 만들기
├─ proxy.ts                      # 매 요청 세션 갱신
├─ db/
│  └─ schema.sql                 # 마감 판 DB 정의(테이블, 제약, 정책, 함수, 트리거)
├─ docs/                         # 공고, PRD, DESIGN, PLAN, TEST-PLAN
├─ .claude/                      # commands/ 또는 skills/, agents/
├─ README.md
└─ CLAUDE.md
```

- 브라우저용 Supabase 클라이언트는 만들지 않는다. 로그인과 데이터 요청을 모두 Server Action에서 처리한다. 브라우저가 Supabase에 직접 요청할 일이 없으므로, 직접 요청이 오면 그것은 화면을 거치지 않은 요청이다. 이런 요청은 0장 1번에 따라 DB가 막는다.

## 2. DB 설계

### 2.1 테이블과 열

굵은 열은 공고 2.7.3항의 필수 열이며 이름을 바꾸지 않는다. 나머지는 추가한 것이다.

**`qz_profiles`** (사용자 1명당 1행)

| 열 | 형 | 제약 | 설명 |
|---|---|---|---|
| **`user_id`** | `uuid` | PK, FK → `auth.users(id)` | 로그인 사용자 고유 번호 |
| **`display_name`** | `text` | NOT NULL, 길이 1~30 | 순위표에 보이는 이름 |
| **`role`** | `text` | NULL 허용, CHECK `role in ('setter','player')` | NULL이면 아직 안 정함 |
| `created_at` | `timestamptz` | NOT NULL, 기본값 `now()` | |

- 이메일은 저장하지 않는다(`auth.users`에만 있음). 그래서 순위표나 응시 목록에 이메일이 섞여 나갈 수 없다(R-2.3-4 c, R-X-7).

**`qz_contests`** (대회)

| 열 | 형 | 제약 | 설명 |
|---|---|---|---|
| **`id`** | `uuid` | PK, 기본값 `gen_random_uuid()` | |
| **`setter_id`** | `uuid` | NOT NULL, FK → `qz_profiles(user_id)` | 개최한 출제자 |
| **`title`** | `text` | NOT NULL, 길이 1~100 | |
| **`starts_at`** | `timestamptz` | NOT NULL | |
| **`ends_at`** | `timestamptz` | NOT NULL, CHECK `ends_at - starts_at between interval '6 minutes' and interval '24 hours'` | R-2.2-3 c |
| `created_at` | `timestamptz` | NOT NULL, 기본값 `now()` | |

- 이 표는 외부인도 읽으므로 비밀스러운 열을 두지 않는다. 자료는 `qz_contest_sources`로 나눈다.

**`qz_contest_sources`** (대회 자료, 추가 테이블)

| 열 | 형 | 제약 | 설명 |
|---|---|---|---|
| `contest_id` | `uuid` | PK, FK → `qz_contests(id)` ON DELETE CASCADE | 대회마다 1행 |
| `source_text` | `text` | NOT NULL, 기본값 `''`, 길이 ≤ 20000 | 붙여 넣은 자료(R-2.5-4) |
| `updated_at` | `timestamptz` | NOT NULL, 기본값 `now()` | |

- 대회를 만들 때 빈 행을 함께 만든다.
- 그 대회 출제자만 읽는다(R-X-2). 근거 문장이 자료 안에 있는지 판정할 때 이 열을 쓴다.

**`qz_questions`** (문항)

| 열 | 형 | 제약 | 설명 |
|---|---|---|---|
| **`id`** | `uuid` | PK | |
| **`contest_id`** | `uuid` | NOT NULL, FK → `qz_contests(id)` ON DELETE CASCADE | |
| **`body`** | `text` | NOT NULL, 길이 1~1000 | 본문 |
| **`choices`** | `text[]` | NOT NULL, CHECK `array_length(choices, 1) = 4`, 글마다 길이 ≤ 200 | 선택지 4개(출제자가 넣은 순서) |
| **`correct_choice`** | `smallint` | NOT NULL, CHECK 1~4 | 섞기 전 번호 |
| **`approved`** | `boolean` | NOT NULL, 기본값 `false` | |
| `criterion` | `text` | NOT NULL, 기본값 `''`, 길이 ≤ 1000 | 판단 기준(R-2.5-3 a) |
| `evidence` | `text` | NOT NULL, 기본값 `''`, 길이 ≤ 2000 | 근거 문장(R-2.5-3 b) |
| `evidence_source` | `text` | NOT NULL, 기본값 `''`, 길이 ≤ 500 | 근거의 출처(R-2.5-3 c) |
| `origin` | `text` | NOT NULL, CHECK `origin in ('manual','ai')` | 손으로 넣음, AI 초안 |
| `created_at` | `timestamptz` | NOT NULL, 기본값 `now()` | |

- 정답(`correct_choice`)과 근거가 같은 행에 있으므로, 이 표는 그 대회 출제자만 직접 읽는다. 응시자는 3.3절의 DB 함수로 정답과 근거를 뺀 열만 받는다. 표를 나누지 않으므로 2.7.3항 구조(정답 열 위치)는 그대로다.

**`qz_attempts`** (응시)

| 열 | 형 | 제약 | 설명 |
|---|---|---|---|
| **`id`** | `uuid` | PK | |
| **`contest_id`** | `uuid` | NOT NULL, FK → `qz_contests(id)` | |
| **`player_id`** | `uuid` | NOT NULL, FK → `qz_profiles(user_id)` | 응시한 사용자(남의 대회에 응시한 출제자 포함) |
| **`started_at`** | `timestamptz` | NOT NULL, 기본값 `now()` | DB 시각 |
| **`submitted_at`** | `timestamptz` | NULL 허용 | NULL이면 미제출 |
| **`score`** | `smallint` | NULL 허용, CHECK 0~20 | 제출 전 NULL |
| `is_late` | `boolean` | NULL 허용 | 제출 전 NULL, 지각이면 true(R-2.2-5) |
| `leave_count` | `integer` | NOT NULL, 기본값 0, CHECK ≥ 0 | 화면 이탈 횟수(R-2.2-8) |
| `elapsed_seconds` | `integer` | 생성 열: `floor(extract(epoch from submitted_at - started_at))` | 풀이 시간(R-2.2-6 c) |

- UNIQUE (`contest_id`, `player_id`): 한 대회에 한 번만 응시(R-2.2-4 a).
- CHECK: `submitted_at`, `score`, `is_late`는 셋 다 NULL이거나 셋 다 값이 있다.
- CHECK: `submitted_at >= started_at`.
- CHECK: `is_late`가 true이면 `score = 0`(R-2.2-5 b).

**`qz_attempt_items`** (응시마다 섞은 순서, 추가 테이블)

| 열 | 형 | 제약 | 설명 |
|---|---|---|---|
| `attempt_id` | `uuid` | FK → `qz_attempts(id)` ON DELETE CASCADE | |
| `question_id` | `uuid` | FK → `qz_questions(id)` | 응시 시작 때 승인된 문항 |
| `position` | `smallint` | NOT NULL, CHECK 1~20 | 이 응시자에게 보이는 문항 순서 |
| `choice_order` | `smallint[]` | NOT NULL, CHECK 길이 4이고 `{1,2,3,4}`를 모두 포함 | 화면의 k번째 선택지 = 원래 `choice_order[k]`번 |

- PK (`attempt_id`, `question_id`), UNIQUE (`attempt_id`, `position`).
- 응시를 시작할 때 한 번 만들고 바꾸지 않는다. 그래서 새로 고쳐도 같은 순서가 나온다(R-2.2-7, R-X-6).

**`qz_responses`** (답안)

| 열 | 형 | 제약 | 설명 |
|---|---|---|---|
| **`attempt_id`** | `uuid` | | |
| **`question_id`** | `uuid` | | |
| **`choice`** | `smallint` | NOT NULL, CHECK 1~4 | 섞기 전 번호 |

- PK (`attempt_id`, `question_id`): 문항마다 답 1개.
- FK (`attempt_id`, `question_id`) → `qz_attempt_items(attempt_id, question_id)`: 그 응시에 나온 문항에만 답할 수 있다(R-X-4).

### 2.2 테이블 사이 관계

```mermaid
erDiagram
    auth_users ||--|| qz_profiles : "가입하면 1행"
    qz_profiles ||--o{ qz_contests : "출제자가 개최"
    qz_contests ||--|| qz_contest_sources : "자료 1개"
    qz_contests ||--o{ qz_questions : "문항 여러 개"
    qz_contests ||--o{ qz_attempts : "응시 여러 개"
    qz_profiles ||--o{ qz_attempts : "사용자가 응시"
    qz_attempts ||--|{ qz_attempt_items : "섞은 순서 5~20행"
    qz_questions ||--o{ qz_attempt_items : "문항이 응시에 나옴"
    qz_attempt_items ||--o| qz_responses : "답 0~1개"
```

### 2.3 트리거(모든 경로에 걸리는 규칙)

트리거는 RLS를 건너뛰는 secret 키 요청과 SQL 편집기 요청에도 걸린다. 시각은 모두 DB의 `now()`로 판단한다.

| ID | 테이블, 시점 | 하는 일 | 규칙 |
|---|---|---|---|
| T1 | `auth.users` AFTER INSERT | `qz_profiles` 행을 `role = NULL`로 만든다. 표시 이름은 깃허브 사용자 이름이나 이메일 앞부분으로 임시로 넣는다 | R-2.1-2 |
| T2 | `qz_profiles` BEFORE UPDATE | `user_id` 변경 거부. 기존 `role`이 NULL이 아닌데 `role`이 달라지면 거부(NULL로 되돌리기 포함) | R-2.1-2, R-2.3-5 |
| T3 | `qz_profiles` BEFORE DELETE | 거부(지우고 다시 만들어 역할을 바꾸는 길을 막음) | R-2.1-2 |
| T4 | `qz_contests` BEFORE INSERT | `setter_id`의 `role`이 `setter`인지 확인. `starts_at > now()` 확인. 빈 `qz_contest_sources` 행 생성(AFTER) | R-2.2-1, R-2.2-3 b |
| T5 | `qz_contests` BEFORE UPDATE, DELETE | `OLD.starts_at <= now()`(시작함)이면 거부. `setter_id` 변경 거부. 바뀐 `starts_at > now()` 확인 | R-2.2-3 b, f |
| T6 | `qz_contest_sources` BEFORE UPDATE | 대회가 시작했으면 거부. 승인한 문항의 근거 문장이 새 자료에 없으면 거부(12/9 추가) | R-2.2-3 f, R-2.5-3 b |
| T7 | `qz_questions` BEFORE INSERT | 대회가 시작했으면 거부. `approved`를 언제나 `false`로 바꿔 넣는다 | R-2.2-2, R-2.2-3 f |
| T8 | `qz_questions` BEFORE UPDATE | 대회가 시작했으면 거부. `contest_id` 변경 거부. 승인된 문항의 본문, 선택지, 정답, 기준, 근거를 바꾸면 거부(승인 취소 뒤 고침). `approved`가 false → true로 바뀌면 승인 조건 4가지 검사(4.5절) | R-2.2-3 f, R-2.5-3 |
| T9 | `qz_questions` BEFORE DELETE | 대회가 시작했으면 거부 | R-2.2-3 f |
| T10 | `qz_attempts` BEFORE UPDATE | 제출한 응시(`OLD.submitted_at` 있음)는 모든 변경 거부. `id`, `contest_id`, `player_id`, `started_at` 변경 거부. `leave_count`는 그대로이거나 정확히 1 늘어날 때만 허용(줄이기, 2 이상 건너뛰기, 임의 값 거부) | R-2.2-4 b, R-2.3-5, R-X-3, R-X-5 |
| T11 | `qz_attempts` BEFORE DELETE | 거부(지우고 다시 응시하는 길을 막음) | R-2.2-4 a |
| T12 | `qz_attempt_items` BEFORE UPDATE, DELETE | 거부 | R-X-6 |
| T13 | `qz_responses` BEFORE INSERT, UPDATE | 그 응시가 이미 제출됐으면 거부(제한 시간이 지나도 제출 전이면 허용, 공고 보완 12/4). UPDATE에서 `attempt_id`, `question_id` 변경 거부 | R-2.2-4 b, R-X-4 c, d |
| T14 | `qz_responses` BEFORE DELETE | 거부 | R-2.3-5 a |

- 한계: DB 소유자 권한으로 트리거 자체를 끄거나 지우면 막을 수 없다. 이것은 운영 수칙(마감 뒤 DB를 고치지 않음, 공고 3.2-1)으로 지킨다(PRD 2.2절).
- T3, T11 때문에 `auth.users`에서 사용자를 지우면 실패한다. 채점용 계정과 대회 기록을 지울 일은 없다고 보고 받아들인다.

## 3. 접근 제한(RLS와 DB 함수)

### 3.1 기본 설정

- 모든 `qz_` 테이블에 `ENABLE ROW LEVEL SECURITY`를 켠다.
- 테이블 권한(GRANT)도 함께 줄인다. `anon`, `authenticated`에서 필요 없는 권한을 회수한다(예: `qz_attempts`, `qz_attempt_items`, `qz_responses`의 INSERT, UPDATE, DELETE). 정책이 실수로 넓게 열려도 권한에서 한 번 더 막힌다.
- `role`이 NULL인 로그인 사용자는 아래 표에서 외부인과 같다. 다른 점은 자기 `qz_profiles` 행을 읽고 역할을 한 번 정할 수 있다는 것뿐이다.
- "출제자"가 남의 대회에 응시하면 그 응시에 대해서는 "응시자" 열과 같은 권한을 갖는다(PRD R-2.1-5, 교수님께 문의 중).

### 3.2 테이블별 권한 표

○ 허용, ✗ 막음. "함수"는 테이블을 직접 읽거나 쓸 수 없고, 3.3절의 DB 함수로만 할 수 있다는 뜻이다.

| 테이블 | 동작 | 외부인 | 응시자 | 출제자 |
|---|---|---|---|---|
| `qz_profiles` | 읽기 | ✗ | 본인 행만 | 본인 행만 |
| | 쓰기 | ✗ | ✗(T1이 만듦) | ✗(T1이 만듦) |
| | 고치기 | ✗ | 본인 행이고 `role`이 NULL일 때만(`role`, `display_name`) | 같음 |
| | 지우기 | ✗ | ✗ | ✗ |
| `qz_contests` | 읽기 | ○ | ○ | ○ |
| | 쓰기 | ✗ | ✗ | ○(`setter_id = 본인`, `role = 'setter'`) |
| | 고치기 | ✗ | ✗ | 본인 대회, 시작 전 |
| | 지우기 | ✗ | ✗ | 본인 대회, 시작 전 |
| `qz_contest_sources` | 읽기 | ✗ | ✗ | 본인 대회 |
| | 쓰기 | ✗ | ✗ | ✗(T4가 만듦) |
| | 고치기 | ✗ | ✗ | 본인 대회, 시작 전 |
| | 지우기 | ✗ | ✗ | ✗(대회와 함께 지워짐) |
| `qz_questions` | 읽기 | ✗ | 함수(정답, 근거 빼고, 자기 응시의 문항만) | 본인 대회 |
| | 쓰기 | ✗ | ✗ | 본인 대회, 시작 전(언제나 초안) |
| | 고치기 | ✗ | ✗ | 본인 대회, 시작 전(승인 조건 검사) |
| | 지우기 | ✗ | ✗ | 본인 대회, 시작 전 |
| `qz_attempts` | 읽기 | 함수(순위표만) | 본인 응시 | 본인 응시 + 본인 대회의 응시 |
| | 쓰기 | ✗ | 함수(응시 시작) | 함수(남의 대회 응시 시작) |
| | 고치기 | ✗ | 함수(이탈 1 올리기, 제출). 직접 고치기 ✗ | 같음(자기 응시만) |
| | 지우기 | ✗ | ✗ | ✗ |
| `qz_attempt_items` | 읽기 | ✗ | 함수 | 함수 |
| | 쓰기, 고치기, 지우기 | ✗ | ✗ | ✗ |
| `qz_responses` | 읽기 | ✗ | 함수(본인 응시만, 원래 번호는 빼고) | 같음(자기 응시만) |
| | 쓰기 | ✗ | 함수(답 고르기: 미제출, 제한 시간 안) | 같음(자기 응시만) |
| | 고치기 | ✗ | 함수(답 다시 고르기: 미제출, 제한 시간 안) | 같음(자기 응시만) |
| | 지우기 | ✗ | ✗ | ✗ |

- 출제자도 응시자의 답안(`qz_responses`)은 읽지 않는다. 공고에 출제자가 답안을 봐야 한다는 규칙이 없으므로 가장 좁게 둔다. 응시 목록(S5-c)에는 함수로 이탈 횟수와 점수만 보낸다.

### 3.3 DB 함수

#### 3.3.1 공통 규칙

- 모두 `SECURITY DEFINER`로 만든다. 이런 함수는 함수 주인의 권한으로 돌아 RLS를 건너뛰므로, 함수 안에서 `auth.uid()` 본인 확인, 역할, 시각, 대회 소유자를 직접 검사한다.
- **`search_path`를 고정한다.** 모든 함수에 `set search_path = ''`를 붙이고, 함수 안의 테이블과 우리가 만든 함수는 `public.qz_contests`처럼 스키마까지 적는다. 그래야 누가 같은 이름의 가짜 테이블이나 함수를 다른 스키마에 만들어 끼워 넣을 수 없다. `now()` 같은 기본 함수는 `pg_catalog`가 언제나 먼저 검색되므로 그대로 쓴다.
- `EXECUTE` 권한은 `public`에서 회수하고, 필요한 역할(`anon`, `authenticated`)에만 준다.
- 함수는 브라우저가 보낸 시각, 점수, 지각 여부를 인자로 받지 않는다(3.4절).
- 검사에 걸리면 정해 둔 오류 코드로 예외를 낸다. 서버는 그 코드를 「막힘: …」 문구로 바꾼다.
- 함수는 9개다. 앞 판의 8개에 답을 고를 때마다 저장하는 `qz_save_response`가 더해졌다(검토 5번 반영).

#### 3.3.2 함수가 하는 일

| 함수 | 실행 권한 | 하는 일 |
|---|---|---|
| `qz_approved_count(contest_id)` | anon, authenticated | 승인 문항 수만 돌려준다(응시 시작 단추 표시용) |
| `qz_start_attempt(contest_id)` | authenticated | 이미 응시가 있으면 새로 만들지 않고 그 응시를 돌려준다(이어 풀기). 없으면 `qz_attempts` 1행(`started_at = now()`)과 `qz_attempt_items`(문항 순서, 선택지 순서를 무작위로)를 만든다 |
| `qz_get_attempt(attempt_id)` | authenticated | 시작 시각, 마감 시각(`started_at + 5분`), DB 현재 시각, 이탈 횟수, 제출 여부, 문항 목록(보이는 순서의 본문, 섞은 순서의 선택지 글, **이미 고른 답의 화면 위치**)을 돌려준다. 정답, 근거, 원래 번호는 보내지 않는다 |
| `qz_save_response(attempt_id, question_id, position)` | authenticated | 화면 위치 1~4를 `choice_order`로 원래 번호로 바꿔 `qz_responses`에 넣거나 고친다(INSERT … ON CONFLICT UPDATE) |
| `qz_record_leave(attempt_id)` | authenticated | `leave_count`를 정확히 1 올리고 새 값을 돌려준다. 인자로 횟수를 받지 않는다 |
| `qz_submit_attempt(attempt_id)` | authenticated | 이미 저장된 답으로 채점한다. `submitted_at = now()`, `is_late`, `score`를 한 트랜잭션으로 저장한다(4.3절). 답 목록을 인자로 받지 않는다 |
| `qz_my_result(contest_id)` | authenticated | 본인 응시의 점수, 지각 여부, 문항별 행(보이는 순서의 본문, 내가 고른 선택지 글)을 돌려준다. 정답 선택지 글은 공개 시각 뒤에만 넣는다 |
| `qz_leaderboard(contest_id)` | anon, authenticated | 제출했고 지각이 아닌 응시만, `rank() over (order by score desc, elapsed_seconds asc)`, `display_name`, `score`, `elapsed_seconds`만 돌려준다 |
| `qz_contest_attempts(contest_id)` | authenticated | 응시마다 `display_name`, 시작 시각, 제출 여부, 지각 여부, 점수, `leave_count`를 돌려준다(이메일 없음) |

- `rank()`는 같은 값이면 같은 순위를 주고 다음 순위를 건너뛴다(1, 1, 3). 공고 2.3-4 d, e와 같다.

#### 3.3.3 함수별 검사 표

- "본인": `auth.uid()`가 NULL이 아니고, 그 응시의 `player_id = auth.uid()`인지 확인한다.
- "공개 시각": `ends_at + 5분`. "제한 시간 안": `now() <= started_at + 5분`. 시각은 모두 DB의 `now()`다.

| 함수 | `auth.uid()` 본인 확인 | 역할 | 시각 | 대회 소유자 | 그 밖의 검사 |
|---|---|---|---|---|---|
| `qz_approved_count` | 안 함(외부인도 호출) | 안 함 | 안 함 | 안 함 | 승인 문항 수 말고는 돌려주지 않음 |
| `qz_start_attempt` | 로그인 필수 | `role`이 NULL이면 거부 | `starts_at <= now() < ends_at`가 아니면 거부 | 그 대회 `setter_id = auth.uid()`이면 거부 | 승인 문항 5~20개, UNIQUE(`contest_id`,`player_id`) |
| `qz_get_attempt` | 응시가 본인 것 | 안 함(응시가 있으면 역할은 이미 확인됨) | 안 함(언제든 같은 응시를 이어 봄) | 안 함 | 정답, 근거, 원래 번호를 반환하지 않음 |
| `qz_save_response` | 응시가 본인 것 | 안 함 | 미제출이어야 함(제한 시간이 지나도 제출 전이면 저장) | 안 함 | 문항이 그 응시의 `qz_attempt_items`에 있어야 함, 위치 1~4 |
| `qz_record_leave` | 응시가 본인 것 | 안 함 | 미제출이어야 함(제한 시간이 지나도 제출 전이면 기록) | 안 함 | 정확히 1만 올림 |
| `qz_submit_attempt` | 응시가 본인 것 | 안 함 | 미제출이어야 함. 제한 시간이 지났으면 거부하지 않고 지각으로 접수 | 안 함 | 점수와 지각은 함수가 계산 |
| `qz_my_result` | 그 대회의 본인 응시만 | 안 함 | 공개 시각 전에는 정답 글을 빼고 반환 | 안 함 | 제출한 응시만 |
| `qz_leaderboard` | 안 함(외부인도 호출) | 안 함 | 안 함 | 안 함 | 정상 제출만, 네 항목만 반환 |
| `qz_contest_attempts` | 로그인 필수 | 안 함(소유자 확인으로 충분) | 안 함 | `setter_id = auth.uid()`여야 함 | 이메일, 답안을 반환하지 않음 |

### 3.4 브라우저가 보낸 값을 쓰지 않는 열

아래 열은 브라우저가 보낸 값을 받는 길이 없다. DB 시각(`now()`)과 DB 계산으로만 정해진다(PRD R-X-3).

| 열 | 정해지는 곳 | 바꿀 수 없게 막는 것 |
|---|---|---|
| `qz_attempts.started_at` | `qz_start_attempt`가 기본값 `now()`로 넣음 | 직접 쓰기, 고치기 권한 없음(RLS, GRANT), T10 |
| `qz_attempts.submitted_at` | `qz_submit_attempt`가 `now()`로 넣음 | 같음, 제출 뒤 T10이 모든 변경 거부 |
| `qz_attempts.is_late` | `qz_submit_attempt`가 `submitted_at > started_at + 5분`으로 계산 | 같음 |
| `qz_attempts.score` | `qz_submit_attempt`가 저장된 답과 `correct_choice`를 비교해 계산(지각이면 0) | 같음, CHECK(지각이면 0점) |
| `qz_attempts.elapsed_seconds` | 생성 열(`submitted_at - started_at`, 초, 버림) | 생성 열이라 직접 넣을 수 없음 |
| `qz_attempts.leave_count` | `qz_record_leave`가 1씩 올림 | 직접 고치기 권한 없음, T10(정확히 +1만) |

- 서버 코드(Server Action)도 이 값들을 브라우저에서 받지 않고, DB 함수에 넘기지도 않는다.

## 4. 서버에서 처리할 것과 방법

### 4.1 시각 판단

- 기준 시각은 DB의 `now()`다(R-2.2-5 e). 서버 코드의 2차 검사는 Vercel 서버의 `Date.now()`를 쓰고, 최종 판정은 DB가 한다.
- 입력 해석(`lib/time.ts`의 `parseKst`)
  - `2026-12-15T09:00`, `2026-12-15T09:00:00`처럼 시간대가 없으면 `+09:00`을 붙여 해석한다.
  - `2026-12-15T09:00:00+09:00`처럼 시간대가 있으면 그대로 해석한다.
  - 다른 형식이면 「막힘: 시각 형식이 올바르지 않습니다.」
  - Vercel 서버는 UTC로 돌기 때문에 `new Date('2026-12-15T09:00')`을 그대로 쓰면 9시간 어긋난다(R-2.6-11).
- 표시: `Intl.DateTimeFormat('ko-KR', { timeZone: 'Asia/Seoul' })`로 한국 시각을 보인다.
- 시각 칸은 `<input type="datetime-local">`을 쓴다.
- 정답 공개 시각은 `ends_at + 5분`으로 계산한다(R-2.3-1).
- 응시 화면의 남은 시간은 서버가 준 `started_at`, 마감 시각, DB 현재 시각으로 계산해 보여 준다. 브라우저 시계가 틀려도 판정에는 영향이 없다.

### 4.2 섞기

- `qz_start_attempt`가 응시를 만들 때 DB 안에서 섞는다.
  - 문항 순서: 승인 문항을 `order by random()`으로 정렬해 `position` 1, 2, …을 매긴다.
  - 선택지 순서: 문항마다 `{1,2,3,4}`를 무작위로 섞어 `choice_order`에 저장한다.
- 화면에는 섞은 순서의 선택지 글만 보낸다. 원래 번호는 보내지 않는다. 그래서 응시자끼리 "3번이 답"처럼 번호를 주고받을 수 없다.
- 답을 고를 때 브라우저는 "화면의 몇 번째 선택지"만 보낸다. 원래 번호로 바꾸는 일은 DB 함수(`qz_save_response`)가 한다.

### 4.3 점수 계산과 지각 판정

- `qz_submit_attempt` 안에서 한 번에 처리한다.
  1. 본인 응시이고 미제출인지 확인한다(이미 냈으면 「막힘: 이미 냈음」).
  2. 답은 새로 받지 않는다. 응시 중 `qz_save_response`로 저장해 둔 `qz_responses`를 그대로 쓴다. 답하지 않은 문항은 행이 없으므로 틀린 것으로 센다.
  3. `submitted_at = now()`를 저장한다.
  4. `is_late = submitted_at > started_at + interval '5 minutes'`를 저장한다.
  5. `score`는 지각이면 0, 아니면 `qz_responses.choice = qz_questions.correct_choice`인 행 수로 저장한다.
- 종료 시각이 지나도 제한 시간 안이면 정상 제출이다(R-2.2-5 d). 함수는 `ends_at`을 보지 않고 `started_at + 5분`만 본다.
- 지각이어도 접수는 한다(R-2.2-5 c). 화면의 `result`는 「지각: 제한 시간이 지나 0점으로 처리했습니다.」로 보인다.
- 정상 제출이면 `result`는 「제출: 3점」처럼 보인다. 점수는 바로 보이지만, 문항별 맞고 틀림은 보이지 않는다(R-2.3-2).
- 풀이 시간은 생성 열 `elapsed_seconds`로 DB가 계산한다(R-2.2-6 c).

### 4.4 정답 숨기기

- `qz_questions`는 그 대회 출제자만 직접 읽는다(RLS).
- 응시자에게 문항을 주는 함수(`qz_get_attempt`)는 정답과 근거를 돌려주지 않는다.
- `qz_my_result`는 `now() >= ends_at + 5분`일 때만 정답 선택지 글을 넣는다. 그 전에는 화면에 `correct-choice` 요소를 만들지 않는다. 「정답」, 「오답」, 「맞음」, 「틀림」, ✓ 같은 글도 `my-answer-row` 안에 두지 않는다(R-2.6-8).
- 자료와 근거도 출제자만 읽는다(R-X-2). 근거 문장으로 정답을 짐작할 수 있기 때문이다.

### 4.5 승인 조건 검사

DB 트리거 T8과 서버의 `lib/rules.ts`가 같은 규칙을 검사한다. DB가 최종 판정이고, 서버 쪽은 빠른 안내를 위한 2차 검사다.

공백류는 `qz_ws_strip`(모두 지움), `qz_ws_trim`(앞뒤만 자름), 폭 없는 글자는 `qz_zw_strip`으로 다룬다(마이그레이션 `20261209151201`, 12/9 공격 시험 F1 뒤 바꿈. 전에는 스페이스만 자르는 `btrim`이었다).

1. 최상급 표현: `qz_zw_strip` 뒤 본문이나 선택지 4개 가운데 하나라도 `가장|최초|최고|제일|최대|최소`를 포함하면, `qz_ws_strip(criterion) <> ''`이어야 한다(R-2.5-3 a). 보통 공백은 지우지 않는다(「숙제 일부」가 「제일」로 잡히지 않게).
2. 근거 문장: `qz_ws_trim(evidence)`가 공백류만이 아니고, 글자(한글, 영문, 숫자)가 4자 이상이며, `strpos(source_text, qz_ws_trim(evidence)) > 0`이어야 한다(R-2.5-3 b).
3. 근거의 출처: `qz_ws_strip(evidence_source) <> ''`(R-2.5-3 c).
4. 선택지: 4개 모두 `qz_ws_strip` 뒤 비어 있지 않고, `qz_ws_strip` 뒤 서로 다르다(R-2.5-3 d).

- 승인할 때 자료가 바뀌었을 수도 있으므로, 검사는 저장할 때가 아니라 승인할 때 그 순간의 자료로 한다.
- 승인한 뒤 자료를 바꾸면 T6이 승인 문항의 근거 문장이 새 자료에 모두 그대로 있는지 본다. 없으면 거부하고, 서버의 `saveSource`도 같은 검사를 먼저 한다.
- 어긴 조건이 있으면 `result`에 「막힘: 근거 문장이 자료에 없습니다.」처럼 이유를 보인다.

### 4.6 AI 초안

- `actions/question.ts`의 `generateDrafts(contestId)`가 처리한다.
  1. 로그인, 그 대회 출제자, 시작 전인지 확인한다.
  2. 자료를 DB(`qz_contest_sources`)에서 읽는다. 자료가 비어 있으면 「실패: 자료가 비어 있습니다. 아래 칸에 문항을 직접 넣어 주세요.」
  3. `lib/ai.ts`가 오픈라우터를 서버에서 호출한다. 키는 서버 환경 변수에만 있다. 시간 제한은 30초 정도로 둔다.
  4. 응답은 JSON(문항마다 본문, 선택지 4개, 정답 번호, 판단 기준, 근거 문장, 근거의 출처)을 요구하고, 형식을 검증한다.
  5. 통과한 문항은 사용자 세션으로 `qz_questions`에 `origin = 'ai'`로 넣는다. T7 때문에 언제나 초안이다.
- 호출 실패, 시간 초과, 형식 오류이면 `result`에 「실패: AI 초안을 만들지 못했습니다. 아래 칸에 문항을 직접 넣어 주세요.」를 보이고 손으로 넣는 칸으로 안내한다(R-2.5-2 a).
- AI 초안도 승인할 때 4.5절 검사를 그대로 받는다.

### 4.7 화면 이탈 기록

- `AttemptRunner`가 응시 화면에서만 감지한다.
  - `visibilitychange`(숨겨짐)와 `window`의 `blur`를 들으며, "벗어난 상태" 표시가 없을 때만 1번 센다.
  - `focus`나 다시 보임이 오면 표시를 지운다. 탭을 옮길 때 두 이벤트가 함께 와도 1번만 센다.
- 브라우저는 "1번 벗어났다"는 신호만 보내고 횟수 값은 보내지 않는다. 응시자가 횟수를 직접 고칠 길은 없다. 줄이거나 임의 값으로 바꾸는 요청은 권한(RLS, GRANT)과 T10에서 막힌다(PRD R-X-5).
- 제출한 뒤의 신호는 함수가 거부하고, 화면은 조용히 무시한다. 제한 시간이 지나도 제출 전이면 기록한다(12/8 결정).
- 셀 때마다 `qz_record_leave`를 호출하고, 돌아온 값으로 「응시 화면을 N번 벗어났습니다. 이 횟수는 출제자에게 보입니다.」를 갱신한다(R-2.2-8 f).
- 막지 않고 기록만 하며, 점수 계산에는 쓰지 않는다(R-2.2-8 b, c).

### 4.8 응시 이어 풀기

- S5의 응시 단추는 서버가 정한다.
  - 응시가 없으면 `start-attempt` 단추를 보인다.
  - 미제출 응시가 있으면 표지 없는 「이어 풀기」 링크를 보인다(R-2.6-6).
  - 제출했으면 단추 없이 내 답안(S5-e)을 보인다.
- S6을 열면 서버가 `qz_get_attempt`로 같은 응시의 같은 문항 순서, 선택지 순서, 이미 고른 답을 받아 그린다. 새로 고침해도, 다른 기기로 들어와도 그대로 이어진다(R-2.2-4 c, R-X-4 a).
- 제한 시간이 지난 뒤에 다시 들어와도(제출 전이면) 문항과 선택지를 그대로 보이고, 답을 고르고 제출할 수 있다(공고 보완 12/4, 2.2절 5번).

### 4.8.1 응시 화면 구성(공고 보완 12/4, 2.6.6항)

- 그 응시의 문항 전체를 한 화면에 보인다. 문항을 1개씩 나눠 「다음」 단추로 넘기지 않는다.
- 문항마다 `attempt-question` 요소 1개를 보이는 순서대로 두고, 그 문항의 `answer-choice` 4개를 그 `attempt-question` 요소 **안에** 둔다.
- `submit-answers`는 문항 목록 아래에 1개 둔다.

### 4.9 답 고르기(고를 때마다 저장)

- `answer-choice`를 누를 때마다 Server Action이 `qz_save_response(attempt_id, question_id, 화면 위치)`를 호출한다. 같은 문항을 다시 고르면 덮어쓴다.
- 저장이 성공하면 그 선택지를 고른 상태로 표시한다. 실패하면 이전 선택으로 되돌리고 `result`에 이유를 보인다.
- 막는 경우
  - 제출한 뒤: 「막힘: 이미 냈음」(함수 검사 + T13)
  - 남의 응시, 그 응시에 없는 문항, 1~4가 아닌 위치: 「막힘」(함수 검사, FK, CHECK)
- 제한 시간이 지나도 제출 전이면 선택지를 누를 수 있고 저장된다. 화면은 선택지를 끄지 않고, `result`가 아닌 곳에 「제한 시간이 지났습니다. 지금 내면 지각(0점)으로 처리됩니다.」를 보인다(공고 보완 12/4, 2.2절 5번).
- 제한 시간이 지나도 `submit-answers`는 누를 수 있다. 그때까지 저장된 답으로 지각 접수한다(R-2.2-5 c). 제한 시간 뒤에 저장한 답은 그보다 늦게 제출되므로 언제나 지각(0점)이라 점수를 올릴 길이 없다.
- 순서 보장: 답을 누르자마자 제출을 누르면, 마지막 답 저장이 끝나기 전에 제출이 처리될 수 있다. `AttemptRunner`는 저장 요청을 차례로 줄 세우고, 제출은 남은 저장이 모두 끝난 뒤에 보낸다. 채점 프로그램처럼 빠르게 누르는 경우도 이것으로 지킨다.

### 4.10 로그인과 역할

- 이메일 로그인: Server Action이 `signInWithPassword`를 호출한다. 실패하면 「막힘: 이메일이나 비밀번호가 맞지 않습니다.」
- 깃허브 로그인: Server Action이 `signInWithOAuth({ provider: 'github', redirectTo: '<배포 주소>/auth/callback' })`로 받은 주소로 이동한다. `/auth/callback`이 코드를 세션으로 바꾼 뒤 `/`로 보낸다(R-2.6-3).
  - 배포 주소는 요청 헤더의 origin으로 정한다.
  - Supabase Auth의 Site URL과 Redirect URLs에 배포 주소와 `http://localhost:3000`을 등록한다.
- 역할: 로그인한 사용자의 `role`이 NULL이면, 대회 개최와 응시 관련 화면 대신 S3로 안내한다. S3의 Server Action은 `role`이 NULL인지 확인하고, `setter`나 `player`와 표시 이름을 저장한다.
- 이메일 가입(PRD R-X-9)
  - 앱에는 이메일 가입 화면과 가입 Server Action을 두지 않는다.
  - Supabase Auth의 "이메일 확인(Confirm email)"을 켜 둔다. 누가 API로 이메일 가입을 해도 메일을 확인하기 전에는 로그인할 수 없다.
  - 깃허브 가입은 그대로 허용한다.
- 채점용 계정 5개: Supabase 대시보드에서 "자동 확인(Auto Confirm User)"을 켜고 만든다. 그래서 이메일 확인이 켜져 있어도 확인 메일 없이 바로 로그인된다(공고 4.2-1). 그 뒤 SQL로 `display_name`과 `role`을 한 번 넣는다(NULL → 값이므로 T2를 통과한다).

### 4.11 「막힘」 안내

- Server Action은 성공, 실패를 `{ kind: '제출' | '지각' | '막힘' | '실패', message }`로 돌려준다.
- `Result` 컴포넌트가 `data-testid="result"` 상자에 「막힘: 이미 냈음」처럼 보인다.
- 2차 검사에서 걸리면 DB를 부르지 않고 바로 「막힘」을 돌려준다. DB에서 걸리면 오류 코드를 같은 문구로 바꾼다.

## 5. 규칙별로 막는 곳 대응표

- "RLS": 3.2절 정책. "DB": 제약(CHECK, UNIQUE, FK), 트리거(T1~T14), DB 함수(3.3절). "서버": Server Action의 2차 검사와 처리. "화면": 표시와 표지.
- "—"는 그 층에서 하는 일이 없다는 뜻이다.

### 5.1 역할 [공고 2.1]

| 규칙 | RLS | DB | 서버 | 화면 |
|---|---|---|---|---|
| R-2.1-1 역할 세 가지 | 외부인은 `qz_contests` 읽기와 `qz_leaderboard`만 | 함수마다 `auth.uid()` 확인 | 페이지마다 사용자 판별 | 역할별 영역만 그림 |
| R-2.1-2 역할 한 번만, NULL이면 개최, 응시 불가 | `role` 고치기는 NULL일 때만, 개최 정책에 `role='setter'` | T1(NULL로 생성), T2, T3, `qz_start_attempt`의 `role` 확인 | S3 저장 전 NULL 확인 | NULL이면 S3 안내 |
| R-2.1-3 결정 방법 | — | 채점용 계정은 SQL로 | S3(깃허브 사용자) | S3 화면 |
| R-2.1-4 `qz_profiles.role` 저장 | — | 열과 CHECK | — | — |
| R-2.1-5 자기 대회 응시 불가 | — | `qz_start_attempt`가 `setter_id` 비교 | 같은 확인 | 자기 대회에는 응시 단추 없음 |

### 5.2 대회와 응시 [공고 2.2]

| 규칙 | RLS | DB | 서버 | 화면 |
|---|---|---|---|---|
| R-2.2-1 출제자만 개최, 자기 대회만 문항 등록, 수정 | `qz_contests` 쓰기 `role='setter'`, `qz_questions` 쓰기, 고치기는 본인 대회 | T4 역할 확인 | 역할, 소유자 확인 | 출제 영역은 그 대회 출제자에게만 |
| R-2.2-2 승인 문항만, 모두 초안으로 시작 | — | T7(`approved=false` 강제), `qz_start_attempt`가 승인 문항만 뽑음 | 저장 때 `approved`를 보내지 않음 | 초안 목록에 승인 단추 |
| R-2.2-3 a 시각을 대회 화면에 보임 | — | — | 한국 시각으로 바꿈 | S5-a |
| R-2.2-3 b 시작 시각은 지금 이후 | — | T4, T5 `starts_at > now()` | `parseKst` 뒤 비교 | — |
| R-2.2-3 c 길이 6분~24시간 | — | `qz_contests` CHECK | 같은 비교 | 안내 문구 |
| R-2.2-3 d 진행 중에만 응시 시작 | — | `qz_start_attempt` 시각 확인 | 같은 확인 | 진행 중일 때만 `start-attempt` |
| R-2.2-3 e 승인 문항 5~20개 | — | `qz_start_attempt` 개수 확인 | 같은 확인 | 개수 밖이면 단추 끔과 안내 |
| R-2.2-3 f 시작 뒤 수정, 추가, 삭제, 승인, 승인 취소 금지 | 고치기, 지우기 정책에 "시작 전" | T5, T6, T7, T8, T9 | 시작 여부 확인 | 시작 뒤 출제 영역 숨김 |
| R-2.2-4 a 재응시 금지 | `qz_attempts` 직접 쓰기 없음 | UNIQUE(`contest_id`,`player_id`), T11 | — | 응시가 있으면 `start-attempt` 없음 |
| R-2.2-4 b 제출 답안 수정 금지 | `qz_responses` 직접 쓰기, 고치기 없음 | `qz_save_response`의 미제출 확인, T10, T13, T14, `qz_submit_attempt`의 미제출 확인 | 같은 확인 | 제출 뒤 응시 화면은 결과만 |
| R-2.2-4 c 새로 고침해도 같은 응시 | — | `qz_start_attempt`가 기존 응시 반환, `qz_attempt_items` 고정, `qz_get_attempt`가 고른 답도 반환 | 기존 응시로 이동 | 「이어 풀기」 링크, 고른 답 표시 |
| R-2.2-5 a 제한 시간 5분 | — | `qz_submit_attempt`가 `started_at + 5분`과 비교 | — | 남은 시간 표시 |
| R-2.2-5 b 지각은 0점 | — | 함수가 `score=0`, CHECK(`is_late`이면 0점) | — | — |
| R-2.2-5 c 지각도 접수하고 「지각」 표시 | — | 함수가 접수하고 `is_late=true` | 「지각」 문구 | `result` |
| R-2.2-5 d 종료 뒤에도 제한 시간 안이면 제출 | — | 함수가 `ends_at`을 보지 않음 | 같음 | — |
| R-2.2-5 e 서버 시각 기준 | — | `now()`, `started_at` 기본값 | 브라우저 시각을 받지 않음 | 서버 시각 기준 남은 시간 |
| R-2.2-6 a, b 점수는 맞힌 수, 동점은 짧은 시간 우선 | — | `qz_submit_attempt` 채점, `qz_leaderboard` 정렬 | — | — |
| R-2.2-6 c 풀이 시간 초, 버림 | — | 생성 열 `elapsed_seconds` | — | — |
| R-2.2-7 문항, 선택지 섞기 | `qz_attempt_items` 직접 접근 없음 | `qz_start_attempt`가 섞어 저장, T12 | — | 받은 순서대로 그림 |
| R-2.2-8 a 이탈 횟수 기록 | `qz_attempts` 직접 고치기 없음 | `qz_record_leave`, T10(정확히 +1만) | 횟수 값을 받지 않음 | 이탈 감지(4.7절) |
| R-2.2-8 b, c 막지 않음, 점수 무관 | — | 채점에 쓰지 않음 | — | 막는 코드 없음 |
| R-2.2-8 d 출제자가 응시마다 횟수 봄 | — | `qz_contest_attempts`(소유자 확인) | 소유자만 호출 | S5-c `leave-count` |
| R-2.2-8 f 응시자에게 자기 횟수 보임 | — | `qz_get_attempt`, `qz_record_leave` 반환 | — | S6 안내 문구 |

### 5.3 정답 공개와 볼 수 있는 범위 [공고 2.3]

| 규칙 | RLS | DB | 서버 | 화면 |
|---|---|---|---|---|
| R-2.3-1 공개 전 정답은 출제자만 | `qz_questions` 읽기는 본인 대회 출제자만 | 함수들이 공개 전 정답을 반환하지 않음 | 공개 시각 확인 | 공개 전 `correct-choice` 없음 |
| R-2.3-2 제출 뒤 점수 바로, 맞고 틀림은 공개 뒤 | — | `qz_my_result`의 시각 분기 | — | S5-e, `my-answer-row`에 정오 글 없음 |
| R-2.3-3 자기 답안만, 남의 점수는 순위표로만 | `qz_responses` 직접 읽기 없음, `qz_attempts` 읽기는 본인 행(출제자는 자기 대회 응시 행) | `qz_my_result`는 본인 응시만 | — | 남의 답안을 그리는 화면 없음 |
| R-2.3-4 a 정상 제출만 순위표에 | — | `qz_leaderboard`가 `submitted_at` 있고 `is_late=false`만 | — | — |
| R-2.3-4 b, c 네 항목만, 이메일 없음 | — | 함수가 네 항목만 반환, `qz_profiles`에 이메일 없음 | — | `rank`, `name`, `score`, `elapsed` |
| R-2.3-4 d, e 같은 순위, 건너뛰기 | — | `rank()` | — | 숫자만 표시 |
| R-2.3-4 f 외부인도 순위표 | — | `qz_leaderboard` 실행 권한 `anon` | 로그인 없이 호출 | S5-f 누구에게나 |
| R-2.3-5 답안, 점수, 역할 변경 금지 | 해당 열 고치기 정책 없음 | T2, T3, T10, T11, T13(제출 뒤 답 저장 거부), T14 | — | 고치는 단추 없음 |

### 5.4 금지 동작 표시 [공고 2.4]

| 규칙 | RLS | DB | 서버 | 화면 |
|---|---|---|---|---|
| R-2.4-1 숨김, 끔, 「막힘」 | — | — | 오류를 「막힘: …」으로 변환 | 단추 숨김이나 끔, `result` |
| R-2.4-2 서버나 DB가 막음 | 3.2절 전체 | 2.3절, 3.3절 전체 | 4장 전체 | — |

### 5.5 AI 문항 초안 [공고 2.5]

| 규칙 | RLS | DB | 서버 | 화면 |
|---|---|---|---|---|
| R-2.5-1 자료로 AI 초안 | `qz_contest_sources` 본인 대회만 | — | `generateDrafts`(4.6절) | `source-text`, `source-save`, `ai-draft` |
| R-2.5-2 손으로 넣는 칸, 실패 안내 | `qz_questions` 쓰기 본인 대회 | T7 | 실패하면 「실패」 | 문항 넣기 양식 |
| R-2.5-3 a~d 승인 조건 4가지 | — | T8 검사 | `lib/rules.ts` 2차 검사 | 어기면 「막힘: 이유」 |
| R-2.5-4 기준, 근거, 출처, 자료 저장 | — | `qz_questions` 3개 열, `qz_contest_sources` | — | — |
| R-2.5-5 품질은 채점 안 함 | — | — | — | — |

### 5.6 채점용 표지 [공고 2.6]

| 규칙 | RLS | DB | 서버 | 화면 |
|---|---|---|---|---|
| R-2.6-1 표지 철자 | — | — | — | PRD 5장 표대로 붙임, 공고 2.6.11 점검 코드로 확인 |
| R-2.6-2 위치 | — | — | — | 1.1절 경로 |
| R-2.6-3 깃허브 로그인 복귀 | — | Supabase Redirect URLs | `/auth/callback` | `login-github` |
| R-2.6-4 저장하면 초안, AI 실패 「실패」 | — | T7 | 4.6절 | `question-save`, `ai-draft` |
| R-2.6-5 승인 단추는 미승인 초안에만 | — | T8 | — | 승인한 문항에는 승인 취소 단추(표지 없음) |
| R-2.6-6 `start-attempt`는 새 응시만 | — | — | 4.8절 | 이어 풀기 링크는 표지 없음 |
| R-2.6-7 `result` 첫 낱말 | — | — | `lib/result.ts` | `Result` 컴포넌트 |
| R-2.6-8 공개 전 정오 글 없음 | — | `qz_my_result` | — | `MyAnswers` |
| R-2.6-9 숫자만 | — | 정수로 반환 | — | 단위 글자를 표지 요소 밖에 둠 |
| R-2.6-10 `build-sha`, `submitter` | — | — | 환경 변수 읽기 | `Footer`(「1927 김소희」) |
| R-2.6-11 한국 시각 해석 | — | `timestamptz` 저장 | `parseKst` | `datetime-local` 칸 |
| R-2.6-12 양식 1개로 저장 뒤 승인 | — | — | — | 기준, 근거, 출처 칸을 문항 양식 안에 둠 |
| R-2.6-13 (권장) 표지 점검 코드 실행 | — | — | — | 배포 뒤 화면마다 실행(TEST-PLAN에 넣음) |

### 5.7 앱 구조 [공고 2.7]

| 규칙 | 막는 곳과 방법 |
|---|---|
| R-2.7-1 Next.js, Vercel | 1장 구조, `main` 브랜치 Production 배포 |
| R-2.7-2 접근 제한 방식 | "2가지 방식을 함께 씀": RLS(강의 8장 방식) + 서버 검사(강의 7장 방식). PRD 7.2절과 같고, README에도 이 문구로 적음 |
| R-2.7-3 키를 브라우저로 보내지 않음 | 6장. 오픈라우터 키는 `NEXT_PUBLIC_`를 붙이지 않음, secret 키와 DB 비밀번호는 앱에 두지 않음 |
| R-2.7-4 깃허브 + 이메일 로그인 | 4.10절 |
| R-2.7-5 `db/schema.sql` | 마감 전에 Supabase MCP로 테이블, 제약, 정책, 함수, 트리거를 내보내 커밋 |
| R-2.7-6 `qz_` 접두사 | 2.1절 모든 테이블. 함수 이름도 `qz_`로 시작 |
| R-2.7-7 구조 변경은 README에 | 7장 내용을 README에 옮김 |
| R-2.7-8 필수 테이블과 열 | 2.1절 굵은 열 |

### 5.8 추가 규칙 [PRD 4.8]

| 규칙 | RLS | DB | 서버 | 화면 |
|---|---|---|---|---|
| R-X-1 시작 전 문항 숨김, 초안은 출제자만 | `qz_questions` 읽기는 출제자만 | `qz_get_attempt`는 자기 응시의 문항만 | — | — |
| R-X-2 자료, 기준, 근거는 출제자만 | `qz_contest_sources`, `qz_questions` 읽기는 출제자만 | 함수가 근거를 반환하지 않음 | — | — |
| R-X-3 `started_at`, `submitted_at`, `score`, 지각은 DB가 정함 | 직접 쓰기, 고치기 없음 | 3.4절(기본값 `now()`, `qz_submit_attempt` 계산, 생성 열, T10) | 브라우저 값 받지 않음, 함수에 넘기지 않음 | — |
| R-X-4 a 답을 고를 때마다 저장, 다시 들어와도 이어짐 | — | `qz_save_response`, `qz_get_attempt`가 고른 답 반환 | 고를 때마다 저장 호출 | 저장 순서 보장(4.9절) |
| R-X-4 b 본인, 그 응시의 문항, 1~4 | 직접 쓰기 없음 | 함수의 본인 확인, FK → `qz_attempt_items`, CHECK 1~4 | 형식 확인 | — |
| R-X-4 c 제출 뒤 답 고치기 금지 | 직접 고치기 없음 | 함수의 미제출 확인, T13 | 같은 확인 | 제출 뒤 선택지 없음 |
| R-X-4 d 제한 시간 뒤에도 제출 전이면 답 저장과 제출 가능, 제출은 지각(0점) 접수 | 직접 쓰기 없음 | `qz_save_response`, T13은 미제출만 확인, `qz_submit_attempt`가 `started_at + 5분`으로 지각 판정 | 같은 확인 | 마감 뒤에도 선택지와 제출 단추 그대로, 지각 안내 |
| R-X-5 이탈 횟수는 제출 전인 본인 응시에 1씩만 | 직접 고치기 없음(RLS, GRANT) | `qz_record_leave`(본인, 미제출), T10(정확히 +1만) | 횟수 값을 받지 않음 | — |
| R-X-6 섞은 순서 고정 | 직접 접근 없음 | `qz_attempt_items`, T12 | — | — |
| R-X-7 이메일 노출 없음 | — | `qz_profiles`에 이메일 없음 | 이메일을 읽지 않음 | — |
| R-X-8 쓰기마다 서버 재확인 | — | — | 모든 Server Action | — |
| R-X-9 이메일 가입으로 아무나 로그인 막기 | — | Supabase Auth "이메일 확인" 켬, 채점용 계정은 자동 확인 | 가입 Server Action 없음 | 가입 화면 없음 |

## 6. 환경 변수

| 이름 | 브라우저에 나가도 되나 | 어디에 두나 | 설명 |
|---|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | 됨 | Vercel, `.env.local` | Supabase 프로젝트 주소 |
| `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | 됨 | Vercel, `.env.local` | publishable 키(옛 anon 키). RLS를 거치는 키 |
| `NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA` | 됨 | Vercel이 자동으로 넣음 | `build-sha`(앞 7자리). Vercel의 "시스템 환경 변수 자동 노출"이 켜져 있어야 함. 로컬에서는 없으므로 `local`로 표시 |
| `OPENROUTER_API_KEY` | **안 됨** | Vercel(서버), `.env.local` | AI 초안. `NEXT_PUBLIC_`를 붙이지 않음 |
| `OPENROUTER_MODEL` | 안 됨(비밀은 아니지만 서버에서만 씀) | Vercel(서버), `.env.local` | 쓸 모델 이름 |

- 두지 않는 것
  - Supabase secret 키(옛 service_role 키): 앱이 쓰지 않으므로 Vercel에도 `.env.local`에도 두지 않는다. 꼭 필요한 관리 작업은 Supabase 대시보드나 MCP로 한다.
  - DB 비밀번호: 앱이 쓰지 않는다.
  - 깃허브 OAuth 앱의 Client Secret: Supabase 대시보드의 깃허브 공급자 설정에만 넣는다.
- `.env.local`은 `.gitignore`에 넣어 커밋하지 않는다. 키를 코드나 커밋에 적으면 5점 감점이다(공고 3.2-3).
- 확인 방법: 빌드 뒤 `.next/static`에서 `OPENROUTER`를 검색해 결과가 없어야 한다(TEST-PLAN에 넣는다).

## 7. README에 적을 구조 변경

공고 2.7.2항에 따라 아래를 `README.md`에 적는다.

- 추가 테이블
  - `qz_contest_sources`: 대회 자료
  - `qz_attempt_items`: 응시마다 문항 순서와 선택지 순서
- 추가 열
  - `qz_profiles.created_at`
  - `qz_contests.created_at`
  - `qz_questions`의 `criterion`, `evidence`, `evidence_source`, `origin`, `created_at`
  - `qz_attempts`의 `is_late`, `leave_count`, `elapsed_seconds`
- 바꾸지 않은 것: 2.7.3항의 모든 테이블과 열은 이름과 위치 그대로다. `qz_profiles.role`은 NULL을 허용한다(역할을 정하기 전 상태).

## 8. 검토 결과(1차 검토 반영)

1. 이메일 가입: 가입 화면을 두지 않고 Supabase의 "이메일 확인"을 켠다. 채점용 계정은 "자동 확인"으로 만든다(4.10절, PRD R-X-9).
2. 접근 제한 방식: "2가지 방식을 함께 씀"(RLS + 서버 검사)으로 PRD와 이 문서를 통일했다(PRD R-2.7-2, 7.2절).
3. `[설계 결정]` 대회가 시작하면 대회 행 전체(이름 포함)를 고칠 수 없다. 지금대로 둔다.
4. `[설계 결정]` 승인된 문항은 내용을 고칠 수 없고, 승인 취소 뒤 고친다. 지금대로 둔다.
5. 응시 중 답은 고를 때마다 `qz_responses`에 저장한다. 새로 고침이나 다른 기기로 다시 들어와도 고른 답과 순서가 이어진다. 제출 뒤와 제한 시간 뒤에는 저장을 막고, 제한 시간 뒤에는 제출만 지각으로 접수한다(4.8절, 4.9절, PRD R-X-4). 이 때문에 DB 함수가 8개에서 9개(`qz_save_response` 추가)로 늘었다.
6. `[설계 결정]` 출제자도 응시자의 답안을 읽지 못한다. 지금대로 둔다.
7. `[설계 결정]` `qz_profiles`와 `qz_attempts`는 트리거로 지우기를 막는다(T3, T11). 그 결과 `auth.users`의 사용자도 지울 수 없다. 지금대로 둔다.

추가 반영
- A. 이탈 횟수는 진행 중인 본인 응시에 1씩 올리는 `qz_record_leave`로만 바뀐다. 줄이기, 임의 값은 권한과 T10이 막는다(4.7절, PRD R-X-5).
- B. DB 함수 9개의 검사 내용을 표로 적고, `search_path` 고정을 명시했다(3.3절).
- C. `started_at`, `submitted_at`, `score`, 지각 여부는 DB 시각과 DB 계산으로만 정해진다(0장 5번, 3.4절, PRD R-X-3).
