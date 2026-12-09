// 2026-12-08 14:15 KST
"use server";
// 출제 영역의 모든 요청(PLAN 단계 7, 12): 자료 저장, AI 초안, 문항 저장, 승인, 승인 취소, 삭제.
// 한 action이 intent로 나눠 처리한다. 화면의 result 상자가 하나만 생기게 하려는 것이다.
// 서버에서 로그인, 대회 소유자, 시작 전인지를 검사하고, DB(RLS, T6~T9)가 다시 막는다.

import { refresh } from "next/cache";
import { getUserId } from "@/lib/auth";
import { blocked } from "@/lib/result";
import { draftQuestions } from "@/lib/ai";
import { approvalProblem, wsTrim } from "@/lib/rules";
import { createClient } from "@/lib/supabase/server";

export type SetterState = {
  message: string | null; // result 상자 문구(「막힘: …」). 성공하면 null
  notice: string | null; // 성공 안내(result 표지 없이 보임)
  values?: Record<string, string>; // 문항 저장이 막혔을 때 칸을 다시 채울 값
  version: number; // 문항 양식을 비우거나 다시 채우는 데 쓰는 번호
} | null;

const QUESTION_FIELDS = [
  "body", "choice_1", "choice_2", "choice_3", "choice_4", "correct", "criterion", "evidence", "evidence_source",
];

export async function setterAction(prev: SetterState, formData: FormData): Promise<SetterState> {
  const version = (prev?.version ?? 0) + 1;
  const intent = String(formData.get("intent") ?? "");
  const result = await handle(intent, formData);
  if (typeof result === "string") {
    const values =
      intent === "question"
        ? Object.fromEntries(QUESTION_FIELDS.map((k) => [k, String(formData.get(k) ?? "")]))
        : prev?.values;
    // AI 초안은 실패해도 자료는 먼저 저장했으므로, 자료 칸이 저장된 글로 보이게 화면을 다시 그린다.
    if (intent === "ai") refresh();
    return { message: result, notice: null, values, version };
  }
  refresh();
  return { message: null, notice: result.notice, version };
}

async function handle(intent: string, formData: FormData): Promise<string | { notice: string }> {
  const userId = await getUserId();
  if (!userId) return "막힘: 로그인이 필요합니다.";

  const contestId = String(formData.get("contest_id") ?? "");
  const supabase = await createClient();
  const { data: contest } = await supabase
    .from("qz_contests")
    .select("id, setter_id, starts_at")
    .eq("id", contestId)
    .maybeSingle();
  if (!contest) return "막힘: 대회가 없습니다.";
  if (contest.setter_id !== userId) return "막힘: 자기가 만든 대회의 문항만 다룰 수 있습니다.";
  if (new Date(contest.starts_at).getTime() <= Date.now()) {
    return "막힘: 시작한 대회는 자료와 문항을 고칠 수 없습니다.";
  }

  const questionId = String(formData.get("question_id") ?? "");

  switch (intent) {
    case "source": {
      const problem = await saveSource(contest.id, String(formData.get("source_text") ?? ""));
      if (problem) return problem;
      return { notice: "자료를 저장했습니다." };
    }

    // AI 초안(PLAN 단계 12). 자료 칸의 지금 글을 먼저 저장하고, 그 글로 초안을 만든다(공고 2.6.4 ai-draft).
    // 만든 초안은 origin 'ai'로 넣으며 T7 때문에 언제나 미승인이다. 승인할 때 승인 조건 4가지를 똑같이 검사한다.
    case "ai": {
      const sourceText = String(formData.get("source_text") ?? "");
      const problem = await saveSource(contest.id, sourceText);
      if (problem) return problem;
      if (sourceText.trim() === "") return "실패: 자료가 비어 있습니다. 아래 「문항 넣기」 칸에 문항을 직접 넣어 주세요.";

      const failed = "실패: AI 초안을 만들지 못했습니다. 아래 「문항 넣기」 칸에 문항을 직접 넣어 주세요.";
      const drafts = await draftQuestions(sourceText);
      if (!drafts) return failed;
      const { error } = await supabase.from("qz_questions").insert(
        drafts.map((d) => ({
          contest_id: contest.id,
          body: d.body,
          choices: d.choices,
          correct_choice: d.correct,
          criterion: d.criterion,
          evidence: d.evidence,
          evidence_source: d.evidence_source,
          origin: "ai",
        })),
      );
      if (error) return failed;
      return {
        notice: `AI 초안 ${drafts.length}개를 만들었습니다. 승인하기 전에 판단 기준, 근거 문장, 근거의 출처를 확인해 주세요.`,
      };
    }

    case "question": {
      const body = String(formData.get("body") ?? "").trim();
      const choices = [1, 2, 3, 4].map((n) => String(formData.get(`choice_${n}`) ?? "").trim());
      const correct = Number(formData.get("correct"));
      const criterion = String(formData.get("criterion") ?? "").trim();
      const evidence = String(formData.get("evidence") ?? "").trim();
      const evidenceSource = String(formData.get("evidence_source") ?? "").trim();
      if (body.length < 1 || body.length > 1000) return "막힘: 본문은 1자 이상 1000자 이하로 적어 주세요.";
      if (choices.some((c) => c.length < 1 || c.length > 200)) {
        return "막힘: 선택지 4개를 모두 200자 이하로 적어 주세요.";
      }
      if (![1, 2, 3, 4].includes(correct)) return "막힘: 정답은 1~4 가운데 하나를 골라 주세요.";
      if (criterion.length > 1000 || evidence.length > 2000 || evidenceSource.length > 500) {
        return "막힘: 판단 기준, 근거 문장, 근거의 출처가 너무 깁니다.";
      }
      // approved는 보내지 않는다. 보내도 T7이 언제나 false로 넣는다(초안).
      const { error } = await supabase.from("qz_questions").insert({
        contest_id: contest.id,
        body,
        choices,
        correct_choice: correct,
        criterion,
        evidence,
        evidence_source: evidenceSource,
        origin: "manual",
      });
      if (error) return blocked(error, "문항을 저장하지 못했습니다.");
      return { notice: "문항을 초안으로 저장했습니다. 아래 초안 목록에서 승인해 주세요." };
    }

    case "approve": {
      const { data: q } = await supabase
        .from("qz_questions")
        .select("body, choices, criterion, evidence, evidence_source, approved")
        .eq("id", questionId)
        .eq("contest_id", contest.id)
        .maybeSingle();
      if (!q) return "막힘: 문항이 없습니다.";
      if (q.approved) return "막힘: 이미 승인한 문항입니다.";
      const { data: source } = await supabase
        .from("qz_contest_sources")
        .select("source_text")
        .eq("contest_id", contest.id)
        .maybeSingle();
      const problem = approvalProblem(q, source?.source_text ?? "");
      if (problem) return `막힘: ${problem}`;
      return await setApproved(questionId, contest.id, true);
    }

    case "unapprove":
      return await setApproved(questionId, contest.id, false);

    case "delete": {
      const { data, error } = await supabase
        .from("qz_questions")
        .delete()
        .eq("id", questionId)
        .eq("contest_id", contest.id)
        .select("id");
      if (error) return blocked(error);
      if (!data?.length) return "막힘: 문항을 지우지 못했습니다.";
      return { notice: "문항을 지웠습니다." };
    }

    default:
      return "막힘: 알 수 없는 요청입니다.";
  }
}

async function saveSource(contestId: string, sourceText: string): Promise<string | null> {
  if (sourceText.length > 20000) return "막힘: 자료는 20000자 이하여야 합니다.";
  const supabase = await createClient();
  // 승인한 문항의 근거 문장이 새 자료에 모두 그대로 있어야 한다(T6와 같은 검사).
  const { data: approved } = await supabase
    .from("qz_questions")
    .select("evidence")
    .eq("contest_id", contestId)
    .eq("approved", true);
  if (approved?.some((q) => !sourceText.includes(wsTrim(q.evidence)))) {
    return "막힘: 승인한 문항의 근거 문장이 새 자료에 없습니다. 그 문항의 승인을 취소한 뒤 자료를 고쳐 주세요.";
  }
  const { data, error } = await supabase
    .from("qz_contest_sources")
    .update({ source_text: sourceText })
    .eq("contest_id", contestId)
    .select("contest_id");
  if (error) return blocked(error);
  if (!data?.length) return "막힘: 자료를 저장하지 못했습니다.";
  return null;
}

async function setApproved(questionId: string, contestId: string, approved: boolean) {
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("qz_questions")
    .update({ approved })
    .eq("id", questionId)
    .eq("contest_id", contestId)
    .select("id");
  if (error) return blocked(error);
  // RLS에 걸리면 오류 없이 0행이 바뀐다.
  if (!data?.length) return "막힘: 문항을 바꾸지 못했습니다.";
  return { notice: approved ? "승인했습니다." : "승인을 취소했습니다." };
}
