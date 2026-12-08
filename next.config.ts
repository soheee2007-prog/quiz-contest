import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // cacheComponents는 켜지 않는다. 켜면 링크로 화면을 옮겨도 이전 화면이 숨은 채 DOM에 남아
  // 같은 data-testid가 두 개 이상 잡힌다(PLAN 단계 6 전 확인, Next.js 문서 「Navigation with Activity」).
  // 이 앱은 'use cache'를 쓰지 않으므로 꺼도 잃는 기능이 없다.
};

export default nextConfig;
