// 2026-12-08 15:03 KST
// 내 답안(S5-e, 공고 2.6.7). 그 대회에 제출한 본인에게만 서버가 그린다.
// 정답 글은 qz_my_result가 공개 시각(종료 + 5분) 뒤에만 돌려주므로, 그 전에는 HTML에도 없다.
// 공개 전에는 my-answer-row 안에 정답이나 맞고 틀림에 관한 글을 두지 않는다(안내는 행 밖에 둔다).
import { createClient } from "@/lib/supabase/server";
import { formatKst } from "@/lib/time";

type MyResult = {
  score: number;
  is_late: boolean;
  revealed: boolean;
  rows: { position: number; body: string; my_choice_text: string | null; correct_choice_text?: string }[];
};

export default async function MyAnswers({ contestId, endsAt }: { contestId: string; endsAt: string }) {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_my_result", { contest_id: contestId });
  if (error || !data) return <p>내 답안을 불러오지 못했습니다.</p>;
  const r = data as MyResult;
  const revealAt = new Date(new Date(endsAt).getTime() + 5 * 60_000);

  return (
    <section data-testid="my-answers">
      <h2>내 답안</h2>
      <p>
        내 점수: <span data-testid="my-score">{r.score}</span>
        {r.is_late && " (지각 제출이라 0점입니다.)"}
      </p>
      {!r.revealed && <p>정답은 {formatKst(revealAt)}부터 볼 수 있습니다.</p>}
      <ol className="question-list">
        {r.rows.map((row) => (
          <li key={row.position} data-testid="my-answer-row">
            <p className="question-body">{row.body}</p>
            <p>
              내가 고른 답: <span data-testid="my-choice">{row.my_choice_text ?? "(고르지 않음)"}</span>
            </p>
            {r.revealed && row.correct_choice_text !== undefined && (
              <p>
                정답: <span data-testid="correct-choice">{row.correct_choice_text}</span>
              </p>
            )}
          </li>
        ))}
      </ol>
    </section>
  );
}
