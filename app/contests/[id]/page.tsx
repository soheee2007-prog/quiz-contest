// 2026-12-08 14:15 KST
// 대회 화면(S5). 서버가 보는 사람을 판별해, 그 사람이 볼 수 있는 영역의 데이터만 보낸다(DESIGN 1.1절).
import Link from "next/link";
import { notFound } from "next/navigation";
import { Suspense } from "react";
import ContestInfo from "@/components/contest/ContestInfo";
import { getUserId } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";

export default function ContestPage({ params }: PageProps<"/contests/[id]">) {
  return (
    <>
      <p>
        <Link href="/">← 대회 목록</Link>
      </p>
      <Suspense fallback={<p>불러오는 중입니다.</p>}>
        <Contest params={params} />
      </Suspense>
    </>
  );
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function Contest({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!UUID.test(id)) notFound();

  // 요청이 온 뒤의 로그인 상태로 그린다.
  await getUserId();
  const supabase = await createClient();
  const { data: contest } = await supabase
    .from("qz_contests")
    .select("id, title, starts_at, ends_at")
    .eq("id", id)
    .maybeSingle();
  if (!contest) notFound();

  return <ContestInfo contest={contest} />;
}
