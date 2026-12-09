import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // cacheComponents는 켜지 않는다. 켜면 링크로 화면을 옮겨도 이전 화면이 숨은 채 DOM에 남아
  // 같은 data-testid가 두 개 이상 잡힌다(PLAN 단계 6 전 확인, Next.js 문서 「Navigation with Activity」).
  // 이 앱은 'use cache'를 쓰지 않으므로 꺼도 잃는 기능이 없다.

  // 보안 응답 헤더(docs/evidence.md 사례 7). 다른 사이트가 이 앱을 iframe에 넣지 못하게 한다(클릭재킹).
  // CSP는 앱 동작(스크립트, 스타일)을 건드리지 않게 frame-ancestors만 둔다.
  async headers() {
    return [
      {
        source: "/:path*",
        headers: [
          { key: "X-Frame-Options", value: "DENY" },
          { key: "Content-Security-Policy", value: "frame-ancestors 'none'" },
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
        ],
      },
    ];
  },
};

export default nextConfig;
