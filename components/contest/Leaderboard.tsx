// 2026-12-08 15:03 KST
// 순위표(S5-f, 공고 2.6.8). 외부인도 본다. qz_leaderboard가 제한 시간 안에 제출한 응시만,
// 순위, 표시 이름, 점수, 풀이 시간(초) 네 값만 돌려준다(이메일 없음).
// rank, score, elapsed 칸에는 숫자만 쓰고, 단위는 표 머리에 둔다.
import { createClient } from "@/lib/supabase/server";

type Row = { rank: number; display_name: string; score: number; elapsed_seconds: number };

export default async function Leaderboard({ contestId }: { contestId: string }) {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_leaderboard", { contest_id: contestId });
  const rows = (data ?? []) as Row[];

  return (
    <section>
      <h2>순위표</h2>
      {error ? (
        <p>순위표를 불러오지 못했습니다.</p>
      ) : rows.length === 0 ? (
        <p>아직 순위표에 오른 응시가 없습니다.</p>
      ) : (
        <table className="leaderboard">
          <thead>
            <tr>
              <th>순위</th>
              <th>이름</th>
              <th>점수</th>
              <th>풀이 시간(초)</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((row, i) => (
              <tr key={i} data-testid="leaderboard-row">
                <td data-testid="rank">{row.rank}</td>
                <td data-testid="name">{row.display_name}</td>
                <td data-testid="score">{row.score}</td>
                <td data-testid="elapsed">{row.elapsed_seconds}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}
