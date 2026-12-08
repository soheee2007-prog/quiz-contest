// 2026-12-05 01:58 KST
"use server";
// 이메일 로그인과 로그아웃(DESIGN 4.10절)

import { headers } from "next/headers";
import { redirect } from "next/navigation";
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

// 깃허브 로그인 시작(PLAN 단계 13). Supabase가 만든 깃허브 인증 주소로 보낸다.
// 돌아올 주소는 요청의 Origin으로 정하되, 정해 둔 주소(로컬 개발, 이 앱의 배포 주소)만 쓴다.
// 다른 값이 오면 다른 사이트로 보내지 않고 막는다(열린 리디렉션 방지). Supabase의 Redirect URLs가 한 번 더 거른다.
export async function loginWithGithub(): Promise<string | null> {
  const origin = (await headers()).get("origin") ?? "";
  const allowed = ["http://localhost:3000"];
  if (process.env.VERCEL_PROJECT_PRODUCTION_URL) allowed.push(`https://${process.env.VERCEL_PROJECT_PRODUCTION_URL}`);
  if (!allowed.includes(origin)) return "막힘: 이 주소에서는 깃허브 로그인을 시작할 수 없습니다.";

  const supabase = await createClient();
  const { data, error } = await supabase.auth.signInWithOAuth({
    provider: "github",
    options: { redirectTo: `${origin}/auth/callback` },
  });
  if (error || !data.url) return "막힘: 지금은 깃허브 로그인을 시작할 수 없습니다. 잠시 뒤 다시 시도해 주세요.";
  redirect(data.url);
}

export async function logout() {
  const supabase = await createClient();
  // 이 브라우저의 세션만 끝낸다. 다른 기기의 로그인은 그대로 둔다.
  await supabase.auth.signOut({ scope: "local" });
}
