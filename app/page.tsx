// 2026-12-02 22:30 KST
// 첫 화면(S1). 로그인 전에는 로그인 칸, 로그인 뒤에는 내 이름과 역할을 보인다.
// 대회 목록은 PLAN 단계 6에서 만든다.
import Link from "next/link";
import { Suspense } from "react";
import LoginForm from "@/components/LoginForm";
import { getProfile } from "@/lib/auth";

const ROLE_NAMES = { setter: "출제자", player: "응시자" };

export default function Home() {
  return (
    <>
      <h1>퀴즈 대회</h1>
      <Suspense fallback={<p>불러오는 중입니다.</p>}>
        <Account />
      </Suspense>
    </>
  );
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
    <p>
      {profile.display_name} ({profile.role ? ROLE_NAMES[profile.role] : "역할을 정하지 않음"})
    </p>
  );
}
