// 2026-12-08 14:15 KST
"use server";
// 대회 개최(PLAN 단계 6). 서버에서 한 번 검사하고, DB(RLS, CHECK, T4)가 다시 막는다.

import { redirect } from "next/navigation";
import { getProfile, getUserId } from "@/lib/auth";
import { blocked } from "@/lib/result";
import { createClient } from "@/lib/supabase/server";
import { parseKst } from "@/lib/time";

const MIN_LENGTH_MS = 6 * 60_000;
const MAX_LENGTH_MS = 24 * 3600_000;

// 막혔을 때 칸이 비지 않도록 입력값을 함께 돌려준다(React는 action 뒤 양식을 기본값으로 되돌린다).
export type ContestFormState = { message: string; values: Record<string, string> } | null;

export async function createContest(_prev: ContestFormState, formData: FormData): Promise<ContestFormState> {
  const values = Object.fromEntries(
    ["title", "starts_at", "ends_at", "source_text"].map((k) => [k, String(formData.get(k) ?? "")]),
  );
  const message = await create(formData);
  return { message, values };
}

async function create(formData: FormData): Promise<string> {
  const userId = await getUserId();
  if (!userId) return "막힘: 로그인이 필요합니다.";
  const profile = await getProfile();
  if (profile?.role !== "setter") return "막힘: 출제자만 대회를 열 수 있습니다.";

  const title = String(formData.get("title") ?? "").trim();
  if (title.length < 1 || title.length > 100) return "막힘: 대회 이름은 1자 이상 100자 이하로 적어 주세요.";

  const startsAt = parseKst(String(formData.get("starts_at") ?? ""));
  const endsAt = parseKst(String(formData.get("ends_at") ?? ""));
  if (!startsAt || !endsAt) return "막힘: 시각 형식이 올바르지 않습니다.";
  if (startsAt.getTime() <= Date.now()) return "막힘: 시작 시각은 지금보다 뒤여야 합니다.";
  const length = endsAt.getTime() - startsAt.getTime();
  if (length < MIN_LENGTH_MS || length > MAX_LENGTH_MS) {
    return "막힘: 대회 길이는 6분 이상 24시간 이하여야 합니다.";
  }

  const sourceText = String(formData.get("source_text") ?? "");
  if (sourceText.length > 20000) return "막힘: 자료는 20000자 이하여야 합니다.";

  const supabase = await createClient();
  const { data, error } = await supabase
    .from("qz_contests")
    .insert({
      setter_id: userId,
      title,
      starts_at: startsAt.toISOString(),
      ends_at: endsAt.toISOString(),
    })
    .select("id")
    .single();
  if (error) return blocked(error, "대회를 만들지 못했습니다.");

  // 자료 행은 T4가 빈 글로 만들어 둔다. 자료를 적었으면 채운다.
  if (sourceText.trim()) {
    const { error: sourceError } = await supabase
      .from("qz_contest_sources")
      .update({ source_text: sourceText })
      .eq("contest_id", data.id);
    if (sourceError) return blocked(sourceError, "대회는 만들었지만 자료를 저장하지 못했습니다.");
  }

  redirect(`/contests/${data.id}`);
}
