// 2026-12-02 22:30 KST
// 모든 화면 아래의 공통 꼬리말(S0). 채점용 표지 build-sha, submitter를 둔다(공고 2.6.9).
// 로그인한 사용자에게는 로그아웃 단추(logout)도 보인다.
import { Suspense } from "react";
import { logout } from "@/actions/auth";
import { getUserId } from "@/lib/auth";

// NEXT_PUBLIC_ 변수는 빌드할 때 값이 코드에 박힌다. Vercel이 배포할 때 커밋 번호를 넣어 준다.
// 로컬에서는 값이 없으므로 "local"로 보인다.
const buildSha = process.env.NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA?.slice(0, 7) || "local";

export default function Footer() {
  return (
    <footer className="site-footer">
      <span data-testid="build-sha">{buildSha}</span>
      <span data-testid="submitter">1927 김소희</span>
      <Suspense>
        <LogoutButton />
      </Suspense>
    </footer>
  );
}

async function LogoutButton() {
  if (!(await getUserId())) return null;

  return (
    <form action={logout}>
      <button data-testid="logout" type="submit">
        로그아웃
      </button>
    </form>
  );
}
