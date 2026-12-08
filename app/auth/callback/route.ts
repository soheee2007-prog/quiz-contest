// 2026-12-08 17:01 KST
// 깃허브 인증 뒤 돌아오는 곳(PLAN 단계 13, DESIGN 4.10절). 받은 코드를 로그인 세션으로 바꾼다.
// 역할이 없으면 역할 선택 화면(S3)으로, 있으면 첫 화면으로 보낸다.
// 보내는 곳은 이 앱 안의 정해진 경로뿐이고, 요청 값으로 정하지 않는다(열린 리디렉션 방지).
import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

export async function GET(request: NextRequest) {
  const code = request.nextUrl.searchParams.get("code");
  if (code) {
    const supabase = await createClient();
    const { data, error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error && data.user) {
      const { data: profile } = await supabase
        .from("qz_profiles")
        .select("role")
        .eq("user_id", data.user.id)
        .maybeSingle();
      return NextResponse.redirect(new URL(profile?.role ? "/" : "/onboarding", request.url));
    }
  }
  // 코드가 없거나(깃허브에서 거절) 바꾸지 못하면 첫 화면에서 안내한다.
  return NextResponse.redirect(new URL("/?login=failed", request.url));
}
