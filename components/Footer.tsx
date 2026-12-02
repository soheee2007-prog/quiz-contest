// 2026-12-02 22:30 KST
// 모든 화면 아래의 공통 꼬리말(S0). 채점용 표지 build-sha, submitter를 둔다(공고 2.6.9).

// NEXT_PUBLIC_ 변수는 빌드할 때 값이 코드에 박힌다. Vercel이 배포할 때 커밋 번호를 넣어 준다.
// 로컬에서는 값이 없으므로 "local"로 보인다.
const buildSha = process.env.NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA?.slice(0, 7) || "local";

export default function Footer() {
  return (
    <footer className="site-footer">
      <span data-testid="build-sha">{buildSha}</span>
      <span data-testid="submitter">1927 김소희</span>
    </footer>
  );
}
