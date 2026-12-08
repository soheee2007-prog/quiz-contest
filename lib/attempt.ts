// 2026-12-08 14:53 KST
// 로그인한 사용자의 그 대회 응시를 찾는다. RLS가 본인 응시(와 그 대회 출제자)에게만 행을 준다.
// "use server" 파일에서 내보내면 브라우저가 부를 수 있는 action이 되므로 여기에 둔다.
import { getUserId } from "./auth";
import { createClient } from "./supabase/server";

export const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export async function findMyAttempt(contestId: string): Promise<{ id: string; submitted_at: string | null } | null> {
  const userId = await getUserId();
  if (!userId || !UUID.test(contestId)) return null;
  const supabase = await createClient();
  const { data } = await supabase
    .from("qz_attempts")
    .select("id, submitted_at")
    .eq("contest_id", contestId)
    .eq("player_id", userId)
    .maybeSingle();
  return data;
}
