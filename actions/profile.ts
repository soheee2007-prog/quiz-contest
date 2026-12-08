// 2026-12-08 14:15 KST
"use server";
// 역할과 표시 이름을 한 번 정한다(PLAN 단계 5, DESIGN 4.10절).
// DB도 막는다: RLS(role이 NULL일 때만 고치기), T2(정한 역할 바꾸기 거부).

import { redirect } from "next/navigation";
import { getProfile, getUserId } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";

export async function chooseRole(_prev: string | null, formData: FormData): Promise<string | null> {
  const userId = await getUserId();
  if (!userId) return "막힘: 로그인이 필요합니다.";

  const profile = await getProfile();
  if (profile?.role) return "막힘: 역할은 이미 정했습니다. 바꿀 수 없습니다.";

  const role = formData.get("role");
  if (role !== "setter" && role !== "player") return "막힘: 역할을 골라 주세요.";

  const displayName = String(formData.get("display_name") ?? "").trim();
  if (displayName.length < 1 || displayName.length > 30) {
    return "막힘: 표시 이름은 1자 이상 30자 이하로 적어 주세요.";
  }

  const supabase = await createClient();
  // role이 NULL인 행만 고친다. 그 사이 다른 요청이 역할을 정했으면 0행이 바뀐다.
  const { data, error } = await supabase
    .from("qz_profiles")
    .update({ role, display_name: displayName })
    .eq("user_id", userId)
    .is("role", null)
    .select("user_id");
  if (error || !data?.length) return "막힘: 역할을 저장하지 못했습니다.";

  redirect("/");
}
