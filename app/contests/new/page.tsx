// 2026-12-08 14:15 KST
// 대회 개최(S4). 출제자에게만 양식을 보인다. 저장 요청은 서버와 DB가 다시 막는다.
import Link from "next/link";
import { Suspense } from "react";
import ContestForm from "@/components/ContestForm";
import { getProfile } from "@/lib/auth";

export default function NewContestPage() {
  return (
    <>
      <h1>대회 열기</h1>
      <Suspense fallback={<p>불러오는 중입니다.</p>}>
        <NewContest />
      </Suspense>
    </>
  );
}

async function NewContest() {
  const profile = await getProfile();
  if (profile?.role !== "setter") {
    return (
      <p>
        출제자만 대회를 열 수 있습니다. <Link href="/">첫 화면으로</Link>
      </p>
    );
  }
  return <ContestForm />;
}
