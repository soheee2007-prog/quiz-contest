// 2026-12-05 01:58 KST
// 쿠키 세션을 쓰는 서버용 Supabase 클라이언트. 브라우저용 클라이언트는 만들지 않는다(DESIGN 1.2절).
import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
import { cookieOptions } from "./cookie-options";

export async function createClient() {
  const cookieStore = await cookies();

  return createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY!,
    {
      cookieOptions,
      cookies: {
        getAll: () => cookieStore.getAll(),
        setAll(cookiesToSet) {
          try {
            cookiesToSet.forEach(({ name, value, options }) => cookieStore.set(name, value, options));
          } catch {
            // 화면을 그리는 중에는 쿠키를 쓸 수 없다. 세션 갱신은 proxy.ts가 한다.
          }
        },
      },
    },
  );
}
