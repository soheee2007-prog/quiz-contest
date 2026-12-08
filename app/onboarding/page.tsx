// 2026-12-08 14:15 KST
// 역할 선택(S3). 역할이 NULL인 로그인 사용자만 쓴다. 정한 뒤에는 바꿀 수 없다.
import { Suspense } from "react";
import { redirect } from "next/navigation";
import RoleForm from "@/components/RoleForm";
import { getProfile } from "@/lib/auth";

export default function OnboardingPage() {
  return (
    <>
      <h1>역할 정하기</h1>
      <Suspense fallback={<p>불러오는 중입니다.</p>}>
        <Onboarding />
      </Suspense>
    </>
  );
}

async function Onboarding() {
  const profile = await getProfile();
  if (!profile) redirect("/");
  if (profile.role) {
    return <p>역할은 이미 정했습니다. 역할은 바꿀 수 없습니다.</p>;
  }
  return <RoleForm defaultName={profile.display_name} />;
}
