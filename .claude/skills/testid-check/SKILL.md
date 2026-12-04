---
name: testid-check
description: 퀴즈 대회 앱의 화면마다 공고 2.6절 채점용 표지(data-testid)가 철자, 위치, 보이는 조건대로 붙어 있는지 점검하는 절차. 화면을 새로 만들거나 고친 뒤, 배포 직후, 마감 전에 쓴다.
---
<!-- 2026-12-02 22:22 KST -->

# 표지 점검 절차

채점 프로그램은 `data-testid`로 화면 요소를 찾는다. 철자 하나가 틀리면 그 뒤의 시험이 모두 실패한다(공고 3.2-5). 기준 목록은 `docs/PRD.md` 5장(45개 표지와 놓일 화면, 보이는 조건)이다.

## 1. 점검할 화면과 계정

아래 화면마다 따로 점검한다. 같은 화면도 보는 사람에 따라 표지가 달라진다.

| 화면 | 계정, 상태 | 있어야 할 표지(PRD 5장 기준) |
|---|---|---|
| S1 `/` | 외부인 | `login-email`, `login-password`, `login-submit`, `login-github`, `contest-link`(대회가 있을 때), `build-sha`, `submitter` |
| S1 `/` | 출제자 | `contest-link`(대회가 있을 때), `contest-new`, `logout`, `build-sha`, `submitter`(로그인 칸은 없음) |
| S4 `/contests/new` | 출제자 | `contest-title`, `contest-starts`, `contest-ends`, `contest-save` |
| S5 시작 전 | 그 대회 출제자 | `source-text`, `source-save`, `ai-draft`, `question-body`, `question-choice-1`~`4`, `question-correct`, `question-criterion`, `question-evidence`, `question-evidence-source`, `question-save`, `question-approve`(미승인 초안마다) |
| S5 진행 중 | 응시자, 응시 전 | `start-attempt`, `leaderboard-row`(행이 있을 때) |
| S5 진행 중 | 응시자, 응시 중 | `start-attempt` **없음**(이어 풀기 링크에는 표지 없음) |
| S5 제출 뒤 | 응시자 | `my-answers`, `my-score`, `my-answer-row`, `my-choice`. 공개 시각 뒤에만 `correct-choice` |
| S5 | 그 대회 출제자 | `leave-count`(응시마다) |
| S5 | 외부인 | `leaderboard-row`, `rank`, `name`, `score`, `elapsed` |
| S6 응시 화면 | 응시자 | `attempt-question`(문항마다), `answer-choice`(문항마다 4개), `submit-answers` |
| 동작 뒤 | 해당 계정 | `result`(첫 낱말 「제출」, 「지각」, 「막힘」, 「실패」) |

- `my-answers-link`, `leaderboard-link`, 「응시 목록」 링크는 이 앱에 **없어야 한다**. 내 답안, 순위표, 응시 목록이 대회 화면 안에 있기 때문이다(PRD 3.1절).

## 2. 화면마다 할 일

1. 화면을 연다. 배포 앱이면 화면 아래 `build-sha`가 보이는 상태로 둔다.
2. 브라우저 개발자 도구 Console에 공고 2.6.11항의 점검 코드를 **공고 원문 그대로** 붙여 넣고 실행한다. 코드를 고치거나 줄이지 않는다.
   - Playwright MCP로 할 때는 같은 코드를 페이지에서 실행하고, 결과 문자열을 그대로 보고한다.
3. 결과의 ② 줄(공고에 없는 이름)이 0개인지 본다. 있으면 철자 오류다.
4. ① 줄에 1절 표의 "있어야 할 표지"가 모두 있는지 하나씩 대조한다.
5. "없어야 할 표지"가 ①에 없는지 본다(예: 응시 중 `start-attempt`, 공개 전 `correct-choice`, 승인한 문항의 `question-approve`).
6. 개수와 내용도 본다.
   - `answer-choice`는 문항마다 4개인가.
   - `question-approve`는 미승인 초안 수와 같은가.
   - `rank`, `score`, `elapsed` 요소의 글이 숫자만인가(`^\d+$`). 「3점」, 「3/5」는 틀림.
   - 공개 시각 전 `my-answer-row` 안에 「정답」, 「오답」, 「맞음」, 「틀림」, ✓가 없는가.
   - `submitter`가 「1927 김소희」이고, `build-sha`가 7자리인가.

## 3. 기록

- 화면마다 콘솔 결과 캡처를 남긴다. 배포면 `build-sha`가 함께 보이게, 로컬이면 `git log -1 --oneline` 출력을 앞뒤 캡처에 남긴다(`evidence` 스킬).
- 결과를 `docs/test-results.md`에 R-2.6-1, R-2.6-13 항목으로 적는다.
- 빠지거나 틀린 표지를 찾으면, 고치기 전에 `evidence` 스킬의 절차를 먼저 따른다.

## 4. 주의

- 점검 코드는 표지 이름만 확인한다. 통과해도 채점 통과를 뜻하지 않는다(공고 2.6.11). 동작은 `docs/TEST-PLAN.md`로 시험한다.
- 실제로 화면을 열고 코드를 실행하지 않았다면 "점검했다"고 쓰지 않는다.
