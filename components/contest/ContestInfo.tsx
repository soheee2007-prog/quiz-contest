// 2026-12-08 14:15 KST
// 대회 이름, 시작 시각, 종료 시각(S5-a). 시각은 한국 시각으로 보인다(R-2.2-3 a).
import { formatKst } from "@/lib/time";

type Contest = { title: string; starts_at: string; ends_at: string };

export default function ContestInfo({ contest }: { contest: Contest }) {
  return (
    <section>
      <h1>{contest.title}</h1>
      <dl className="contest-info">
        <dt>시작</dt>
        <dd>{formatKst(contest.starts_at)}</dd>
        <dt>종료</dt>
        <dd>{formatKst(contest.ends_at)}</dd>
      </dl>
    </section>
  );
}
