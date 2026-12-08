// 2026-12-08 14:15 KST
// 대회 화면(S5). 서버가 보는 사람을 판별해, 그 사람이 볼 수 있는 영역의 데이터만 보낸다(DESIGN 1.1절).
import Link from "next/link";
import { notFound } from "next/navigation";
import { Suspense } from "react";
import AttemptButton from "@/components/contest/AttemptButton";
import AttemptList from "@/components/contest/AttemptList";
import ContestInfo from "@/components/contest/ContestInfo";
import Leaderboard from "@/components/contest/Leaderboard";
import MyAnswers from "@/components/contest/MyAnswers";
import SetterPanel from "@/components/contest/SetterPanel";
import { findMyAttempt } from "@/lib/attempt";
import { getProfile, getUserId } from "@/lib/auth";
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

  const userId = await getUserId();
  const supabase = await createClient();
  const { data: contest } = await supabase
    .from("qz_contests")
    .select("id, setter_id, title, starts_at, ends_at")
    .eq("id", id)
    .maybeSingle();
  if (!contest) notFound();

  const isOwner = userId !== null && contest.setter_id === userId;
  const started = new Date(contest.starts_at).getTime() <= now();

  return (
    <>
      <ContestInfo contest={contest} />
      {isOwner && (started ? <StartedNotice /> : <SetterArea contestId={contest.id} />)}
      {isOwner && <AttemptList contestId={contest.id} />}
      {!isOwner && <AttemptArea contest={contest} loggedIn={userId !== null} />}
      <Leaderboard contestId={contest.id} />
    </>
  );
}

// 응시 영역(S5-d). 응시가 없으면 start-attempt, 제출 전 응시가 있으면 표지 없는 「이어 풀기」 링크.
async function AttemptArea({
  contest,
  loggedIn,
}: {
  contest: { id: string; starts_at: string; ends_at: string };
  loggedIn: boolean;
}) {
  if (!loggedIn) return <p>로그인하면 이 대회에 응시할 수 있습니다.</p>;
  const profile = await getProfile();
  if (!profile?.role) {
    return (
      <p>
        응시하려면 먼저 <Link href="/onboarding">역할을 정해 주세요</Link>.
      </p>
    );
  }

  const attempt = await findMyAttempt(contest.id);
  if (attempt?.submitted_at) return <MyAnswers contestId={contest.id} endsAt={contest.ends_at} />;
  if (attempt) {
    return (
      <p>
        <Link href={`/contests/${contest.id}/attempt`}>이어 풀기</Link>
      </p>
    );
  }

  const t = now();
  if (t < new Date(contest.starts_at).getTime()) return <p>대회가 시작되면 응시할 수 있습니다.</p>;
  if (t >= new Date(contest.ends_at).getTime()) return <p>대회가 끝나 새로 응시할 수 없습니다.</p>;
  return <AttemptButton contestId={contest.id} />;
}

// 서버 시각(밀리초). 화면 표시용 판단이고, 최종 판정은 DB의 now()가 한다.
function now() {
  return Date.now();
}

function StartedNotice() {
  return <p>대회가 시작되어 자료와 문항을 더 고칠 수 없습니다.</p>;
}

// 그 대회 출제자에게만 자료, 문항(정답, 근거 포함)을 읽어 보낸다. RLS도 출제자에게만 행을 준다.
async function SetterArea({ contestId }: { contestId: string }) {
  const supabase = await createClient();
  const [{ data: source }, { data: questions }] = await Promise.all([
    supabase.from("qz_contest_sources").select("source_text").eq("contest_id", contestId).maybeSingle(),
    supabase
      .from("qz_questions")
      .select("id, body, choices, correct_choice, criterion, evidence, evidence_source, approved")
      .eq("contest_id", contestId)
      .order("created_at"),
  ]);
  return <SetterPanel contestId={contestId} sourceText={source?.source_text ?? ""} questions={questions ?? []} />;
}
