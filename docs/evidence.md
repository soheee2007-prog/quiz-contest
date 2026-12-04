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
