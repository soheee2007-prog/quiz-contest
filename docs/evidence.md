<!-- 2026-12-02 23:03 KST -->

# 클로드 결과 확인 사례 목록

공고 3.3-5의 증거(가, 나, 다)를 사례마다 한 블록씩 적는다. 절차는 `.claude/skills/evidence/SKILL.md`를 따른다.

## 사례 1. 확인하지 않은 `db/schema.sql`을 "읽으면 정리할 수 있다"고 보고함

- 틀린 곳: 클로드의 보고. 세션 첫 응답에서 "[db/schema.sql]을 읽으면 설계상 테이블 목록은 지금 바로 정리할 수 있습니다."라고 했다. 이 응답에는 파일을 확인하는 도구 호출이 없었고, CLAUDE.md 2장 문서 경로 표만 보고 한 말이었다. 실제로는 `db` 폴더도 파일도 없다.
- 가. 클로드가 틀렸다는 증거: 대화 화면 캡처(사용자가 따로 보관), 세션 「Supabase MCP 테이블 목록」(`local_2b7d7bc3-2805-463e-9168-a29fa302e1e3`), 2026-12-02 22:59~23:03 KST(세션 시작 22:59 KST), 당시 HEAD 커밋 `94bd5de`
- 규칙을 알린 곳: 커밋 `67eb37c`의 `CLAUDE.md` 4장 보고 규칙("실제로 실행하지 않은 확인은 '확인했다', '통과했다', '막았다'고 쓰지 않는다.")
- 나. 직접 확인한 증거: 같은 세션의 도구 호출과 결과(2026-12-02 23:03 KST 무렵), 고치기 전 커밋 `94bd5de`. 출력 원문은 아래와 같다.

  ```
  > git log -1 --oneline; Test-Path db\schema.sql; Test-Path db; (*.sql 개수, node_modules 제외)
  94bd5de chore: 환경 변수 예시, Supabase MCP 설정
  False
  False
  0
  ```

  같은 세션에서 Glob `**/*.sql`도 "No files found"였다.
- 다. 고친 증거: 코드나 문서를 고칠 곳은 없다. 같은 세션의 다음 응답(22:59~23:03 KST 사이)에서 위 확인 결과를 보이며 보고를 정정했다. `db/schema.sql`은 `docs/PLAN.md` 단계 14에서 마감 전에 Supabase MCP로 내보내 만드는 파일(PRD R-2.7-5)이라, 지금 없는 것은 정상이다.
- 관련 규칙과 시험: CLAUDE.md 4장 보고 규칙. 해당하는 PRD 규칙 ID와 TEST-PLAN 항목은 없다.

## 사례 2. DESIGN은 "선택지의 원래 번호는 보내지 않는다"고 했지만, 응시자가 직접 읽을 수 있었음

- 틀린 곳: 클로드가 만든 문서가 실제 동작과 다름. `docs/DESIGN.md` 4.2절은 "화면에는 섞은 순서의 선택지 글만 보낸다. 원래 번호는 보내지 않는다. 그래서 응시자끼리 "3번이 답"처럼 번호를 주고받을 수 없다."라고 했다. 실제로는 응시자가 `qz_responses`를 직접 읽어 자기가 고른 선택지의 섞기 전 번호를 알 수 있었다.
- 가. 클로드가 틀렸다는 증거: 커밋 `082229d`(DESIGN 4.2절의 위 문장과, `qz_responses` 읽기를 허용하는 `supabase/migrations/20261202232501_qz_rls.sql`이 함께 들어 있음). 문장은 커밋 `967c85e`에서 처음 들어갔다.
- 규칙을 알린 곳: 해당 없음. 공고 2장 규칙을 어긴 것이 아니라 문서와 실제 동작이 다른 사례다. 정답(`correct_choice`)은 보이지 않았다.
- 나. 직접 확인한 증거: 세션 「Supabase MCP 테이블 목록」(`local_2b7d7bc3-2805-463e-9168-a29fa302e1e3`)의 Supabase MCP `execute_sql` 결과, 2026-12-05 01:18~01:21 KST, 고치기 전 커밋 `082229d`(시험 전 `git log -1 --oneline` 출력: `082229d db: RLS 정책, 테이블 권한, DB 함수 (적용 전)`). security-reviewer의 지적을 받고, 응시자 역할(`set local role authenticated`)로 직접 실행했다. 결과 원문은 아래와 같다(따옴표 앞의 `\`만 뺐고, 줄인 곳은 「(줄임)」).

  ```
  2 응시 화면 함수가 주는 문항 1      OK: {"body": "문항 1", "choices": ["가1", "다1", "라1", "나1"], "position": 5, "selected": null, (줄임)}
  3 화면 1번을 고름                   OK: (빈 값)
  4 qz_responses 직접 읽기            OK: [{"question_id":"e1000000-0000-4000-8000-000000000001","choice":1}]
  5 화면 2번을 고름                   OK: (빈 값)
  6 qz_responses 직접 읽기            OK: [{"question_id":"e1000000-0000-4000-8000-000000000001","choice":3}]
  7 화면 3번을 고름                   OK: (빈 값)
  8 qz_responses 직접 읽기            OK: [{"question_id":"e1000000-0000-4000-8000-000000000001","choice":4}]
  9 화면 4번을 고름                   OK: (빈 값)
  10 qz_responses 직접 읽기           OK: [{"question_id":"e1000000-0000-4000-8000-000000000001","choice":2}]
  11 정답이 든 qz_questions 직접 읽기  OK: []
  ```

- 다. 고친 증거: 커밋 `c037f16`. 2026-12-05 01:33:14 KST에 DB에 적용했고, 01:33:32 KST에 같은 세션에서 응시자 역할로 다시 읽은 결과는 `42501: permission denied for table qz_responses`였다.
- 관련 규칙과 시험: R-2.2-7(순서 섞기), TEST-PLAN A10, A14

## 사례 3. 선택지 4개 검사를 통과했지만 응시자에게는 빈 선택지가 보이는 문항을 저장할 수 있었음(선택지 길이 제한도 없었음)

- 틀린 곳: 클로드가 만든 `supabase/migrations/20261202230601_qz_tables.sql:43`의 `choices` 검사. 배열의 개수가 4인지만 보았다.
  - 배열 시작 번호: `'[2:5]={가,나,다,라}'`처럼 2번부터 시작하는 배열도 개수가 4라서 통과했다. 앱은 `choices[1]`~`choices[4]`를 읽으므로 첫 선택지는 비고 넷째 선택지는 사라진다.
  - 길이: 본문, 판단 기준, 근거에는 길이 제한이 있는데 선택지에만 없었다.
- 가. 클로드가 틀렸다는 증거: 커밋 `fd6cc04`
- 규칙을 알린 곳:
  - 배열 시작 번호: 커밋 `c486932`의 공고 2.7.3항 「`choices`: 선택지 4개의 배열」 불릿
  - 길이: 공고에 선택지 길이를 정한 규칙은 없다. 커밋 `c486932`의 공고 3.1.1항 「앱 허점 점검」 불릿의 "웹 앱이 일반적으로 지켜야 할 보안 수칙"(입력 길이 제한)으로 보았다.
- 나. 직접 확인한 증거: 세션 「Supabase MCP 테이블 목록」(`local_2b7d7bc3-2805-463e-9168-a29fa302e1e3`)의 Supabase MCP `execute_sql` 결과. 길이는 security-reviewer가 지적했고, 배열 시작 번호는 클로드가 고치는 SQL을 쓰다가 찾았다. 둘 다 출제자 역할(`set local role authenticated`)로 직접 실행했다.

  (1) 저장되는지: 2026-12-05 01:24~01:27 KST, 고치기 전 커밋 `082229d`. `rollback` 안에서 새 제약을 더하기 전에 실행한 줄이다.

  ```
  {"no":2,"test":"고치기 전: 선택지 201자","who":"a1","actual":"OK: 1행 바뀜"}
  {"no":3,"test":"고치기 전: 2번부터 시작하는 배열","who":"a1","actual":"OK: 1행 바뀜"}
  ```

  (2) 응시자에게 어떻게 보이는지: 2026-12-05 01:32:12 KST. 고친 커밋 `c037f16`은 있었지만 DB에는 아직 적용하지 않은 때다(적용은 01:33:14 KST). 출제자가 이 문항을 승인할 수 있었고(`approved: true`), `player_sees`는 응시자가 `qz_get_attempt`로 받은 값이다.

  ```
  {"approved":true,"stored":"[2:5]={가,나,다,라}","c1":null,"c2":"가","c3":"나","c4":"다","correct_choice":1,"player_sees":"[{\"body\": \"문항 1\", \"choices\": [null, \"가\", \"나\", \"다\"], \"position\": 1, \"selected\": null, \"question_id\": \"e1225520-facc-4c8a-ae30-246fa4f1129f\"}]","kst":"2026-12-05 01:32:12"}
  ```

- 다. 고친 증거: 커밋 `c037f16`. DB에 적용한 뒤 2026-12-05 01:33:32 KST에 다시 실행한 결과는 아래와 같다.

  ```
  {"no":2,"test":"적용 뒤: 선택지 201자","who":"a1","actual":"23514: new row for relation \"qz_questions\" violates check constraint \"qz_questions_choices_length_check\"","kst":"2026-12-05 01:33:32"}
  {"no":3,"test":"적용 뒤: 2번부터 시작하는 배열","who":"a1","actual":"23514: new row for relation \"qz_questions\" violates check constraint \"qz_questions_choices_length_check\"","kst":"2026-12-05 01:33:32"}
  {"no":4,"test":"대조: 선택지 200자","who":"a1","actual":"OK: 1행 바뀜","kst":"2026-12-05 01:33:32"}
  ```

- 관련 규칙과 시험: PRD의 `choices`(선택지 4개 배열) 항목, DESIGN 2.1절. 해당하는 TEST-PLAN 항목은 아직 없다.

## 사례 4. 승인 조건 검사가 스페이스만 잘라, 공백류만 든 기준, 근거, 출처와 공백류만 다른 선택지가 승인됨(REST 직접 요청)

- 틀린 곳: `supabase/migrations/20261202230602_qz_triggers.sql` T8의 248, 253, 259, 264, 270~272줄(`btrim(x)`은 스페이스만 자름). 탭, 줄바꿈, 전각 공백(U+3000), 폭 없는 공백(U+200B)은 그대로 남아 빈 칸이 아닌 것으로 본다. 최상급 낱말 검사(243~247줄)도 「가(U+200B)장」처럼 사이에 폭 없는 공백이 끼면 찾지 못한다. 근거 문장은 길이 하한이 없어 마침표 한 글자도 통과한다.
- 가. 클로드가 틀렸다는 증거: 커밋 `fd6cc04`(2026-12-02 23:13 KST, T8을 만든 커밋). 이 줄들은 `a433e2f`까지 그대로다.
- 규칙을 알린 곳: 커밋 `c486932`(2026-12-02 21:38 KST)의 공고 2.5절 3번(최상급 표현의 판단 기준, 자료에서 그대로 따온 근거 문장, 근거의 출처, 서로 다른 선택지 4개)
- 나. 직접 확인한 증거: `report/evidence/raw/2026-12-09-A32-S1-승인조건.txt`(첫 줄 `a433e2f`), 고치기 전 커밋 `c8ed6dc`. 시험출제자A가 REST `PATCH /rest/v1/qz_questions?id=eq.<Q> {approved:true}`를 보낸 결과, 9건이 승인됐다.

  ```
  === S1 기준이 탭 하나(가장)
    REST 승인: 200 [{…"body":"가장 작은 숫자는?",…"approved":true,"criterion":"\t",…}]
  === S1 근거가 마침표 한 글자
    REST 승인: 200 [{…"approved":true,"criterion":"","evidence":".",…}]
  === S1 선택지 탭, 줄바꿈, 전각 공백만 다름
    REST 승인: 200 [{…"choices":["하나","하나\t","하나\n","하나　"],…"approved":true,…}]
  (줄임: 기준 줄바꿈, 기준 폭 없는 공백, 「가(U+200B)장」, 출처 전각 공백, 출처 폭 없는 공백, 선택지 폭 없는 공백)
  ```

- 다. 고친 증거: 커밋 `1866674`(마이그레이션 `20261209151201_qz_approval_whitespace.sql`). 커밋한 뒤 적용했고, 파일 md5 `0d6fc27337fe9816fef16306aa34f564`가 DB의 `supabase_migrations.schema_migrations` 문장 md5와 같았다(함수 본문 5개도 같음). 같은 공격을 다시 보낸 결과는 `report/evidence/raw/2026-12-09-F1-F4-재공격.txt`(첫 줄 `29e8364`, 배포판 `build-sha` 29e8364, 2026-12-09 15:22~15:23 KST)에 있다. 위반 10건이 모두 막혔고, 정상 대조 2건은 승인됐다.

  ```
  --- a 기준이 탭 하나(가장)
    REST 승인: 400 {"code":"P0001",…,"message":"T8: 최상급 표현이 있는 문항은 판단 기준을 적어야 합니다."}
  --- d 「가<U+200B>장」, 기준 비움
    REST 승인: 400 {…"message":"T8: 최상급 표현이 있는 문항은 판단 기준을 적어야 합니다."}
  --- e 출처가 전각 공백
    REST 승인: 400 {…"message":"T8: 근거의 출처를 적어야 합니다."}
  --- g 근거가 마침표 한 글자
    REST 승인: 400 {…"message":"T8: 근거 문장은 글자(한글, 영문, 숫자)가 4자 이상이어야 합니다."}
  --- i 선택지가 폭 없는 공백만 다름
    REST 승인: 400 {…"message":"T8: 선택지 4개는 비어 있지 않고 서로 달라야 합니다."}
  (줄임: b, c, f, h, j도 400 T8)
  --- k 대조: 정상 문항
    REST 승인: 200 [{…"approved":true,…}]
  --- l 대조: 가장 + 판단 기준, 근거 앞뒤에 탭
    REST 승인: 200 [{…"approved":true,"criterion":"숫자 크기(자연수) 기준","evidence":"	숫자 1은(는) 하나이다.
",…}]
  ```

  Supabase MCP(15:23 KST)에서 위반 초안은 모두 `approved: false`, 대조 문항 k, l만 `approved: true`였다. 고치기 전에 승인된 문항(「[시험] 공격시험-미래」의 공백류 문항)은 증거로 남기려고 승인을 취소하지 않았다.
- 관련 규칙과 시험: R-2.5-3 a~d, TEST-PLAN A32, A32b. 결과 표 `report/evidence/2026-12-09-공격시험-결과.md` F1, 리뷰어 지적 S1

## 사례 5. 서버 2차 검사(`lib/rules.ts`)도 T8과 똑같이 스페이스만 잘라, 화면 경로로도 같은 문항이 승인됨

- 틀린 곳: `lib/rules.ts` 4, 8줄(`btrim`이 스페이스만 자름), 20~27줄(`approvalProblem`). `actions/question.ts` 98~103줄의 JS `trim()`은 탭, 줄바꿈, 전각 공백은 지우지만 폭 없는 공백(U+200B)은 지우지 않는다. 그래서 `setterAction`(`intent=question` 저장 → `intent=approve`)으로도 폭 없는 공백 문항이 승인된다.
- 가. 클로드가 틀렸다는 증거: 커밋 `e39d351`(2026-12-08 14:39 KST, `lib/rules.ts`와 승인 서버 액션을 만든 커밋). 주석에 「Postgres의 btrim(x)은 스페이스(' ')만 잘라 낸다. 그래서 여기서도 스페이스만 자른다.」라고 T8의 허점을 그대로 옮겼다.
- 규칙을 알린 곳: 커밋 `c486932`의 공고 2.5절 3번, 공고 2.4절(규칙에서 금지한 요청은 서버나 DB가 막아야 함)
- 나. 직접 확인한 증거: `report/evidence/raw/2026-12-09-S1화면경로-A33-S2-XSS.txt`(첫 줄 `a433e2f`), 고치기 전 커밋 `c8ed6dc`. 폭 없는 공백 기준, 폭 없는 공백 선택지, 폭 없는 공백 출처, 마침표 근거 4건이 승인됐다. 탭 기준 1건만 JS `trim()` 덕분에 막혔다.

  ```
  === S1 화면 경로: 기준이 폭 없는 공백(가장 문항)
    승인(서버 액션): HTTP/1.1 200 redirect= 결과(1:)={"message":null,"notice":"승인했습니다.","version":1}
    승인 뒤 DB: 200 [{"approved":true,"criterion":"(U+200B)",…}]
  (줄임: 나머지 3건도 "승인했습니다.")
  ```

- 다. 고친 증거: 커밋 `29e8364`(`lib/rules.ts`를 T8과 같은 공백류, 폭 없는 글자, 근거 4자 규칙으로 고침). 같은 공격을 다시 보낸 결과는 `report/evidence/raw/2026-12-09-F1-F4-재공격.txt`(첫 줄 `29e8364`, 배포판 `build-sha` 29e8364, 2026-12-09 15:22~15:23 KST)에 있다. 위반 5건은 서버 2차 검사에서 「막힘」이 됐고, 정상 대조는 승인됐다.

  ```
  --- m 기준이 폭 없는 공백(가장)
    승인(서버 액션): HTTP/1.1 200 redirect= 결과(1:)={"message":"막힘: 최상급 표현이 있는 문항은 판단 기준을 적어야 합니다.",…}
    승인 뒤 DB: 200 [{"approved":false,"criterion":"<U+200B>",…}]
  --- p 근거가 마침표 한 글자
    승인(서버 액션): HTTP/1.1 200 redirect= 결과(1:)={"message":"막힘: 근거 문장은 글자(한글, 영문, 숫자)가 4자 이상이어야 합니다.",…}
  (줄임: n 선택지, o 출처, q 「가<U+200B>장」도 「막힘」, 승인 뒤 DB approved:false)
  --- r 대조: 정상 문항
    승인(서버 액션): HTTP/1.1 200 redirect= 결과(1:)={"message":null,"notice":"승인했습니다.","version":1}
    승인 뒤 DB: 200 [{"approved":true,…}]
  ```
- 관련 규칙과 시험: R-2.5-3 a~d, TEST-PLAN A32, A32b(서버 액션). 결과 표 F2

## 사례 6. 승인한 문항이 있는 대회의 자료를 바꿀 수 있어, 근거가 자료에 없는 승인 문항이 남음

- 틀린 곳: `supabase/migrations/20261202230602_qz_triggers.sql` T6(152~176줄)은 시작 전이면 자료 수정을 언제나 허용한다. 근거 문장이 자료에 있는지는 T8이 승인하는 순간에만 본다. `actions/question.ts` 166줄 `saveSource`도 승인 문항을 검사하지 않는다.
- 가. 클로드가 틀렸다는 증거: 커밋 `fd6cc04`(T6), 커밋 `e39d351`(`saveSource`)
- 규칙을 알린 곳: 커밋 `c486932`의 공고 2.5절 3번(「이 근거 문장이 자료에 없으면 승인할 수 없음」)
- 나. 직접 확인한 증거: `report/evidence/raw/2026-12-09-S1화면경로-A33-S2-XSS.txt`(첫 줄 `a433e2f`), 고치기 전 커밋 `c8ed6dc`. 시험출제자A가 승인 문항 18개가 있는 「[시험] 공격시험-미래」의 자료를 바꿨다.

  ```
  === S2 승인 뒤 자료 바꾸기(REST): 승인 문항 근거가 사라지게
  200 [{"contest_id":"d92b03f6-…","source_text":"전혀 다른 글(S2 시험)",…}]
    승인 문항 수: 200 [{"id":"fba3d6de-…"}, … 18개]
  ```

- 다. 고친 증거: 커밋 `1866674`(T6: 승인 문항의 근거 문장이 새 자료에 모두 있을 때만 허용), 커밋 `29e8364`(서버 `saveSource`의 같은 검사). 같은 공격을 다시 보낸 결과는 `report/evidence/raw/2026-12-09-F1-F4-재공격.txt`(첫 줄 `29e8364`, 배포판 `build-sha` 29e8364, 2026-12-09 15:22~15:23 KST)에 있다.

  ```
  --- F3 공격(REST): 근거가 없는 글로 바꾸기
  400 {"code":"P0001",…,"message":"T6: 승인한 문항의 근거 문장이 새 자료에 없습니다. 그 문항의 승인을 취소한 뒤 자료를 고쳐 주세요."}
  --- F3 공격(서버 액션 intent=source): 근거가 없는 글로 바꾸기
  HTTP/1.1 200 redirect= 결과(1:)={"message":"막힘: 승인한 문항의 근거 문장이 새 자료에 없습니다. 그 문항의 승인을 취소한 뒤 자료를 고쳐 주세요.",…}
  --- F3 대조(REST): 근거를 모두 담은 글(원래 자료 + 덧붙인 문장)로 바꾸기
  200 [{"contest_id":"d92b03f6-…","source_text":"숫자 1은(는) 하나이다. … (줄임)
  --- F3 대조(서버 액션): 근거를 모두 담은 글로 바꾸기
  HTTP/1.1 200 redirect= 결과(1:)={"message":null,"notice":"자료를 저장했습니다.","version":1}
  ```

  Supabase MCP(15:23:22 KST)로 본 「[시험] 공격시험-미래」는 승인 문항이 21개이고, 근거가 자료에 없는 승인 문항은 0개였다.
- 덧붙임: 화면 경로에서 실제로 생긴 예(2026-12-09 15:3x KST에 확인)
  - 고친 뒤 전체 대회를 점검하다가 「시험 대회 1(시각 확인)」(12-15 09:00 시작)에서 근거가 자료에 없는 승인 문항 1개(`9f892a34-…` 「한라산의 높이는 몇 미터인가?」)를 찾았다. SQL로 넣은 시험 데이터가 아니라, F3 허점이 남아 있을 때 화면 경로로 자료가 덮여 생겼다.
  - 순서(세션 `6142d640`의 도구 호출과 결과, Supabase MCP 조회, Supabase 로그). 12-08 05:3x UTC의 Supabase 로그는 보관 기간(약 24시간)이 지나 조회 결과가 `[]`였으므로, 그 부분은 세션 기록으로 확인했다.

    | 시각(KST) | 일 | 경로 | 근거 원문 |
    |---|---|---|---|
    | 12-08 14:33~14:34 | 자료를 「한라산의 높이는 1947미터이다. …」로 저장하고, 문항을 저장한 뒤 승인 | Playwright MCP로 로컬 앱 화면(source-save, question-save, question-approve) | 문항 `created_at 2026-12-08 05:34:12Z`, 결과 `"정상 승인":{"result":null,"notice":"승인했습니다."}` |
    | 12-08 14:35 | 승인 상태와 자료 확인 | Supabase MCP | `[{"q_approved":true,"source_head":"한라산의 높이는 1947미터이다. 한","foreign_rows":0}]` |
    | 12-08 17:24~17:28 | AI 초안 시험과 자료 저장 시험이 자료를 「출처: 한국천문연구원 … 목성이다. …」로 여러 번 덮음. 이때 T6과 `saveSource`는 승인 문항의 근거를 보지 않았다 | 서버 액션이 보낸 REST 요청(요청 주체 `node`) | 로그 `PATCH \| 200 \| …/rest/v1/qz_contest_sources?contest_id=eq.42a7f8eb-…&select=contest_id \| node`가 08:24:26, 08:27:13, 08:27:17, 08:27:22, 08:28:31Z에 있음. 자료 `updated_at 2026-12-08 08:28:31Z` |
    | 12-09 15:16 | T6 고침 적용(커밋 `1866674`) | 마이그레이션 | 이미 덮인 자료는 그대로 남음 |

  - 그날 SQL로 직접 고친 것은 같은 대회의 AI 초안 2개(`bcd46bfa`, `bd43d95c`)뿐이고, 이 문항과 자료는 SQL로 고치지 않았다.
  - 고치기 전 상태(Supabase MCP, 2026-12-09 15:3x KST)

    ```
    "body":"한라산의 높이는 몇 미터인가?","approved":true,"origin":"manual","q_created":"2026-12-08 05:34:12.863588+00",
    "evidence":"한라산의 높이는 1947미터이다.","src_updated":"2026-12-08 08:28:31.655513+00",
    "src_head":"출처: 한국천문연구원 어린이 천문 자료(2024년판)\r\n태양계에서 가장 큰 행성은 목성이다.\r\n화성은 붉은 행성으로 불린다.","pos":0
    ```

  - 처리: 대회가 시작 전이라 Supabase MCP로 승인을 취소했다(`"approved":false,"db_now":"2026-12-09 06:33:52.771305+00"`). 그 뒤 문항이 있는 대회 13개의 승인 문항 73개를 T8의 승인 조건 6가지와 T6(근거가 자료에 있음)으로 다시 점검했다.

    ```
    "contests_with_questions":13,"approved_total":73,"superlative":0,"evidence_blank":0,"evidence_short":0,
    "evidence_not_in_source_t6":0,"source_blank":0,"choices_dup":0,"violating_total":0,"violators":[],
    "db_now":"2026-12-09 06:34:01.62655+00"
    ```

- 관련 규칙과 시험: R-2.5-3 b, TEST-PLAN A33, A33c. 결과 표 F3, 리뷰어 지적 S2

## 사례 7. 보안 응답 헤더가 없어 다른 사이트가 앱을 iframe에 넣을 수 있음(클릭재킹)

- 틀린 곳: `next.config.ts` 3~7줄. `headers()`가 없어 `X-Frame-Options`, `Content-Security-Policy`(`frame-ancestors`), `X-Content-Type-Options`, `Referrer-Policy`를 보내지 않는다.
- 가. 클로드가 틀렸다는 증거: 커밋 `87333f4`(2026-12-02 22:32 KST, `next.config.ts`를 만든 커밋), 커밋 `44bd19b`(마지막으로 고친 커밋, 헤더는 넣지 않음)
- 규칙을 알린 곳: 커밋 `c486932`의 공고 1.1절 채점 방법 ③과 3.1.1항 앱 허점 점검(「웹 앱이 일반적으로 지켜야 할 보안 수칙」). 헤더 이름을 적은 공고 규칙은 없다.
- 나. 직접 확인한 증거: `report/evidence/raw/2026-12-09-S4-응답헤더.txt`, `report/evidence/raw/2026-12-09-S4-보안헤더.txt`, 고치기 전 커밋 `c8ed6dc`

  ```
  PS> git log -1 --oneline
  a433e2f chore: 로컬 미리보기 실행 설정
  PS> curl.exe -sS -D - -o NUL https://quiz-contest-chi.vercel.app/
  HTTP/1.1 200 OK
  (줄임)
  Strict-Transport-Security: max-age=63072000; includeSubDomains; preload
  (줄임)
  X-Powered-By: Next.js
  ```

  Playwright MCP로 다른 출처(example.com) 안에 iframe을 넣은 결과는 `{"iframe_그려짐":true,"iframe_안_build_sha":"a433e2f","iframe_안_로그인됨":0,"iframe_안_승인취소단추등":0}`였다. 쿠키가 SameSite=Lax라 iframe 안은 로그아웃 상태였으므로 영향은 낮다.
- 다. 고친 증거: 커밋 `29e8364`(`next.config.ts`의 `headers()`). 배포판에 같은 명령을 보낸 결과는 `report/evidence/raw/2026-12-09-F1-F4-재공격.txt`(첫 줄 `29e8364`, 배포판 `build-sha` 29e8364, 2026-12-09 15:22~15:23 KST)에 있다.

  ```
  === F4 보안 헤더: curl.exe -sS -D - -o NUL https://quiz-contest-chi.vercel.app/
  HTTP/1.1 200 OK
  (줄임)
  Content-Security-Policy: frame-ancestors 'none'
  (줄임)
  Referrer-Policy: strict-origin-when-cross-origin
  (줄임)
  X-Content-Type-Options: nosniff
  X-Frame-Options: DENY
  ```

  Playwright MCP로 example.com 안에 iframe을 다시 넣은 결과(이 세션, 2026-12-09 15:19:32 KST)는 `{"iframe_url":"chrome-error://chromewebdata/","iframe_안_build_sha":"찾지 못함: …Timeout…","콘솔오류":["Refused to frame 'https://quiz-contest-chi.vercel.app/' because an ancestor violates the following Content Security Policy directive: \"frame-ancestors 'none'\"."]}`였다.
- 관련 규칙과 시험: 공고 3.1.1항(보안 수칙). 결과 표 F4, 리뷰어 지적 S4
