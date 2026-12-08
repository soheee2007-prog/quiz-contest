// 2026-12-08 15:09 KST
// 응시 목록(S5-c, 공고 2.6.1, 2.6.6 leave-count). 그 대회 출제자에게만 서버가 그린다.
// qz_contest_attempts도 그 대회 출제자가 아니면 거부한다. 이메일과 답안은 돌려주지 않는다.
import { createClient } from "@/lib/supabase/server";
import { formatKst } from "@/lib/time";

type Row = {
  display_name: string;
  started_at: string;
  submitted: boolean;
  is_late: boolean | null;
  score: number | null;
  leave_count: number;
};

export default async function AttemptList({ contestId }: { contestId: string }) {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_contest_attempts", { contest_id: contestId });
  const rows = (data ?? []) as Row[];

  return (
    <section>
      <h2>응시 목록</h2>
      {error ? (
        <p>응시 목록을 불러오지 못했습니다.</p>
      ) : rows.length === 0 ? (
        <p>아직 응시한 사람이 없습니다.</p>
      ) : (
        <table className="leaderboard">
          <thead>
            <tr>
              <th>이름</th>
              <th>시작 시각</th>
              <th>상태</th>
              <th>점수</th>
              <th>화면을 벗어난 횟수</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((row, i) => (
              <tr key={i}>
                <td>{row.display_name}</td>
                <td>{formatKst(row.started_at)}</td>
                <td>{!row.submitted ? "응시 중" : row.is_late ? "지각 제출" : "제출"}</td>
                <td>{row.score ?? ""}</td>
                <td data-testid="leave-count">{row.leave_count}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}
