// 2026-12-02 22:30 KST
// 모든 화면의 공통 틀. 본문 아래에 꼬리말(build-sha, submitter)을 둔다.
import type { Metadata } from "next";
import Footer from "@/components/Footer";
import "./globals.css";

export const metadata: Metadata = {
  title: "퀴즈 대회",
  description: "공정한 온라인 퀴즈 대회",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="ko">
      <body>
        <main className="site-main">{children}</main>
        <Footer />
      </body>
    </html>
  );
}
