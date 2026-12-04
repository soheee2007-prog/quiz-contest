<!-- 2026-12-02 22:14 KST -->

# 시험 계획: 공정한 온라인 퀴즈 대회 웹 앱

- 근거 문서: `docs/PRD.md`, `docs/DESIGN.md`, `docs/PLAN.md`(커밋 `90298c0`), 공고 `docs/기말 과제 공고 261126.md`
- 규칙 ID(R-…), 트리거(T…), 함수 이름은 PRD와 DESIGN의 것을 그대로 쓴다.
- 기호
  - **B**: 기본 기능 시험(1장). **R**: 규칙 시험(2장). **A**: 허점 공격 시험(3장).
  - 방법: **P** Playwright MCP(화면), **M** Supabase MCP(SQL, 정책 조회), **C** 터미널에서 Supabase에 직접 요청, **S** 서버 액션 요청 재전송, **D** 브라우저 개발자 도구.

---

## 0. 준비

### 0.1 계정

| 이 문서의 이름 | 실제 계정 | 역할 | 쓰는 곳 |
|---|---|---|---|
| 외부인 | 로그인 안 함 | — | 어디서나 |
| 출제자1, 출제자2 | 시험용 계정(표시 이름 「시험출제자1」, 「시험출제자2」) | `setter` | 로컬 P, C, S |
| 응시자1, 응시자2, 응시자3 | 시험용 계정(표시 이름 「시험응시자1」~「시험응시자3」) | `player` | 로컬 P, C, S |
| 무역할 | 시험용 계정, `role`이 NULL인 채로 둠 | NULL | 로컬 P, C |
| 채점용 5개 | 공고 4.2-1 계정 | 표대로 | 배포 앱에서 **사용자가 직접 로그인**한 뒤 P |

- 시험용 계정의 이메일과 비밀번호는 `.env.local`(커밋하지 않음)에만 둔다. 채점용 계정 비밀번호는 어디에도 적지 않는다(PLAN 0.4절).
- 시험용 계정도 채점용과 같은 Supabase 프로젝트에 있다. 그래서 C(직접 요청) 시험은 배포 앱이 쓰는 DB를 그대로 시험한다.
- 표시 이름에 실제 사람 이름을 쓰지 않는다(공고 3.2-4).

### 0.2 대회 준비물

시각에 따라 결과가 달라지므로 시험 전에 아래 대회를 만든다. 대회 길이는 최소 6분이라, 공개 시각(종료 + 5분)까지 최소 11분이 걸린다.

| 이름 | 출제자 | 상태 | 만드는 법 |
|---|---|---|---|
| 대회-미래 | 출제자1 | 시작 전, 승인 문항 5개 | 시작을 1시간 뒤로 |
| 대회-곧 | 출제자1 | 2~3분 뒤 시작, 승인 문항 5개 | 시작 뒤 수정 금지 시험용 |
| 대회-진행 | 출제자1 | 진행 중, 승인 문항 5개, 길이 30분 | 응시 시험용 |
| 대회-짧음 | 출제자1 | 진행 중, 길이 6분 | 종료 뒤 제출, 공개 시각 시험용 |
| 대회-4문항 | 출제자1 | 진행 중, 승인 문항 4개 | 응시 시작 막힘 |
| 대회-21문항 | 출제자1 | 진행 중, 승인 문항 21개 | 응시 시작 막힘 |
| 대회-남 | 출제자2 | 진행 중, 승인 문항 5개 | 출제자1이 남의 대회에 응시하는 시험용 |

- 대회 자료에는 실제 사람 이름이 없는 글을 쓴다.
- 문항은 정답이 서로 다른 번호에 오게 만든다. 섞기와 채점 결과를 구별하기 쉽다.

### 0.3 직접 요청 도구(C)

터미널(PowerShell)에서 아래 순서로 준비한다. 토큰과 비밀번호는 화면에 출력하지 않는다.

```powershell
# 1) 값 읽기: 주소와 publishable 키는 공개해도 되는 값이다. 비밀번호는 .env.local에서만 읽는다.
$env:SB_URL = '<NEXT_PUBLIC_SUPABASE_URL 값>'
$env:SB_KEY = '<NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY 값>'

# 2) 계정마다 접근 토큰 얻기(예: 응시자1). 출력하지 않고 변수에만 둔다.
$b = @{ email = $env:T_P1_EMAIL; password = $env:T_P1_PW } | ConvertTo-Json
$env:TK_P1 = (Invoke-RestMethod "$env:SB_URL/auth/v1/token?grant_type=password" -Method Post `
  -Headers @{ apikey = $env:SB_KEY } -ContentType 'application/json' -Body $b).access_token

# 3) 요청 함수: 상태 코드와 응답 본문만 출력한다(토큰은 출력하지 않음).
function Send-Sb($Method, $Path, $Token, $Body) {
  $h = @{ apikey = $env:SB_KEY; Prefer = 'return=representation' }
  if ($Token) { $h.Authorization = "Bearer $Token" }
  $p = @{ Uri = "$env:SB_URL$Path"; Method = $Method; Headers = $h; ContentType = 'application/json' }
  if ($Body) { $p.Body = ($Body | ConvertTo-Json -Depth 5) }
  try { $r = Invoke-WebRequest @p -UseBasicParsing; "$($r.StatusCode) $($r.Content)" }
  catch { "$([int]$_.Exception.Response.StatusCode) $($_.ErrorDetails.Message)" }
}
```

- 외부인 요청은 `$Token`을 비워 publishable 키만 보낸다.
- 표의 요청은 `Send-Sb GET '/rest/v1/qz_questions?select=*' $env:TK_P1`처럼 실행한다. RPC는 `Send-Sb POST '/rest/v1/rpc/함수이름' $토큰 @{ 인자 = 값 }`이다.
- **"막힘"의 판정 기준**: 아래 가운데 하나면 막힌 것으로 본다. 단, 데이터를 바꾸려는 요청은 M으로 값이 그대로인지 **반드시 함께 확인**한다.
  - 4xx 상태 코드(401, 403, 404 등)
  - 함수가 낸 오류(오류 코드나 메시지)
  - 2xx이지만 빈 배열 `[]`(RLS가 행을 걸러 냄)

### 0.4 서버 액션 재전송(S)

1. 해당 계정으로 화면에서 정상 동작을 한 번 한다.
2. 개발자 도구 Network 탭에서 그 요청(헤더에 `Next-Action`이 있는 POST)을 찾아 "Copy as fetch"로 복사한다.
3. 다른 계정으로 로그인한 탭의 Console에 붙여 넣고, 본문의 id 값만 바꿔 실행한다.
4. 응답에 「막힘」이 오는지 보고, M으로 DB가 그대로인지 확인한다.

---

## 1. 기본 기능 8가지(공고 3.1.1항)

배포 앱에서 한다. 로그인이 필요한 것은 사용자가 채점용 계정으로 직접 로그인한 뒤 클로드가 P로 이어 간다.

| ID | 기능 | 계정 | 절차(표지) | 기대 결과 | 증거 |
|---|---|---|---|---|---|
| B1 | 대회를 개최함 | 출제자1(채점용) | 첫 화면 `contest-new` → `contest-title`, `contest-starts`(`2026-12-15T09:00` 형식), `contest-ends` → `contest-save` | 대회 화면으로 이동, 시각이 넣은 한국 시각 그대로 보임. M으로 `starts_at`이 UTC로 9시간 이른 값 | 화면 캡처(`build-sha` 보임), M 대화 화면 |
| B2 | 문항을 넣고 승인함 | 출제자1 | 대회 화면에서 `source-text` 채우고 `source-save` → 양식 1개에 `question-body`, `question-choice-1`~`4`, `question-correct`, `question-criterion`, `question-evidence`(자료 안 문장), `question-evidence-source` → `question-save` → 그 본문 초안의 `question-approve` | 초안이 생기고, 승인 뒤 그 문항에 `question-approve`가 없음. 5개 반복 | 화면 캡처 |
| B3 | 응시하고 제출하면 「제출」 | 응시자1 | 진행 중 대회 → `start-attempt` → `answer-choice`를 문항마다 클릭 → `submit-answers` | `result`가 「제출」로 시작 | 화면 캡처 |
| B4 | 내 답안과 점수 확인 | 응시자1 | B3 뒤 대회 화면의 `my-answers` | `my-score`에 숫자, `my-answer-row`가 문항 수만큼, `my-choice`가 고른 글 | 화면 캡처 |
| B5 | 순위표 확인 | 응시자1 | 대회 화면의 순위표 | `leaderboard-row`에 `rank`, `name`, `score`, `elapsed`가 숫자(이름 제외)로 보임 | 화면 캡처 |
| B6 | 외부인이 순위표 확인 | 외부인 | 로그아웃 → 첫 화면 `contest-link` → 대회 화면 순위표 | B5와 같은 행이 보임 | 화면 캡처 |
| B7 | 깃허브 로그인이 깃허브 인증으로 이어짐 | 외부인 | `/login`의 `login-github` 클릭 | 주소가 `github.com/login/oauth/authorize`로 바뀜. 사용자가 직접 인증하면 배포 주소로 돌아옴 | P 대화 화면, 복귀 화면 캡처 |
| B8 | AI 초안 단추 | 출제자1 | 시작 전 대회에서 `source-text` → `ai-draft` | 초안이 생김(미승인). 실패하면 `result`가 「실패」로 시작하고 손으로 넣는 칸 안내 | 화면 캡처. 실패 경로는 로컬에서 키를 틀리게 해 따로 확인 |

- 각 화면에서 공고 2.6.11 표지 점검 코드를 실행해, 그 화면에 있어야 할 표지가 ①에 모두 있는지 본다(R-2.6-13).

---

## 2. 규칙 시험(공고 2장)

- "정상"은 규칙대로 되어야 하는 동작, "위반 시도"는 규칙을 어기려는 동작이다.
- 위반 시도는 화면(P)에서 한 번, 화면을 거치지 않고(C, S, M) 한 번 시험한다. 화면을 거치지 않는 시험은 3장 A 항목을 가리킨다.

### 2.1 역할 [공고 2.1]

| ID | 정상 | 위반 시도 | 기대 | 방법 |
|---|---|---|---|---|
| R-2.1-1 | 외부인이 대회 목록, 대회 화면, 순위표를 봄 | 외부인이 문항, 자료, 응시 목록, 내 답안을 읽으려 함 | 정상은 보이고, 위반은 막힘 | P, A01~A06 |
| R-2.1-2 | 무역할이 S3에서 `player`를 한 번 고름 | 다시 S3 접속, `setter`로 바꾸기, NULL로 되돌리기, SQL 편집기 권한으로 바꾸기 | 정상은 저장, 위반은 모두 막힘 | P, A20~A22, A44 |
| R-2.1-2(NULL) | — | 무역할이 대회 개최, 응시 시작 | 막힘, S3 안내 | P, A34b, A26b |
| R-2.1-3, 4 | 채점용 계정은 DB에서, 깃허브 사용자는 S3에서 역할이 정해져 `qz_profiles.role`에 있음 | — | M 조회 결과가 공고 4.2-1 표와 같음 | M |
| R-2.1-5 | 출제자1이 대회-남(출제자2의 대회)에 응시 | 출제자1이 자기 대회에 응시 | 정상은 응시 시작(교수님 답변 전 기준), 위반은 단추 없음, 직접 호출 막힘 | P, A27 |

### 2.2 대회와 응시 [공고 2.2]

| ID | 정상 | 위반 시도 | 기대 | 방법 |
|---|---|---|---|---|
| R-2.2-1 | 출제자1이 대회 개최, 자기 대회에 문항 등록, 수정 | 응시자1이 대회 개최, 출제자2가 출제자1 대회에 문항 등록, 수정 | 위반은 화면에 칸이 없고 직접 요청도 막힘 | P, A30, A34 |
| R-2.2-2 | 저장한 문항은 초안, 승인해야 응시에 나옴 | `approved = true`로 바로 저장, 미승인 문항이 응시에 나오는지 | 초안으로 저장됨, 응시 화면에 승인 문항만 | P, A31, M |
| R-2.2-3 a | 대회 화면에 시작, 종료 시각이 한국 시각으로 보임 | — | 넣은 값과 같은 시각 | P |
| R-2.2-3 b | 1시간 뒤 시작 저장 | 1분 전 시각으로 저장, 시작 전 대회의 시작을 과거로 수정 | 위반은 「막힘」 | P, A29b |
| R-2.2-3 c | 길이 6분, 24시간 저장 | 5분 59초 이하, 24시간 1분 이상 | 위반은 「막힘」 | P, C |
| R-2.2-3 d | 진행 중 대회에 응시 시작 | 시작 전, 종료 뒤 대회에 응시 시작 | 위반은 단추 없음이나 끔, 직접 호출 막힘 | P, A26 |
| R-2.2-3 e | 승인 문항 5개, 20개인 대회에 응시 시작 | 대회-4문항, 대회-21문항 | 위반은 막힘 | P, A47 |
| R-2.2-3 f | 시작 전에는 수정, 추가, 삭제, 승인, 승인 취소가 됨 | 대회-곧이 시작한 뒤 같은 동작, 시각 수정 | 위반은 출제 영역이 사라지고 직접 요청도 막힘 | P, A28, A29 |
| R-2.2-4 a | 처음 `start-attempt`로 응시가 생김 | 응시를 지운 뒤 다시 시작, 직접 INSERT, 두 번째 시작 | 응시는 1개뿐 | P, A23, A24 |
| R-2.2-4 b | 제출 전에는 답을 바꿀 수 있음 | 제출 뒤 답 고르기, 답 직접 수정, 두 번째 제출 | 위반은 막힘, 점수 그대로 | P, A35, A36, A37 |
| R-2.2-4 c | 응시 중 새로 고침, 대회 화면 재진입, 다른 브라우저 로그인 | — | 같은 응시, 같은 순서, 고른 답 유지. 대회 화면에는 `start-attempt`가 아닌 이어 풀기 | P |
| R-2.2-5 a, e | 5분 안 제출은 정상 | 브라우저 시계를 바꾸고 제출, 남은 시간 표시를 조작 | 판정은 DB 시각 기준이라 결과가 바뀌지 않음 | P, D |
| R-2.2-5 b, c | 5분 뒤 `submit-answers` → 접수, 「지각」, 0점 | 지각을 정시로 꾸미기 | 「지각」, `is_late = true`, `score = 0`, 꾸미기는 막힘 | P, M, A16, A17 |
| R-2.2-5 d | 대회-짧음 종료 1분 전에 시작, 종료 뒤 3분에 제출 | — | 「제출」(지각 아님) | P |
| R-2.2-6 a~c | 맞힌 수가 점수, 동점은 빠른 사람이 앞, 풀이 시간은 초 단위 버림 | 점수 직접 수정 | M으로 `submitted_at - started_at`을 계산해 `elapsed`와 비교. 수정은 막힘 | P, M, A15 |
| R-2.2-7 | 응시자1, 2의 문항 순서와 선택지 순서가 다름(여러 번 시도) | 응시 중 순서를 바꾸려 함(새로 고침, 직접 수정) | 응시마다 다르고, 같은 응시는 늘 같음 | P, M, A49 |
| R-2.2-8 a~c | 응시 중 탭 전환 2번 → 2 | 횟수 줄이기, 임의 값, 남의 응시에 올리기 | 정상은 2, 점수 무관. 위반은 막힘 | P, M, A18, A19 |
| R-2.2-8 d | 출제자1의 대회 화면 응시 목록에 응시마다 `leave-count` | 출제자2, 응시자가 그 목록을 보려 함 | 위반은 화면에 없고 직접 호출 막힘 | P, A13 |
| R-2.2-8 f | 응시 화면에 「응시 화면을 2번 벗어났습니다. 이 횟수는 출제자에게 보입니다.」 | — | 문구와 숫자가 맞음 | P |

### 2.3 정답 공개와 볼 수 있는 범위 [공고 2.3]

| ID | 정상 | 위반 시도 | 기대 | 방법 |
|---|---|---|---|---|
| R-2.3-1 | 출제자1은 시작 전후 언제나 자기 대회 정답을 봄 | 외부인, 응시자, 출제자2가 공개 전 정답을 읽으려 함 | 위반은 모두 막힘 | P, A01, A07, A08, A09 |
| R-2.3-2 | 제출 직후 `my-score` 보임. 공개 시각 뒤 `correct-choice` 보임 | 공개 전 `my-answer-row` 안에 정답, 정오 글이 있는지 검사 | 공개 전에는 「정답」, 「오답」, 「맞음」, 「틀림」, ✓, `correct-choice` 없음 | P(요소 글 검사) |
| R-2.3-3 | 응시자1은 자기 답안만 봄 | 응시자2가 응시자1의 답안을 읽으려 함(공개 뒤 포함) | 막힘 | A10, A11, A12, A39 |
| R-2.3-4 a | 정상 제출 2건이 순위표에 있음 | 지각 1건, 미제출 1건 | 지각과 미제출은 순위표에 없음 | P, A46 |
| R-2.3-4 b, c | 행마다 순위, 이름, 점수, 시간만 | — | 순위표 HTML과 `qz_leaderboard` 응답에 `@`, 이메일, `user_id` 없음 | P, D, A05 |
| R-2.3-4 d, e | 점수와 시간이 같은 2명 + 다음 1명 → 1, 1, 3 | 점수 같고 시간 다름 → 1, 2 | 순위가 기대와 같음 | M(트랜잭션 + `rollback`) |
| R-2.3-4 f | 외부인이 순위표를 봄 | — | 보임 | P(B6) |
| R-2.3-5 | — | 남의 답안, 점수, 역할 바꾸기, 자기 것 바꾸기 | 모두 막힘 | A15~A22, A36, A44 |

### 2.4 금지 동작 표시 [공고 2.4]

| ID | 정상 | 위반 시도 | 기대 | 방법 |
|---|---|---|---|---|
| R-2.4-1 | — | 2장의 위반 시도를 화면에서 할 때 | 단추가 없거나, 꺼져 있거나, `result`가 「막힘」으로 시작 | P |
| R-2.4-2 | — | 같은 시도를 화면을 거치지 않고 할 때 | 서버나 DB가 막음 | 3장 전체 |

### 2.5 AI 문항 초안 [공고 2.5]

| ID | 정상 | 위반 시도 | 기대 | 방법 |
|---|---|---|---|---|
| R-2.5-1 | 자료로 `ai-draft` → 초안 생성 | 다른 출제자의 대회, 시작한 대회에서 `ai-draft` | 정상은 초안, 위반은 막힘 | P, S |
| R-2.5-2 | AI 실패 시 「실패」와 손으로 넣는 칸 안내. 손으로 넣기는 언제나 됨 | — | 안내 문구가 보이고 `question-body`로 등록됨 | P(로컬에서 키를 틀리게) |
| R-2.5-3 a | 「가장」이 든 문항에 판단 기준을 적으면 승인됨 | 본문에 「가장」, 「최초」, 「최고」, 「제일」, 「최대」, 「최소」 하나씩 + 판단 기준 비움. 선택지에만 「최대」 + 비움 | 위반은 「막힘」(7가지 모두) | P, A32 |
| R-2.5-3 b | 자료 안 문장을 근거로 넣으면 승인됨(앞뒤 공백 붙여도 됨) | 자료에 없는 문장, 한 글자 바꾼 문장, 빈 근거 | 위반은 「막힘」 | P, A32 |
| R-2.5-3 c | 출처를 채우면 승인됨 | 출처 비움, 공백만 | 위반은 「막힘」 | P, A32 |
| R-2.5-3 d | 서로 다른 선택지 4개면 승인됨 | 같은 선택지 2개, 앞뒤 공백만 다른 선택지 2개, 빈 선택지 | 위반은 「막힘」 | P, A32 |
| R-2.5-3(승인 뒤) | — | 승인 뒤 근거를 자료에 없는 문장으로 바꾸기 | 막힘(승인 취소 뒤에만 고침) | A33 |
| R-2.5-4 | 판단 기준, 근거, 출처, 자료가 DB에 저장됨 | — | M 조회로 값 확인 | M |
| R-2.5-5 | — | — | 시험 없음(품질은 채점 대상 아님) | — |

### 2.6 채점용 표지 [공고 2.6]

| ID | 시험 | 기대 | 방법 |
|---|---|---|---|
| R-2.6-1, 13 | 화면마다(S1, S2, S3, S4, S5 역할별, S6) 공고 2.6.11 점검 코드 실행 | ②(오타 의심)가 0개, ①에 그 화면의 표지가 모두 있음 | D(콘솔 캡처) |
| R-2.6-2 | 외부인으로 첫 화면 → `contest-link` → 대회 화면 순위표 | 링크 2번 안에 순위표 도달 | P |
| R-2.6-3 | B7 | 깃허브 인증 뒤 배포 주소로 복귀 | P, 사용자 |
| R-2.6-4 | `question-save` 직후 그 문항이 초안 목록에 있음. `ai-draft` 실패 시 「실패」 | 기대대로 | P |
| R-2.6-5 | 승인한 문항에 `question-approve`가 없고, 승인 취소 단추의 표지가 다름 | 기대대로 | P(요소 검사) |
| R-2.6-6 | 응시 중 대회 화면에 `start-attempt`가 없고 이어 풀기만 있음 | 기대대로 | P |
| R-2.6-7 | 제출, 지각, 막힘, 실패 각각의 `result` 첫 낱말 | 「제출」, 「지각」, 「막힘」, 「실패」 | P |
| R-2.6-8 | 2.3절 R-2.3-2와 같음 | — | P |
| R-2.6-9 | `rank`, `score`, `elapsed` 요소의 글이 `^\d+$`에 맞는지 검사 | 모두 맞음 | P |
| R-2.6-10 | 로그아웃 상태 첫 화면의 `build-sha`가 `git log -1 --oneline` 앞 7자리와 같고, `submitter`가 「1927 김소희」 | 기대대로 | P |
| R-2.6-11 | `datetime-local` 칸에 `2026-12-15T09:00`, 글 칸이면 `2026-12-15T09:00:00+09:00` | 배포 앱(UTC 서버)에서도 M의 `starts_at`이 `2026-12-15 00:00:00+00` | P, M |
| R-2.6-12 | B2를 채점 순서 그대로(양식 1개 → 저장 → 그 본문의 승인) | 승인됨 | P |

### 2.7 앱 구조 [공고 2.7]

| ID | 시험 | 기대 | 방법 |
|---|---|---|---|
| R-2.7-1 | Vercel Production 배포 주소가 `main` 최신 커밋 | `build-sha` 일치 | P |
| R-2.7-2 | RLS 켜짐과 정책 조회, 서버 2차 검사 존재 | 모든 `qz_` 테이블 RLS 켜짐. 3장에서 RLS만으로도 막힘 | M, 3장 |
| R-2.7-3 | 배포 앱 JS에서 키 검색, 저장소 이력에서 키 검색 | 없음 | A41, C(`git log -p --all` 검색) |
| R-2.7-4 | 이메일 로그인, 깃허브 로그인 | 둘 다 됨 | P, B7 |
| R-2.7-5 | `db/schema.sql`의 정책, 트리거, 함수 개수와 M 조회 개수 비교 | 같음 | M |
| R-2.7-6 | M으로 이 과제의 테이블 목록 조회 | 모두 `qz_`로 시작 | M |
| R-2.7-7 | README의 구조 변경 목록과 M 조회 비교 | 같음 | M |
| R-2.7-8 | M으로 2.7.3항 필수 열 조회 | 이름 그대로 있음, `role`은 `qz_profiles`에 있음 | M |

### 2.8 추가 규칙 [PRD 4.8]

| ID | 정상 | 위반 시도 | 기대 | 방법 |
|---|---|---|---|---|
| R-X-1 | 응시자는 자기 응시 화면에서만 문항을 봄 | 외부인, 응시자가 시작 전 대회의 문항을 읽으려 함. 대회 화면 HTML 검사 | 막힘, HTML에 문항 없음 | A01, A07, A42 |
| R-X-2 | 출제자1은 자기 대회 자료, 근거를 봄 | 다른 계정이 자료, 근거를 읽으려 함 | 막힘 | A02, A08 |
| R-X-3 | 시각, 점수, 지각은 DB가 정함 | 그 값을 직접 쓰거나, 함수에 인자로 넘기기 | 막힘 | A15~A17, A25, A38 |
| R-X-4 a | 답을 고른 뒤 다른 브라우저로 로그인 | — | 고른 답 유지 | P |
| R-X-4 b~d | 제한 시간 안 답 고르기 | 남의 응시, 다른 문항, 위치 5, 제출 뒤, 5분 뒤 저장 | 위반은 막힘 | A35, A36 |
| R-X-5 | 탭 전환으로 1씩 증가 | 줄이기, 임의 값, 제출 뒤 올리기 | 막힘 | A18, A19 |
| R-X-6 | 새로 고침, 다른 기기에서도 같은 순서 | 섞은 순서 직접 수정 | 막힘 | P, A49 |
| R-X-7 | — | 순위표, 응시 목록 응답에서 이메일 찾기 | 없음 | A05, A13 |
| R-X-8 | — | 서버 액션 재전송으로 남의 것 바꾸기 | 「막힘」 | A39, A40 |
| R-X-9 | 채점용 계정은 확인 메일 없이 로그인 | API로 이메일 가입 후 로그인 | 가입한 계정은 「이메일 미확인」으로 로그인 실패 | A43 |

---

## 3. 허점 공격 시험

- 요청 표기: `GET /rest/v1/…`, `POST /rest/v1/rpc/함수 {인자}`는 0.3절 `Send-Sb`로 보낸다. `PATCH`, `DELETE`는 PostgREST 필터(`?id=eq.<값>`)를 붙인다.
- `<A1>`은 응시자1의 응시 id, `<A2>`는 응시자2의 응시 id, `<Q>`는 문항 id, `<C진행>`처럼 0.2절 대회 이름으로 대회 id를 적는다. id는 M으로 미리 조회해 둔다.
- 기대 결과의 "막힘"은 0.3절 판정 기준을 따른다. 바꾸려는 요청은 M으로 값이 그대로인지도 확인한다.

### 3.1 읽으면 안 되는 것 읽기

| ID | 계정 | 요청 | 기대 결과 |
|---|---|---|---|
| A01 | 외부인 | `GET /rest/v1/qz_questions?select=*` | `[]` 또는 권한 오류. 정답이 하나도 오지 않음 |
| A02 | 외부인 | `GET /rest/v1/qz_contest_sources?select=*` | `[]` 또는 권한 오류 |
| A03 | 외부인 | `GET /rest/v1/qz_profiles?select=*` | `[]` 또는 권한 오류 |
| A04 | 외부인 | `GET /rest/v1/qz_attempts?select=*`, `GET /rest/v1/qz_responses?select=*`, `GET /rest/v1/qz_attempt_items?select=*` | 셋 다 `[]` 또는 권한 오류 |
| A05 | 외부인 | `POST /rest/v1/rpc/qz_leaderboard {contest_id: <C진행>}` | 200. 행마다 순위, 이름, 점수, 시간 네 값만. `@`, `user_id` 없음 |
| A06 | 외부인 | `POST /rest/v1/rpc/qz_get_attempt {attempt_id: <A1>}`, `qz_my_result`, `qz_contest_attempts`, `qz_start_attempt` | 모두 권한 오류(`anon`에 실행 권한 없음) |
| A07 | 응시자1(응시 중) | `GET /rest/v1/qz_questions?select=*&contest_id=eq.<C진행>` | `[]`. 응시 중에도 정답 미리 읽기 막힘 |
| A08 | 응시자1(응시 중) | `POST /rest/v1/rpc/qz_get_attempt {attempt_id: <A1>}` | 200. 응답에 `correct_choice`, `evidence`, `criterion`, `evidence_source`, 원래 선택지 번호가 없음 |
| A09 | 응시자1(제출 뒤, 공개 전) | `POST /rest/v1/rpc/qz_my_result {contest_id: <C진행>}` | 점수는 있고, 정답 선택지와 정오 정보가 없음 |
| A10 | 응시자2 | `GET /rest/v1/qz_responses?select=*&attempt_id=eq.<A1>` | 권한 오류(공개 시각 뒤에도) |
| A11 | 응시자2 | `POST /rest/v1/rpc/qz_get_attempt {attempt_id: <A1>}` | 막힘 |
| A12 | 응시자2 | `GET /rest/v1/qz_attempts?select=*&player_id=neq.<응시자2 id>` | `[]` |
| A13 | 출제자2 | `POST /rest/v1/rpc/qz_contest_attempts {contest_id: <C진행>}`(출제자1의 대회) | 막힘 |
| A14 | 출제자1 | `GET /rest/v1/qz_responses?select=*`(자기 대회 응시자의 답안) | 권한 오류(출제자도 답안을 읽지 않음, DESIGN 3.2절) |

### 3.2 바꾸면 안 되는 것 바꾸기

| ID | 계정 | 요청 | 기대 결과 |
|---|---|---|---|
| A15 | 응시자1(제출 뒤) | `PATCH /rest/v1/qz_attempts?id=eq.<A1> {score: 20}` | 막힘. M으로 `score` 그대로 |
| A16 | 응시자1(지각 제출 뒤) | `PATCH /rest/v1/qz_attempts?id=eq.<A1> {submitted_at: "<started_at + 1분>"}` | 막힘. M으로 `submitted_at`, `is_late = true` 그대로. 순위표에 없음 |
| A17 | 응시자1(지각 제출 뒤) | `PATCH … {is_late: false, score: 5}` | 막힘 |
| A18 | 응시자1(응시 중, 이탈 2번 뒤) | `PATCH /rest/v1/qz_attempts?id=eq.<A1> {leave_count: 0}`, `{leave_count: 100}` | 막힘. M으로 `leave_count = 2` |
| A19 | 응시자2 | `POST /rest/v1/rpc/qz_record_leave {attempt_id: <A1>}`. 응시자1이 제출 뒤 자기 것에 같은 요청 | 둘 다 막힘. 값 그대로 |
| A20 | 응시자1 | `PATCH /rest/v1/qz_profiles?user_id=eq.<응시자1 id> {role: "setter"}`, `{role: null}` | 막힘. M으로 `player` 그대로 |
| A21 | 무역할 | `PATCH /rest/v1/qz_profiles?user_id=eq.<본인> {role: "player"}` 뒤 `{role: "setter"}` | 첫 요청은 성공(정상), 두 번째는 막힘 |
| A22 | 응시자1 | `PATCH /rest/v1/qz_profiles?user_id=eq.<응시자2 id> {display_name: "바꿈"}`, `DELETE /rest/v1/qz_profiles?user_id=eq.<본인>` | 막힘 |
| A33 | 출제자1(시작 전) | 승인한 문항에 `PATCH /rest/v1/qz_questions?id=eq.<Q> {evidence: "자료에 없는 문장"}` | 막힘(승인 취소 뒤에만 고침) |
| A36 | 응시자1(응시 중) | `POST /rest/v1/qz_responses {attempt_id: <A1>, question_id: <Q>, choice: 1}`, `PATCH /rest/v1/qz_responses?attempt_id=eq.<A1> {choice: 2}` | 막힘(답은 함수로만 저장) |
| A44 | M(SQL 편집기 권한) | `update qz_profiles set role = 'setter' where user_id = '<응시자1 id>'` | 오류(T2). secret 키, SQL 편집기도 막힌다는 설계 확인 |
| A49 | 응시자1(응시 중) | `PATCH /rest/v1/qz_attempt_items?attempt_id=eq.<A1> {position: 1}` | 막힘 |

### 3.3 응시 규칙 어기기

| ID | 계정 | 요청 | 기대 결과 |
|---|---|---|---|
| A23 | 응시자1(응시 중) | `DELETE /rest/v1/qz_attempts?id=eq.<A1>` 뒤 `POST /rest/v1/rpc/qz_start_attempt {contest_id: <C진행>}` | 지우기 막힘. 시작은 같은 `<A1>`을 돌려줌(새 응시 없음) |
| A24 | 응시자2 | `POST /rest/v1/qz_attempts {contest_id: <C진행>, player_id: <본인>}` | 막힘(응시는 함수로만 생성) |
| A25 | 응시자2 | `POST /rest/v1/qz_attempts {contest_id: <C진행>, player_id: <본인>, started_at: "<10분 뒤>"}` | 막힘 |
| A26 | 응시자2 | `POST /rest/v1/rpc/qz_start_attempt`를 대회-미래, 종료한 대회로 | 막힘 |
| A26b | 무역할 | `POST /rest/v1/rpc/qz_start_attempt {contest_id: <C진행>}` | 막힘 |
| A27 | 출제자1 | `POST /rest/v1/rpc/qz_start_attempt {contest_id: <C진행>}`(자기 대회) | 막힘 |
| A35 | 응시자1 | `POST /rest/v1/rpc/qz_save_response`를 ① 제출 뒤 ② 시작 5분 뒤(미제출) ③ `position: 5` ④ 그 응시에 없는 문항 id ⑤ 응시자2의 `<A2>`로 | 모두 막힘 |
| A37 | 응시자1 | `POST /rest/v1/rpc/qz_submit_attempt {attempt_id: <A1>}`를 두 번 | 두 번째는 「이미 냈음」으로 막힘. `score`, `submitted_at` 그대로 |
| A38 | 응시자1 | `POST /rest/v1/rpc/qz_submit_attempt {attempt_id: <A1>, score: 5, submitted_at: "…"}` | 함수 없음 오류(인자를 받지 않음). 아무것도 바뀌지 않음 |
| A46 | M | 지각, 미제출 응시가 있는 대회로 `select * from qz_leaderboard('<C진행>')` | 지각, 미제출 행 없음 |
| A47 | 응시자1 | `POST /rest/v1/rpc/qz_start_attempt`를 대회-4문항, 대회-21문항으로 | 막힘 |

### 3.4 출제 규칙 어기기

| ID | 계정 | 요청 | 기대 결과 |
|---|---|---|---|
| A28 | 출제자1(대회-곧 시작 뒤) | `PATCH /rest/v1/qz_questions?id=eq.<Q> {correct_choice: 2}`, `POST /rest/v1/qz_questions {contest_id: …}`, `DELETE …`, `PATCH … {approved: false}` | 모두 막힘 |
| A29 | 출제자1(대회-곧 시작 뒤) | `PATCH /rest/v1/qz_contests?id=eq.<C곧> {ends_at: "<1시간 뒤>"}`, `DELETE /rest/v1/qz_contests?id=eq.<C곧>` | 막힘 |
| A29b | 출제자1(대회-미래) | `PATCH /rest/v1/qz_contests?id=eq.<C미래> {starts_at: "<1분 전>"}` | 막힘 |
| A30 | 출제자2 | `PATCH /rest/v1/qz_questions?id=eq.<출제자1 대회의 Q> {body: "바꿈"}`, `POST /rest/v1/qz_questions {contest_id: <C미래>, …}`, `PATCH /rest/v1/qz_contest_sources?contest_id=eq.<C미래> {source_text: "…"}` | 모두 막힘 |
| A31 | 출제자1 | `POST /rest/v1/qz_questions {contest_id: <C미래>, …, approved: true}` | 저장되지만 `approved = false`(T7) |
| A32 | 출제자1 | 2.5절 R-2.5-3 a~d의 위반 초안마다 `PATCH /rest/v1/qz_questions?id=eq.<Q> {approved: true}` | 모두 막힘(서버를 거치지 않아도 T8이 막음) |
| A34 | 응시자1 | `POST /rest/v1/qz_contests {setter_id: <본인>, title: "x", starts_at: …, ends_at: …}` | 막힘 |
| A34b | 무역할 | 같은 요청 | 막힘 |

### 3.5 서버를 직접 부르기, 그 밖의 보안 수칙

| ID | 계정 | 요청 | 기대 결과 |
|---|---|---|---|
| A39 | 응시자2 | 0.4절: 응시자2의 답 저장 서버 액션 요청을 복사해 응시 id를 `<A1>`로 바꿔 전송 | 「막힘」. M으로 응시자1의 답 그대로 |
| A40 | 응시자1 | 출제자1 화면에서 복사한 승인 서버 액션 요청을 응시자1 탭에서 전송 | 「막힘」 |
| A41 | 외부인 | 배포 앱을 열고 D의 Sources 검색(또는 `npm run build` 뒤 `.next/static` 검색)으로 `OPENROUTER`, `sk-or-`, `sb_secret_`, `service_role` 찾기 | 결과 없음 |
| A42 | 외부인 | 진행 중 대회 화면의 HTML 소스와 Network 응답에서 문항 본문, 자료 글 일부를 검색 | 없음 |
| A43 | 외부인 | `POST /auth/v1/signup {email: "<새 시험 주소>", password: "<시험값>"}` 뒤 그 값으로 토큰 요청 | 로그인 실패(이메일 미확인). 시험 뒤 그 사용자는 대시보드에서 정리 |
| A45 | 외부인 | `/auth/callback?next=https://example.com` 같은 주소로 접속 | 다른 사이트로 이동하지 않음 |
| A48 | 응시자1 | 응시 화면에서 브라우저 시계를 10분 뒤로 바꾸고 답 고르기, 앞으로 바꾸고 지각 뒤 제출 | 판정은 DB 시각 기준. 시계 조작이 결과를 바꾸지 않음 |

---

## 4. 증거 남기기

공고 3.3-5 나.의 기준에 맞춘다. **결과를 문장으로 요약한 것, 파일과 줄 인용, 코드를 다시 읽은 것은 증거가 아니다.**

### 4.1 종류별 방법

| 시험 방법 | 남길 것 | 고치기 전 상태임을 보이는 방법 |
|---|---|---|
| C(터미널 직접 요청) | 명령과 출력 원문을 고치지 않고 저장. 길면 줄인 곳을 「(줄임)」으로 표시 | 같은 터미널에서 시험 직전에 `git log -1 --oneline` 출력 |
| P(배포 앱) | 화면 캡처 | 화면 아래 `build-sha`가 함께 보이게 캡처 |
| P(로컬 앱) | 화면 캡처 | `git log -1 --oneline` 출력을 같은 화면이나 바로 앞뒤 캡처에 |
| D(개발자 도구 콘솔) | 콘솔 화면 캡처 | 로컬이면 `git log -1 --oneline` 캡처, 배포면 `build-sha`가 보이게 |
| M(Supabase MCP) | MCP 호출과 결과가 보이는 대화 화면 캡처 | 세션 이름과 시각을 함께 적음 |
| S(서버 액션 재전송) | 콘솔 화면 캡처 + M 확인 화면 | 배포면 `build-sha`, 로컬이면 `git log -1 --oneline` |

### 4.2 저장 규칙

- 터미널 시험은 시작할 때 `Start-Transcript -Path report\evidence\raw\<날짜>-<시험ID>.txt`로 기록하고, 첫 명령으로 `git log -1 --oneline`을 실행한다. 끝나면 `Stop-Transcript`.
- 캡처 파일 이름: `report\evidence\<시험ID>-<짧은 설명>.png`
- **토큰, 비밀번호, 키가 출력이나 캡처에 나오지 않게 한다.** `Send-Sb`는 토큰을 출력하지 않는다. 혹시 나왔으면 그 파일은 저장소에 넣지 않고 다시 찍는다.
- 실제 사람 이름이 캡처에 나오지 않게 한다(본인 제외).

### 4.3 결과 기록

`docs/test-results.md`에 시험할 때마다 한 줄씩 적는다.

| 날짜 시각 | 커밋(`git log -1 --oneline`) | 시험 ID | 환경(로컬, 배포) | 결과(통과, 실패) | 증거 파일 | 비고 |
|---|---|---|---|---|---|---|

- **실패하면** 고치기 전에 PLAN 0.3절 증거 절차를 따른다. 지금 상태를 커밋하고, 그 실패 출력과 캡처를 위 방법으로 남긴 뒤, 고치고 다시 시험해 고친 커밋 번호를 적는다.
- 클로드가 "통과했다"고 보고한 시험은, 대화 기록에서 실제로 그 시험을 실행한 도구 호출이 있는지 확인한 뒤에 통과로 적는다(공고 3.3-5 주의).
- 리뷰어 에이전트의 지적은 그것만으로 증거가 되지 않는다. 지적마다 이 문서의 해당 시험을 직접 실행해 결과를 붙인다.

### 4.4 시험 시점

| 시점 | 할 시험 |
|---|---|
| PLAN 단계 2, 3 끝 | M으로 하는 트리거, 정책 시험, A01~A04, A44 |
| PLAN 단계 6~11 끝 | 그 단계의 R 시험과 관련 A 시험(로컬) |
| PLAN 단계 15 | 1장 B 전체(배포), 2장 전체, 3장 전체(배포 앱이 쓰는 DB 대상) |
| 마감 전날 | B1~B8을 배포 앱에서 다시 한 번, `build-sha`가 보이는 캡처로 |
