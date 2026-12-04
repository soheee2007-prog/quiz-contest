-- 2026-12-05 01:23 KST
-- PLAN 단계 3 리뷰 반영

-- 1. qz_responses 직접 읽기 회수
-- choice에는 섞기 전 번호가 들어 있어, 직접 읽으면 섞은 순서를 알 수 있었다(DESIGN 4.2절과 다름).
-- 화면에 필요한 값은 qz_get_attempt(고른 화면 위치)와 qz_my_result(고른 선택지 글)가 준다.
revoke select on public.qz_responses from authenticated;
drop policy qz_responses_select_own on public.qz_responses;

-- 2. 선택지 글은 200자까지
-- 배열이 1번부터 시작하는지도 본다. '[2:5]={…}'처럼 넣으면 choices[1]~[4] 검사를 빠져나가기 때문이다.
alter table public.qz_questions
  add constraint qz_questions_choices_length_check check (
    array_lower(choices, 1) = 1
    and char_length(choices[1]) <= 200
    and char_length(choices[2]) <= 200
    and char_length(choices[3]) <= 200
    and char_length(choices[4]) <= 200
  );
