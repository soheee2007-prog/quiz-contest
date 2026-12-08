// 2026-12-02 22:30 KST
// 첫 화면(S1). 로그인 전에는 로그인 칸, 로그인 뒤에는 내 이름과 역할을 보인다.
// 아래에 대회 목록을 둔다(외부인도 봄). 출제자에게는 대회 열기 링크(contest-new)를 보인다.
import Link from "next/link";
import { Suspense } from "react";
import LoginForm from "@/components/LoginForm";
import { getProfile, getUserId } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";
import { formatKst } from "@/lib/time";

const ROLE_NAMES = { setter: "출제자", player: "응시자" };

export default function Home({ searchParams }: PageProps<"/">) {
  return (
    <>
      <h1>퀴즈 대회</h1>
      <Suspense fallback={<p>불러오는 중입니다.</p>}>
        <LoginFailed searchParams={searchParams} />
        <Account />
        <ContestList />
      </Suspense>
    </>
  );
}

// 깃허브 인증에서 돌아왔지만 로그인하지 못했을 때(/auth/callback이 ?login=failed로 보냄)
async function LoginFailed({ searchParams }: { searchParams: PageProps<"/">["searchParams"] }) {
  if ((await searchParams).login !== "failed") return null;
  return <p role="alert">깃허브 로그인을 마치지 못했습니다. 다시 시도해 주세요.</p>;
}

async function Account() {
  const profile = await getProfile();
  if (!profile) return <LoginForm />;
  if (!profile.role) {
    return (
      <p>
        {profile.display_name}님, 먼저 <Link href="/onboarding">역할을 정해 주세요</Link>.
      </p>
    );
  }

  return (
    <>
      <p>
        {profile.display_name} ({ROLE_NAMES[profile.role]})
      </p>
      {profile.role === "setter" && (
        <p>
          <Link data-testid="contest-new" href="/contests/new">
            대회 열기
          </Link>
        </p>
      )}
    </>
  );
}

async function ContestList() {
  // 요청이 온 뒤의 목록을 보인다(미리 만들어 둔 화면에 옛 목록이 남지 않게).
  await getUserId();
  const supabase = await createClient();
  const { data: contests } = await supabase
    .from("qz_contests")
    .select("id, title, starts_at, ends_at")
    .order("starts_at", { ascending: false });

  return (
    <section>
      <h2>대회 목록</h2>
      {!contests?.length ? (
        <p>아직 열린 대회가 없습니다.</p>
      ) : (
        <ul className="contest-list">
          {contests.map((c) => (
            <li key={c.id}>
              <Link data-testid="contest-link" href={`/contests/${c.id}`}>
                {c.title}
              </Link>{" "}
              <small>
                {formatKst(c.starts_at)} ~ {formatKst(c.ends_at)}
              </small>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
