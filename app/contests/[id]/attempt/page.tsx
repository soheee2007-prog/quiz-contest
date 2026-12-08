// 2026-12-08 14:53 KST
// 응시 화면(S6). 서버가 qz_get_attempt로 본인 응시의 문항 순서, 섞은 선택지 글, 이미 고른 답을 받아 그린다.
// 새로 고침하거나 다른 기기로 들어와도 같은 응시를 그대로 이어 본다(DESIGN 4.8절).
// 정답, 근거, 원래 선택지 번호는 함수가 돌려주지 않으므로 HTML에도 없다.
import Link from "next/link";
import { notFound } from "next/navigation";
import { Suspense } from "react";
import AttemptRunner, { type AttemptItem } from "@/components/attempt/AttemptRunner";
import { findMyAttempt, UUID } from "@/lib/attempt";
import { getUserId } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";

export default function AttemptPage({ params }: PageProps<"/contests/[id]/attempt">) {
  return (
    <Suspense fallback={<p>불러오는 중입니다.</p>}>
      <Attempt params={params} />
    </Suspense>
  );
}

type AttemptData = {
  deadline: string;
  now: string;
  leave_count: number;
  submitted: boolean;
  items: AttemptItem[];
};

async function Attempt({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!UUID.test(id)) notFound();

  const back = (
    <p>
      <Link href={`/contests/${id}`}>← 대회 화면</Link>
    </p>
  );

  if (!(await getUserId())) return <>{back}<p>로그인이 필요합니다.</p></>;

  const supabase = await createClient();
  const { data: contest } = await supabase.from("qz_contests").select("title").eq("id", id).maybeSingle();
  if (!contest) notFound();

  const attempt = await findMyAttempt(id);
  if (!attempt) return <>{back}<p>이 대회에서 시작한 응시가 없습니다. 대회 화면에서 응시를 시작해 주세요.</p></>;

  const { data, error } = await supabase.rpc("qz_get_attempt", { attempt_id: attempt.id });
  if (error || !data) return <>{back}<p>응시를 불러오지 못했습니다.</p></>;
  const a = data as AttemptData;
  if (a.submitted) return <>{back}<p>이 응시는 이미 제출했습니다.</p></>;

  return (
    <>
      {back}
      <h2>{contest.title}</h2>
      <AttemptRunner contestId={id} deadline={a.deadline} serverNow={a.now} leaveCount={a.leave_count} items={a.items} />
    </>
  );
}
