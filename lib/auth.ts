// 2026-12-05 01:58 KST
// 현재 로그인한 사용자와 프로필을 읽는다.
import { connection } from "next/server";
import { cache } from "react";
import { createClient } from "./supabase/server";

// 로그인하지 않았으면 null. cache()는 한 요청 안에서 같은 확인을 두 번 하지 않게 한다.
export const getUserId = cache(async () => {
  // 토큰 만료는 지금 시각으로 판단하므로, 화면을 미리 만들 때가 아니라 요청이 온 뒤에 확인한다.
  await connection();
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  return data?.claims.sub ?? null;
});

export async function getProfile(): Promise<{
  display_name: string;
  role: "setter" | "player" | null;
} | null> {
  const userId = await getUserId();
  if (!userId) return null;

  const supabase = await createClient();
  const { data, error } = await supabase
    .from("qz_profiles")
    .select("display_name, role")
    .eq("user_id", userId)
    .single();
  if (error) throw error;
  return data;
}
