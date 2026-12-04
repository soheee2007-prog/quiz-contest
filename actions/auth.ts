// 2026-12-05 01:58 KST
"use server";
// 이메일 로그인과 로그아웃(DESIGN 4.10절)

import { createClient } from "@/lib/supabase/server";

// 실패하면 안내 문구를, 성공하면 null을 돌려준다.
export async function login(_prev: string | null, formData: FormData): Promise<string | null> {
  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithPassword({
    email: String(formData.get("email")),
    password: String(formData.get("password")),
  });

  if (!error) return null;
  // 400: 계정이 없거나 비밀번호가 틀림. 계정이 있는지 드러내지 않게 같은 문구를 쓴다.
  if (error.status === 400) return "막힘: 이메일이나 비밀번호가 맞지 않습니다.";
  return "실패: 지금은 로그인할 수 없습니다. 잠시 뒤 다시 시도해 주세요.";
}

export async function logout() {
  const supabase = await createClient();
  // 이 브라우저의 세션만 끝낸다. 다른 기기의 로그인은 그대로 둔다.
  await supabase.auth.signOut({ scope: "local" });
}
