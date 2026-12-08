<!-- 2026-12-02 22:07 KST -->

# 구현 계획: 공정한 온라인 퀴즈 대회 웹 앱

- 근거 문서: `docs/PRD.md`, `docs/DESIGN.md`(커밋 `967c85e`), 공고 `docs/기말 과제 공고 261126.md`
- 규칙 ID(R-…), 화면 ID(S…), 트리거 ID(T…)는 PRD와 DESIGN의 것을 그대로 쓴다.
- 시험 계획은 `docs/TEST-PLAN.md`에 따로 쓴다. 이 문서의 "직접 확인"은 단계를 마칠 때 하는 최소 확인이다.

---

## 0. 일정과 공통 절차

### 0.1 일정(안)

마감은 12/14(월) 23:59다. 강의 8장 수업(A반 12/10, B반 12/11) 전에 8.4~8.5절을 미리 공부해 단계 2~3에 쓴다(공고 1.2).

| 날짜 | 단계 |
|---|---|
| 12/3(목) | 0, 1 |
| 12/4(금) | 2 |
| 12/5(토) | 3 |
| 12/6(일) | 4, 5 |
| 12/7(월) | 6 |
| 12/8(화) | 7, 8 |
| 12/9(수) | 9, 10 |
| 12/10(목) | 11, 12 |
| 12/11(금) | 13, 14 |
| 12/12(토) | 15, 전체 시험(TEST-PLAN), 허점 보완 |
| 12/13(일) | 보고서 작성, 남은 문제 정리 |
| 12/14(월) | 마감 전 체크리스트(5장), `final` 태그, 제출 |

### 0.2 단계마다 하는 일(공통)

1. 시작할 때 PRD, DESIGN의 해당 절을 클로드에게 다시 알린다(공고 3.3-5 가.의 "알린 곳").
2. 만들고 나서 "직접 확인"을 **직접 실행**한다. 클로드의 "확인했다", "막았다" 보고만 믿지 않는다.
3. 리뷰어 서브에이전트(`.claude/agents/security-reviewer.md`)에게 그 단계의 점검 내용을 맡긴다. 시험 실행은 `test-runner` 서브에이전트나 `/attack` 명령어로 할 수 있다. 지적은 직접 실행해 맞는지 확인한 뒤 받아들일지 정한다(공고 3.3-5 주의).
4. 완료 기준을 모두 채우면 커밋한다. 커밋과 푸시는 사용자(김소희)가 한다.

### 0.3 클로드의 결과가 실제와 다를 때(증거 절차, 공고 1.2, 3.3-5)

1. **고치기 전에** 지금 상태를 커밋한다.
2. 클로드의 잘못된 보고가 보이는 대화 화면을 캡처하고, 세션 이름과 시각을 적어 둔다.
3. 실제와 다름이 드러난 결과를 저장한다. 고치기 전 상태임이 보여야 한다.
   - 터미널 출력: 같은 터미널의 `git log -1 --oneline` 출력과 함께 저장
   - 배포 앱 화면: 화면 아래 `build-sha`가 함께 보이게 캡처
   - 로컬 앱 화면, 콘솔: `git log -1 --oneline` 출력을 같은 화면이나 바로 앞뒤에 캡처
   - MCP 결과: 도구 호출과 결과가 보이는 대화 화면
4. 고친 뒤 커밋하고, 그 커밋 번호를 `docs/evidence.md`(사례 목록)에 적는다.

### 0.4 시험용 계정과 비밀번호 다루기

- **채점용 계정 5개**(공고 4.2-1)의 비밀번호는 저장소, 대화, `.env` 어디에도 적지 않는다. 계정은 사용자가 Supabase 대시보드에서 직접 만든다.
- 클로드가 Playwright MCP로 로그인 시험을 할 때는 **로컬 개발 서버(`http://localhost:3000`)에서 시험용 계정**을 쓴다.
  - 시험용 계정은 채점용과 다른 이메일로 만든다. 표시 이름은 실제 사람 이름이 아닌 「시험출제자A」 같은 이름을 쓴다(공고 3.2-4).
  - 시험용 계정의 이메일과 비밀번호는 `.env.local`(커밋하지 않음)에만 둔다.
- 배포 앱에서 로그인이 필요한 시험은, 사용자가 Playwright 브라우저 창에서 직접 로그인한 뒤 클로드가 이어서 진행한다. 깃허브 로그인도 같다.
- 외부인 시험(첫 화면, 대회 화면, 순위표, 꼬리말)은 배포 앱에서 클로드가 바로 해도 된다.

---

## 1. 구현 단계

### 단계 0. 작업 도구 준비

- 만들 파일
  - `CLAUDE.md`(프로젝트 지침: 공고 규칙 우선, 코드 생성 전 PRD, DESIGN 확인, 비밀값 금지, 한국어 규칙)
  - `.gitignore`(`node_modules`, `.next`, `.env*`(`.env.example` 제외), `.vercel`, 세션 내보내기 zip)
  - `.claude/agents/security-reviewer.md`(리뷰어 서브에이전트: 코드, SQL, RLS를 읽고 규칙 위반과 허점을 공격 요청 예시와 함께 지적, 고치지 않음)
  - `.claude/agents/test-runner.md`(시험 서브에이전트: TEST-PLAN 항목을 Playwright MCP, Supabase MCP로 실행하고 결과 원문 보고)
  - `.claude/skills/testid-check/SKILL.md`(스킬: 화면별 표지 점검 절차와 공고 2.6.11 코드 실행)
  - `.claude/skills/evidence/SKILL.md`(스킬: 보고서 증거 가, 나, 다를 남기는 절차)
  - `.claude/commands/attack.md`(커스텀 명령어: 지정한 규칙을 화면을 거치지 않고 직접 요청으로 어겨 보는 시험)
  - `docs/evidence.md`(0.3절 사례를 쌓는 목록, 처음엔 빈 표)
- 완료 기준
  - 위 파일이 있고, 클로드가 `/attack` 명령어, `testid-check`와 `evidence` 스킬, `security-reviewer`와 `test-runner` 에이전트를 인식한다.
  - 서브에이전트와 스킬에 각각 무엇을 맡기는지 `CLAUDE.md`에 한 줄씩 적혀 있다(공고 3.3-3).
- 직접 확인
  - 새 세션에서 `/attack`을 입력해 명령어가 뜨는지 본다.
  - `security-reviewer`와 `test-runner` 에이전트를 한 번씩 불러 응답이 오는지 본다.
  - `git check-ignore`로 `.env.local`은 무시되고 `.env.example`은 추적되는지 본다.
- 리뷰어 점검: 해당 없음(리뷰어 자신을 만드는 단계). 대신 사용자가 `security-reviewer.md`의 점검 관점이 PRD 4장 규칙을 빠짐없이 가리키는지 읽어 본다.

### 단계 1. Next.js 뼈대, Vercel 배포, 꼬리말

- 만들 파일
  - `create-next-app`이 만드는 기본 파일(TypeScript, App Router)
  - `app/layout.tsx`, `app/page.tsx`(빈 대회 목록 자리)
  - `components/Footer.tsx`(`build-sha`, `submitter`=「1927 김소희」)
  - `.gitignore`(`.env*.local`, `node_modules`, `.next` 포함 확인), `.env.example`(이름만, 값 없음)
- 완료 기준
  - GitHub 저장소와 Vercel이 연결되어 `main` 푸시마다 Production 배포가 된다.
  - Vercel의 "시스템 환경 변수 자동 노출"이 켜져 있다.
  - 로그인하지 않은 배포 첫 화면 아래에 커밋 번호 앞 7자리와 「1927 김소희」가 보인다.
- 직접 확인
  - Playwright MCP로 배포 주소를 열고, 화면의 `build-sha`가 `git log -1 --oneline`의 앞 7자리와 같은지 비교한다.
  - 배포 화면의 브라우저 콘솔에서 공고 2.6.11 점검 코드를 실행해 ①에 `build-sha`, `submitter`가 있는지 본다.
- 리뷰어 점검
  - `.gitignore`에 `.env*.local`이 있는가, `.env.example`에 실제 값이 없는가.
  - `build-sha`가 없을 때(로컬) 화면이 깨지지 않는가.
  - 표지 철자가 공고와 같은가.

### 단계 2. Supabase 테이블, 제약, 트리거

- 만들 파일
  - `db/migrations/001_tables.sql`(DESIGN 2.1절 7개 표, CHECK, UNIQUE, FK, 생성 열)
  - `db/migrations/002_triggers.sql`(DESIGN 2.3절 T1~T14)
- 완료 기준
  - Supabase MCP로 적용했고, 테이블 이름이 모두 `qz_`로 시작한다.
  - 2.7.3항 필수 열이 이름 그대로 있다.
  - 트리거 14개가 모두 만들어져 있다.
- 직접 확인(Supabase MCP, 트랜잭션 안에서 실행하고 `rollback`)
  - 시작 시각이 과거인 대회 넣기 → 오류(T4)
  - 길이 5분, 25시간인 대회 넣기 → 오류(CHECK)
  - 역할이 정해진 프로필의 `role` 바꾸기, NULL로 되돌리기 → 오류(T2). 프로필 지우기 → 오류(T3)
  - `approved = true`로 문항 넣기 → `false`로 저장됨(T7)
  - 승인 조건을 어긴 문항을 `approved = true`로 고치기 → 오류(T8, 조건 4가지 각각)
  - 시작한 대회의 문항 고치기, 지우기 → 오류(T5, T8, T9)
  - 제출한 응시의 `score` 고치기 → 오류(T10). `leave_count`를 줄이거나 2 올리기 → 오류(T10)
  - 제한 시간이 지난 응시에 답 넣기 → 오류(T13)
  - 모든 확인은 SQL 편집기 권한(postgres)으로도 막히는지 보는 것이다. 트리거가 secret 키와 SQL 편집기에도 걸린다는 DESIGN의 주장을 여기서 확인한다.
- 리뷰어 점검
  - 2.7.3항 열 이름, `qz_` 접두사.
  - 트리거가 시각을 DB의 `now()`로만 판단하는가.
  - T8의 승인 조건 4가지가 DESIGN 4.5절과 같은가(최상급 6개 낱말, 선택지까지 검사, `btrim`).
  - 트리거 함수의 `search_path` 고정.

### 단계 3. RLS, 권한, DB 함수

- 만들 파일
  - `db/migrations/003_rls.sql`(RLS 켜기, DESIGN 3.2절 정책, GRANT 회수)
  - `db/migrations/004_functions.sql`(DESIGN 3.3절 함수 9개)
- 완료 기준
  - 모든 `qz_` 테이블에 RLS가 켜져 있고, 정책이 DESIGN 3.2절 표와 같다.
  - 함수 9개가 `SECURITY DEFINER`, `set search_path = ''`이고, `EXECUTE`가 정해진 역할에만 있다.
- 직접 확인
  - Supabase MCP: 테이블마다 RLS 켜짐, 정책 목록, 테이블 권한(GRANT)을 조회해 캡처한다(공고 3.3-4의 "접근 설정 확인" 화면).
  - Supabase MCP(트랜잭션 + `rollback`): `set local role authenticated`와 `request.jwt.claims`로 사용자를 흉내 내 아래를 시험한다.
    - 응시자가 `qz_questions` 읽기 → 0행
    - 응시자가 `qz_attempts`를 직접 넣거나 고치기 → 거부
    - 남의 응시로 `qz_save_response`, `qz_record_leave`, `qz_submit_attempt` 호출 → 거부
    - 출제자가 자기 대회로 `qz_start_attempt` 호출 → 거부
    - `role`이 NULL인 사용자가 대회 넣기, `qz_start_attempt` 호출 → 거부
  - 터미널에서 publishable 키로 REST API를 직접 부른다(외부인 흉내). `qz_questions`, `qz_contest_sources`, `qz_profiles` 읽기 → 빈 결과. `qz_leaderboard` 호출 → 성공. 명령과 출력 원문을 저장한다.
  - 클로드에게 시켜 Supabase MCP로 정책 하나를 바꾸고(예: 지나치게 넓은 정책을 좁히기), 그 대화 화면을 캡처한다(공고 3.3-4 세 번째 화면).
- 리뷰어 점검
  - 정책에 `using (true)`처럼 지나치게 넓은 것이 없는가(`qz_contests` 읽기 제외).
  - `with check`가 빠진 INSERT, UPDATE 정책이 없는가.
  - 각 함수가 DESIGN 3.3.3절 검사 표의 검사를 모두 하는가.
  - 함수가 정답, 근거, 이메일을 돌려주지 않는가.
  - `anon`에게 열린 함수가 `qz_approved_count`, `qz_leaderboard` 두 개뿐인가.

### 단계 4. Supabase 연결, 채점용 이메일 로그인, 로그아웃

- 만들 파일
  - `lib/supabase/server.ts`, `lib/supabase/cookie-options.ts`, `proxy.ts`
  - `lib/auth.ts`(현재 사용자와 프로필)
  - `actions/auth.ts`(이메일 로그인, 로그아웃)
  - `components/LoginForm.tsx`(`login-email`, `login-password`, `login-submit`), 첫 화면 `app/page.tsx`에 둠
  - `components/Result.tsx`, `lib/result.ts`
  - 꼬리말에 `logout`
- 그 밖에 할 일
  - Supabase Auth의 "이메일 확인(Confirm email)"을 켠다(PRD R-X-9).
  - 사용자가 대시보드에서 채점용 계정 5개를 "자동 확인"으로 만들고, SQL로 `display_name`, `role`을 넣는다(DESIGN 4.10절).
  - 로컬 시험용 계정(0.4절)을 만든다.
  - Vercel과 `.env.local`에 `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`를 넣는다.
- 완료 기준
  - 로컬과 배포에서 이메일 로그인, 로그아웃이 된다.
  - 틀린 비밀번호면 `result`에 「막힘」이 나온다.
  - 채점용 계정 5개의 역할과 표시 이름이 공고 4.2-1 표와 같다.
- 직접 확인
  - Playwright MCP(로컬, 시험용 계정): 로그인 → 꼬리말에 `logout` → 로그아웃.
  - Supabase MCP: `qz_profiles`에서 채점용 5개 계정의 `display_name`, `role` 조회(이메일은 `auth.users`와 조인해 사용자 본인만 확인).
  - 사용자: 배포 앱에서 채점용 계정 하나로 직접 로그인해 본다.
  - API로 이메일 가입을 시도한 계정이 확인 메일 없이는 로그인되지 않는지 본다.
- 리뷰어 점검
  - secret 키를 쓰는 코드가 없는가.
  - 쿠키 세션이 서버에서만 다뤄지는가.
  - 로그인 실패 문구가 계정 존재 여부를 드러내지 않는가.

### 단계 5. 역할 선택(S3)

- 만들 파일: `actions/profile.ts`, `app/onboarding/page.tsx`
- 완료 기준
  - `role`이 NULL인 사용자는 S3로 안내되고, 역할과 표시 이름을 한 번만 정할 수 있다.
  - 정한 뒤 S3에 다시 들어가면 막힌다.
- 직접 확인
  - Playwright MCP(로컬): 역할이 NULL인 시험용 계정 → S3 → `player` 선택 → 다시 S3 접속 시 막힘.
  - 터미널: 그 사용자 세션으로 REST API에 `role = 'setter'` 수정 요청 → 거부. 출력 원문 저장.
- 리뷰어 점검
  - 서버 2차 검사와 RLS 양쪽에서 NULL일 때만 허용하는가.
  - 표시 이름 길이 제한, 빈 값 처리.

### 단계 6 전에 먼저 확인할 것: 표지 중복

- `next.config.ts`의 `cacheComponents`가 켜져 있으면, 링크로 화면을 옮겨도 이전 화면이 숨은 채 DOM에 남는다(Next.js 문서 「Navigation with Activity」). 그러면 같은 `data-testid`가 두 개 이상 잡혀 채점 프로그램이 엉뚱한 요소를 찾을 수 있다.
- 확인 방법: 단계 6에서 두 번째 화면을 만들자마자, 첫 화면에서 링크로 대회 화면에 간 뒤 콘솔에서 `document.querySelectorAll('[data-testid="contest-link"]').length`를 실행한다. 0이 아니면 첫 화면이 숨은 채 남은 것이다. 꼬리말의 표지(`build-sha` 등)는 모든 화면이 함께 쓰므로 이 확인에 쓰지 않는다.
- 남아 있으면 단계 6을 이어 가기 전에 막는 방법을 정한다(예: `cacheComponents` 끄기).

### 단계 6. 대회 개최와 대회 목록(S1, S4, S5-a)

- 만들 파일
  - `lib/time.ts`(`parseKst`, 한국 시각 표시)
  - `actions/contest.ts`
  - `app/contests/new/page.tsx`(`contest-title`, `contest-starts`, `contest-ends`, `contest-save`, `source-text`)
  - `app/page.tsx`(대회 목록, `contest-link`, `contest-new`)
  - `app/contests/[id]/page.tsx`, `components/contest/ContestInfo.tsx`
- 완료 기준
  - 출제자만 대회를 만들 수 있고, 대회 화면에 시작, 종료 시각이 한국 시각으로 보인다.
  - 과거 시작 시각, 6분 미만, 24시간 초과는 「막힘」.
  - 외부인도 첫 화면 목록에서 대회 화면으로 들어간다.
- 직접 확인
  - Playwright MCP: 시각 칸에 `2026-12-15T09:00`을 넣어 저장 → Supabase MCP로 `starts_at`이 `2026-12-15 00:00:00+00`인지 확인(R-2.6-11). 배포 앱(UTC 서버)에서도 한 번 확인한다.
  - Playwright MCP: 응시자 계정으로 `/contests/new` 접속, 저장 시도 → 막힘.
  - 터미널: 응시자 세션으로 REST API에 대회 INSERT → 거부.
- 리뷰어 점검
  - `parseKst`가 시간대 없는 값, `+09:00` 값, 잘못된 값을 모두 처리하는가.
  - `new Date(입력값)`을 그대로 쓰는 곳이 없는가.
  - 대회 화면이 외부인에게 자료나 문항을 보내지 않는가(HTML 소스 확인).

### 단계 7. 자료, 문항 넣기, 승인(S5-b)

- 만들 파일
  - `components/contest/SetterPanel.tsx`, `SourceForm.tsx`(`source-text`, `source-save`)
  - `components/contest/QuestionForm.tsx`(`question-body`, `question-choice-1`~`4`, `question-correct`, `question-criterion`, `question-evidence`, `question-evidence-source`, `question-save`)
  - `components/contest/DraftList.tsx`(`question-approve`, 표지 없는 승인 취소 단추)
  - `actions/question.ts`(저장, 수정, 삭제, 승인, 승인 취소), `lib/rules.ts`
- 완료 기준
  - 문항 저장 → 초안 → 승인이 된다. 승인한 문항에는 `question-approve`가 없다.
  - 승인 조건 4가지를 하나씩 어기면 각각 「막힘: 이유」가 나온다.
  - 시작한 대회에서는 출제 영역이 보이지 않고, 요청도 막힌다.
- 직접 확인
  - Playwright MCP: 공고 2.6.10의 채점 순서대로 양식 1개를 채워 저장 → 그 본문의 `question-approve` 클릭 → 승인됨.
  - Playwright MCP: 「가장」이 든 본문 + 빈 판단 기준, 자료에 없는 근거, 빈 출처, 같은 선택지 2개 → 각각 막힘.
  - 터미널: 출제자 세션으로 REST API에 조건을 어긴 문항의 `approved = true` 수정 → 거부(서버를 거치지 않아도 DB가 막는지).
  - 터미널: 다른 출제자 세션으로 남의 대회에 문항 INSERT → 거부.
  - 시작이 2~3분 뒤인 대회를 만들어, 시작 뒤 수정, 추가, 삭제, 승인, 승인 취소 → 모두 막힘.
- 리뷰어 점검
  - `lib/rules.ts`와 T8의 규칙이 같은가.
  - 승인 상태를 브라우저 값으로 정하는 곳이 없는가.
  - 출제 영역 데이터가 소유자가 아닌 사용자에게 전송되지 않는가.

### 단계 8. 응시 시작과 응시 화면, 답 저장(S5-d, S6)

- 만들 파일
  - `components/contest/AttemptButton.tsx`(`start-attempt`, 표지 없는 「이어 풀기」)
  - `app/contests/[id]/attempt/page.tsx`
  - `components/attempt/AttemptRunner.tsx`(`attempt-question`, `answer-choice`, 남은 시간, 저장 요청 줄 세우기)
  - `actions/attempt.ts`(응시 시작, 답 저장)
- 완료 기준
  - 진행 중이고 승인 문항이 5~20개인 대회에서만 응시가 시작된다.
  - 응시자마다 문항 순서와 선택지 순서가 다르다.
  - 답을 고를 때마다 저장되고, 새로 고침하거나 다른 브라우저로 들어와도 고른 답과 순서가 그대로다.
  - 두 번째 시작은 새 응시를 만들지 않는다.
- 직접 확인
  - Playwright MCP: 응시자 2명으로 같은 대회 응시 → 화면 순서 비교, Supabase MCP로 `qz_attempt_items` 비교.
  - Playwright MCP: 답 2개 고르기 → 새로 고침 → 고른 답 유지. 새 브라우저 문맥으로 로그인 → 유지.
  - Playwright MCP: 출제자로 자기 대회 → 응시 단추 없음. 터미널로 `qz_start_attempt` 직접 호출 → 거부.
  - 승인 문항 4개, 21개인 대회 → 응시 시작 막힘.
  - HTML과 네트워크 응답에 정답, 근거, 원래 선택지 번호가 없는지 브라우저 개발자 도구로 확인.
- 리뷰어 점검
  - 응시 화면 응답에 `correct_choice`가 섞여 나가지 않는가.
  - 답 저장 Server Action이 브라우저가 보낸 `attempt_id`를 믿고 남의 응시에 쓰지 않는가(DB 함수 본인 확인과 함께).
  - 저장 요청 줄 세우기가 실제로 순서를 지키는가.

### 단계 9. 제출과 지각

- 만들 파일: `actions/attempt.ts`(제출), `AttemptRunner.tsx`(`submit-answers`, `result`)
- 완료 기준
  - 제한 시간 안 제출 → 「제출」과 점수.
  - 5분 뒤 다시 들어와도 문항과 선택지가 보이고, 답 고르기가 저장되며, 제출 → 「지각」, 0점(공고 보완 12/4).
  - 제출 뒤 다시 제출, 답 고치기 → 「막힘」.
  - 종료 시각 직전에 시작한 응시는 종료 뒤에도 5분 안이면 정상 제출된다.
- 직접 확인
  - Playwright MCP: 답 고르자마자 제출(빠른 클릭) → 마지막 답까지 채점에 들어갔는지 Supabase MCP로 `qz_responses`, `score` 확인.
  - Playwright MCP: 5분 15초쯤 기다린 뒤 응시 화면에 다시 들어와 답 고르기 → 저장됨, 제출 → 「지각」. Supabase MCP로 `qz_responses`에 그 답이 있고 `is_late = true`, `score = 0`인지 확인.
  - 터미널: 제출한 응시에 `qz_save_response` 직접 호출 → 거부.
- 리뷰어 점검
  - 점수, 지각, 시각이 모두 DB 함수에서 정해지는가(DESIGN 3.4절).
  - 제출 함수가 `ends_at`이 아니라 `started_at + 5분`으로 지각을 판정하는가.

### 단계 10. 내 답안과 순위표(S5-e, S5-f)

- 만들 파일: `components/contest/MyAnswers.tsx`(`my-answers`, `my-score`, `my-answer-row`, `my-choice`, `correct-choice`), `components/contest/Leaderboard.tsx`(`leaderboard-row`, `rank`, `name`, `score`, `elapsed`)
- 완료 기준
  - 제출 뒤 점수가 바로 보이고, 공개 시각 전에는 `my-answer-row` 안에 정답이나 정오 글이 없다.
  - 공개 시각 뒤에는 `correct-choice`가 보인다.
  - 순위표는 정상 제출만, 숫자만, 이메일 없이 보이고, 동점은 같은 순위에 다음 순위를 건너뛴다.
  - 외부인도 순위표를 본다.
- 직접 확인
  - Playwright MCP(로그아웃 상태): 배포 앱 첫 화면 → `contest-link` → 순위표 보임.
  - Playwright MCP: 공개 전 `my-answer-row`의 글에 「정답」, 「오답」, 「맞음」, 「틀림」, ✓가 없는지 검사.
  - Supabase MCP(트랜잭션 + `rollback`): 점수와 풀이 시간이 같은 응시 2개 + 다음 1개를 넣고 `qz_leaderboard` → 1, 1, 3.
  - 지각, 미제출 응시가 순위표에 없는지 확인.
  - 순위표 화면 HTML에서 `@` 검색 → 이메일 없음.
- 리뷰어 점검
  - `rank`, `score`, `elapsed` 요소 안에 단위 글자가 없는가.
  - 정답 공개 판단이 브라우저 시각이 아니라 DB 함수에서 이루어지는가.
  - 남의 답안을 받을 수 있는 경로가 없는가.

### 단계 11. 화면 이탈 횟수(S6, S5-c)

- 만들 파일: `AttemptRunner.tsx`(이탈 감지, 안내 문구), `actions/attempt.ts`(이탈 기록), `components/contest/AttemptList.tsx`(`leave-count`)
- 완료 기준
  - 탭이나 창을 옮기면 1번씩 늘고, 응시자에게 「응시 화면을 N번 벗어났습니다. 이 횟수는 출제자에게 보입니다.」가 보인다.
  - 그 대회 출제자의 응시 목록에 응시마다 `leave-count`가 보인다.
  - 점수에는 영향이 없다.
- 직접 확인
  - Playwright MCP: 응시 중 새 탭 열고 돌아오기 2번 → 안내 2번, Supabase MCP로 `leave_count = 2`.
  - 터미널: 응시자 세션으로 `leave_count = 0` 직접 수정 → 거부. 제출 뒤 `qz_record_leave` → 거부.
  - Playwright MCP: 다른 출제자, 응시자로 그 대회 화면 → 응시 목록이 안 보이고 HTML에도 없음.
- 리뷰어 점검
  - 탭 전환 한 번에 두 번 세지 않는가(`blur`와 `visibilitychange`).
  - 브라우저가 횟수 값을 보내는 경로가 없는가.

### 단계 12. AI 초안

- 만들 파일: `lib/ai.ts`, `actions/question.ts`(`generateDrafts`), `SourceForm.tsx`(`ai-draft`)
- 그 밖에 할 일: Vercel(서버)과 `.env.local`에 `OPENROUTER_API_KEY`, `OPENROUTER_MODEL`을 넣는다. `NEXT_PUBLIC_`를 붙이지 않는다.
- 완료 기준
  - 자료로 초안이 생기고, 모두 미승인 상태다.
  - 실패하면 `result`에 「실패」와 손으로 넣는 칸 안내가 나온다.
- 직접 확인
  - Playwright MCP: 자료 붙여 넣기 → `ai-draft` → 초안 생성, Supabase MCP로 `origin = 'ai'`, `approved = false`.
  - 로컬에서 키를 일부러 틀리게 바꿔 `ai-draft` → 「실패」 안내(키는 시험 뒤 되돌림).
  - 터미널: `npm run build` 뒤 `.next/static`에서 `OPENROUTER`와 키 앞부분을 검색 → 없음. 출력 원문 저장.
- 리뷰어 점검
  - 키가 브라우저 번들, 로그, 오류 문구에 나가지 않는가.
  - AI 응답 형식 검증, 시간 제한, 실패 처리(강의 6장).
  - 소유자가 아닌 사용자, 시작한 대회에서 AI 초안이 막히는가.

### 단계 13. 깃허브 로그인

- 만들 파일: `actions/auth.ts`(깃허브 로그인 시작), `app/auth/callback/route.ts`, `components/LoginForm.tsx`(`login-github`)
- 그 밖에 할 일
  - 깃허브에서 OAuth 앱을 만들고, 콜백 주소를 Supabase의 콜백 주소로 둔다.
  - Supabase Auth의 깃허브 공급자를 켜고 Client ID, Secret을 넣는다(앱 환경 변수에는 넣지 않음).
  - Supabase Auth의 Site URL과 Redirect URLs에 배포 주소와 `http://localhost:3000`을 넣는다.
  - 이 과정을 캡처해 둔다(공고 3.3-7).
- 완료 기준
  - `login-github` → 깃허브 인증 화면 → 배포 주소로 복귀.
  - 처음 로그인한 깃허브 사용자는 S3에서 역할을 고른다.
- 직접 확인
  - Playwright MCP: 배포 앱에서 `login-github` 클릭 → 주소가 `github.com/login/oauth/authorize`로 바뀌는지 확인.
  - 사용자: 직접 깃허브로 로그인 → 배포 주소로 돌아와 앱을 쓰는 화면 캡처(공고 3.3-7).
- 리뷰어 점검
  - 복귀 주소를 요청 값으로 정할 때 다른 사이트로 보내는 길(열린 리디렉션)이 없는가.
  - 콜백 실패 시 안내.

### 단계 14. `db/schema.sql` 내보내기와 README

- 만들 파일
  - `db/schema.sql`(Supabase MCP로 현재 테이블, 제약, 정책, 함수, 트리거, 권한을 SQL로 내보냄)
  - `README.md`(앱 주소, 역할마다 3줄 안팎의 쓰는 법, 접근 제한 방식 "2가지 방식을 함께 씀", DESIGN 7장의 구조 변경, 단계별 문서 경로)
- 완료 기준
  - `db/schema.sql`이 실제 DB와 같다(마이그레이션 파일과 다른 곳이 있으면 실제 DB 기준).
  - README에 공고 4.2-2의 항목이 모두 있다.
- 직접 확인
  - Supabase MCP로 정책, 트리거, 함수 목록을 다시 조회해 `db/schema.sql`과 개수를 비교한다.
- 리뷰어 점검
  - `db/schema.sql`과 README에 비밀값, 실제 사람 이름이 없는가.
  - README의 구조 변경 목록이 DESIGN 7장, 실제 DB와 같은가.

### 단계 15. 전체 점검과 허점 보완

- 할 일
  - `docs/TEST-PLAN.md`의 시험을 배포 앱에서 모두 실행한다.
  - 화면마다 공고 2.6.11 표지 점검 코드를 실행한다(`testid-check` 스킬).
  - 3장 허점 공격 시험을 `/attack` 명령어로 실행한다.
  - 규칙을 어기는 요청을 스스로 생각해 시험한다(공고 1.2). 찾은 허점은 0.3절 절차로 기록하고 고친다.
- 완료 기준: TEST-PLAN의 모든 항목 통과, 실패 항목은 원인과 함께 보고서의 "해결하지 못한 문제"에 적음.
- 리뷰어 점검: 저장소 전체를 대상으로 PRD 4장 규칙 ID마다 막는 곳이 실제 코드와 DB에 있는지(DESIGN 5장 대응표 기준).

---

## 2. 단계와 규칙 대응

| 단계 | 주로 다루는 규칙 |
|---|---|
| 1 | R-2.6-10, R-2.7-1 |
| 2 | R-2.1-2, R-2.2-2, R-2.2-3 b, c, f, R-2.2-4, R-2.3-5, R-2.5-3, R-2.7-6, R-2.7-8, R-X-3~6 |
| 3 | R-2.7-2, R-2.1-1, R-2.1-5, R-2.2-3 d, e, R-2.3-1, R-2.3-3, R-2.3-4, R-2.4-2, R-X-1, R-X-2, R-X-7 |
| 4 | R-2.7-3, R-2.7-4, R-X-8, R-X-9, R-2.6-7 |
| 5 | R-2.1-2, R-2.1-3, R-2.1-4 |
| 6 | R-2.2-1, R-2.2-3 a~c, R-2.6-2, R-2.6-11 |
| 7 | R-2.2-1~3, R-2.5-2~4, R-2.6-4, R-2.6-5, R-2.6-12, R-2.4-1 |
| 8 | R-2.2-3 d, e, R-2.2-4, R-2.2-7, R-2.6-6, R-X-4, R-X-6 |
| 9 | R-2.2-5, R-2.2-6, R-X-3, R-X-4 c, d |
| 10 | R-2.3-1~4, R-2.6-8, R-2.6-9 |
| 11 | R-2.2-8, R-X-5 |
| 12 | R-2.5-1, R-2.5-2, R-2.5-5, R-2.7-3 |
| 13 | R-2.6-3, R-2.7-4 |
| 14 | R-2.7-5, R-2.7-7 |
| 15 | 전체, R-2.6-1, R-2.6-13 |

## 3. 저장소에 꼭 있어야 할 것(공고 3.2-7, 3.3-2, 3.3-3)

- `docs/PRD.md`, `docs/DESIGN.md`, `docs/PLAN.md`, `docs/TEST-PLAN.md`: 단계를 마칠 때마다 커밋
- `CLAUDE.md`, `README.md`
- 커스텀 명령어 1개 이상: `.claude/commands/`
- 서브에이전트: `.claude/agents/`, 스킬: `.claude/skills/`
- `db/schema.sql`
- 보고서 PDF: `report/`

## 4. 하지 말 것

- 키(secret 키, 오픈라우터 키, DB 비밀번호)를 코드, 커밋, 대화 기록 밖 문서에 적기(공고 3.2-3)
- 채점용 계정 비밀번호를 저장소나 `.env`에 적기
- 실제 사람의 이름, 학번을 문항, 계정, 캡처에 쓰기(본인 제외, 공고 3.2-4)
- 클로드에게 일부러 틀리게 만들게 한 뒤 고친 사례를 보고서에 넣기(공고 3.2-8)
- 대화 기록(세션 내보내기 zip)을 저장소에 커밋하기(공고 4.1-6)
- 커밋을 합치거나 이력을 덮어쓰기(`rebase`, `push --force`, `commit --amend` 뒤 푸시)

## 5. 마감 전 체크리스트

### 5.1 마감 전(12/14 23:59까지)

**앱과 DB**
- [ ] 배포 앱 화면 아래 `build-sha`가 마지막 커밋 앞 7자리와 같다.
- [ ] 로그인하지 않은 첫 화면에 `build-sha`와 「1927 김소희」가 보인다.
- [ ] 채점용 계정 5개(출제자 2, 응시자 3)로 배포 앱에 로그인된다. 사용자가 직접 확인한다. 비밀번호는 쪽지 값 그대로다.
- [ ] 채점용 계정의 `role`, `display_name`이 공고 4.2-1 표와 같다(Supabase MCP 조회).
- [ ] 화면마다 표지 점검 코드 결과를 확인했다.
- [ ] Supabase 프로젝트가 활성 상태다(대시보드에서 Paused가 아님). 마지막으로 쓴 날을 기록해 둔다. 무료 프로젝트는 7일 동안 쓰지 않으면 일시정지된다.
- [ ] Vercel 환경 변수에 secret 키, DB 비밀번호가 없고, 오픈라우터 키에 `NEXT_PUBLIC_`가 붙어 있지 않다.

**저장소**
- [ ] 키가 커밋 이력에 없다: `git log -p --all`을 `sb_secret_`, `sk-or-`, `service_role`, `OPENROUTER_API_KEY=`로 검색해 결과가 없다.
- [ ] 3장의 파일이 모두 있다. 보고서 PDF가 `report/`에 있다.
- [ ] `db/schema.sql`이 마지막 DB 상태와 같다.
- [ ] README에 앱 주소, 쓰는 법, 접근 제한 방식, 구조 변경이 있다.
- [ ] 보고서에 증거로 든 커밋이 모두 `main` 이력에 있다.

**태그와 zip(공고 4.1-4의 ①~⑤ 순서)**
- [ ] ① `git status`에 커밋하지 않은 변경이 없다.
- [ ] ② `git tag final`
- [ ] ③ `git push origin main --tags`
- [ ] `git ls-remote --tags origin`에 `final`이 보이고, 마지막 커밋을 가리킨다.
- [ ] Vercel Production 배포가 `final` 커밋으로 끝났다(화면의 `build-sha` 확인).
- [ ] ④ 저장소 폴더에서 `git clone . ../제출용`
- [ ] ⑤ 파워셸에서 `tar -a -c -f ..\학번_저장소.zip -C ..\제출용 .`(`Compress-Archive`, `git archive`, 깃허브 `Download ZIP`은 쓰지 않음)
- [ ] `tar -tf ..\학번_저장소.zip | Select-String '.git/HEAD'`가 1줄 나온다.
- [ ] zip에 `node_modules`, `.next`가 없다.

**대화 기록**
- [ ] 코드를 만들거나 고친 세션을 하나도 지우지 않았다.
- [ ] 각 세션의 작업을 모두 마친 뒤 "이 세션을 내보내 줘"로 내보냈다(1시간에 6회까지, 세션이 7개 이상이면 시간을 나눠서).
- [ ] 내보낸 `session-export-숫자.zip`을 풀거나 이름을 바꾸지 않고 zip 1개로 묶었다(`학번_대화기록.zip`).
- [ ] 보고서에 적은 세션이 모두 그 안에 있다.
- [ ] 대화 기록을 저장소에 커밋하지 않았다.

**e-class 제출**
- [ ] 「직접 작성」 칸에 순서대로 1줄씩 적는다.
  1. 깃허브 저장소 주소
  2. 배포 주소(Vercel Production)
  3. Supabase 프로젝트 주소와 publishable 키(1줄에 띄어 써서)
- [ ] 첨부: `학번_저장소.zip`, `학번_보고서.pdf`, `학번_대화기록.zip`
- [ ] 보고서 표지에 학번(끝 4자리 가능)과 이름이 있다.

### 5.2 마감 뒤(성적 확정까지)

- [ ] 마감 뒤에는 저장소, Vercel, Supabase에서 아무것도 바꾸지 않는다. `main`에 커밋하거나 배포하지 않고, 태그 `final`을 옮기지 않는다.
  - `db/schema.sql`, `package.json`, 설정 파일, `public/`은 앱 코드다(공고 보완 12/4, 3.2절 1번). 마감 뒤에 바꾸면 앱 점수가 -11점이 되므로, `db/schema.sql`은 마감 전에 확정한다.
  - 예외는 두 가지뿐이다: 저장소 공개 전환, 일시정지된 DB 깨우기(공고 1.1).
- [ ] **저장소 공개 전환은 마감(12/14 23:59) 뒤, 12/15(화) 08:00 전에** 한다. 마감 전에는 비공개로 둔다.
- [ ] 12/15 아침(채점 시작 전)에 Supabase 프로젝트가 활성인지 확인한다. 일시정지되어 있으면 깨운다.
- [ ] 채점 기간(12/15~12/16)에 채점용 계정 비밀번호를 바꾸지 않는다(공고 3.2-6).
- [ ] 성적 확정 공지(e-class)를 확인한 뒤에는 저장소를 다시 비공개로 돌려도 된다.
