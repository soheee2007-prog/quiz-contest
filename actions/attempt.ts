// 2026-12-08 14:53 KST
"use server";
// 응시 시작과 답 저장(PLAN 단계 8).
// 서버에서 로그인, 역할, 소유자, 시각, 승인 문항 수를 먼저 검사하고, DB 함수가 다시 막는다.
// 응시 번호는 브라우저에서 받지 않는다. 서버가 대회 번호와 로그인한 사용자로 그 사람의 응시를 찾는다.

import { redirect } from "next/navigation";
import { findMyAttempt, UUID } from "@/lib/attempt";
import { getProfile, getUserId } from "@/lib/auth";
import { blocked } from "@/lib/result";
import { createClient } from "@/lib/supabase/server";

export type StartState = { message: string } | null;

export async function startAttempt(_prev: StartState, formData: FormData): Promise<StartState> {
  const contestId = String(formData.get("contest_id") ?? "");
  const message = await start(contestId);
  if (message) return { message };
  redirect(`/contests/${contestId}/attempt`);
}

async function start(contestId: string): Promise<string | null> {
  const userId = await getUserId();
  if (!userId) return "막힘: 로그인이 필요합니다.";
  const profile = await getProfile();
  if (!profile?.role) return "막힘: 역할을 먼저 정해 주세요.";
  if (!UUID.test(contestId)) return "막힘: 대회가 없습니다.";

  const supabase = await createClient();
  const { data: contest } = await supabase
    .from("qz_contests")
    .select("setter_id, starts_at, ends_at")
    .eq("id", contestId)
    .maybeSingle();
  if (!contest) return "막힘: 대회가 없습니다.";
  if (contest.setter_id === userId) return "막힘: 자기가 만든 대회에는 응시할 수 없습니다.";

  // 이미 응시가 있으면 새로 만들지 않고 그 응시로 간다(DB 함수도 같은 응시를 돌려준다).
  if (!(await findMyAttempt(contestId))) {
    const now = Date.now();
    if (!(new Date(contest.starts_at).getTime() <= now && now < new Date(contest.ends_at).getTime())) {
      return "막힘: 지금은 이 대회에 응시할 수 있는 시간이 아닙니다.";
    }
    const { data: count } = await supabase.rpc("qz_approved_count", { contest_id: contestId });
    if (typeof count !== "number" || count < 5 || count > 20) {
      return "막힘: 승인된 문항이 5개 이상 20개 이하일 때만 응시할 수 있습니다.";
    }
  }

  const { error } = await supabase.rpc("qz_start_attempt", { contest_id: contestId });
  if (error) return blocked(error, "응시를 시작하지 못했습니다.");
  return null;
}

// 답 고르기. 화면의 몇 번째 선택지인지(1~4)만 받는다. 원래 번호로 바꾸는 일은 DB 함수가 한다.
// 성공하면 null, 막히면 「막힘: …」 문구를 돌려준다.
export async function saveAnswer(contestId: string, questionId: string, position: number): Promise<string | null> {
  const userId = await getUserId();
  if (!userId) return "막힘: 로그인이 필요합니다.";
  if (!UUID.test(String(contestId)) || !UUID.test(String(questionId))) return "막힘: 요청이 올바르지 않습니다.";
  if (!Number.isInteger(position) || position < 1 || position > 4) return "막힘: 선택지 위치가 올바르지 않습니다.";

  const attempt = await findMyAttempt(contestId);
  if (!attempt) return "막힘: 이 대회에서 시작한 응시가 없습니다.";
  if (attempt.submitted_at) return "막힘: 이미 냈음";

  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_save_response", {
    attempt_id: attempt.id,
    question_id: questionId,
    position,
  });
  if (error) return blocked(error, "답을 저장하지 못했습니다.");
  return null;
}

// 제출(PLAN 단계 9). 답은 받지 않는다. DB 함수가 저장된 답으로 채점하고 submitted_at, 지각, 점수를 정한다.
// 돌려주는 글은 result 상자에 그대로 보인다(「제출」, 「지각」, 「막힘」으로 시작).
export async function submitAnswers(contestId: string): Promise<string> {
  const userId = await getUserId();
  if (!userId) return "막힘: 로그인이 필요합니다.";
  if (!UUID.test(String(contestId))) return "막힘: 요청이 올바르지 않습니다.";

  const attempt = await findMyAttempt(contestId);
  if (!attempt) return "막힘: 이 대회에서 시작한 응시가 없습니다.";
  if (attempt.submitted_at) return "막힘: 이미 냈음";

  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_submit_attempt", { attempt_id: attempt.id });
  if (error) return blocked(error, "제출하지 못했습니다.");
  const { score, is_late } = data as { score: number; is_late: boolean };
  return is_late ? "지각: 제한 시간이 지나 0점으로 처리했습니다." : `제출: ${score}점`;
}

// 화면 이탈 1번 기록(PLAN 단계 11). 횟수는 받지 않고, DB 함수가 정확히 1 올린 새 값을 돌려준다.
// 기록하지 못하면(로그인 없음, 응시 없음, 이미 제출) null을 돌려주고 화면은 조용히 넘어간다.
export async function recordLeave(contestId: string): Promise<number | null> {
  if (!(await getUserId()) || !UUID.test(String(contestId))) return null;
  const attempt = await findMyAttempt(contestId);
  if (!attempt || attempt.submitted_at) return null;

  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_record_leave", { attempt_id: attempt.id });
  if (error || typeof data !== "number") return null;
  return data;
}
