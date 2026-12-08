// 2026-12-08 14:15 KST
"use client";
// 출제 영역(S5-b). 그 대회 출제자에게, 대회 시작 전에만 서버가 그린다.
// 자료 양식, 문항 양식, 초안 목록이 한 action을 함께 써서 result 상자는 하나만 생긴다.

import { useActionState } from "react";
import { setterAction } from "@/actions/question";
import Result from "@/components/Result";

export type SetterQuestion = {
  id: string;
  body: string;
  choices: string[];
  correct_choice: number;
  criterion: string;
  evidence: string;
  evidence_source: string;
  approved: boolean;
};

type Props = { contestId: string; sourceText: string; questions: SetterQuestion[] };

export default function SetterPanel({ contestId, sourceText, questions }: Props) {
  const [state, formAction, pending] = useActionState(setterAction, null);
  const v = state?.values;
  const drafts = questions.filter((q) => !q.approved);
  const approved = questions.filter((q) => q.approved);

  return (
    <section className="setter-panel">
      <h2>출제(대회 시작 전까지)</h2>
      <Result message={state?.message} />
      {state?.notice && <p className="notice">{state.notice}</p>}

      {/* 누른 단추의 intent(source 또는 ai)가 함께 간다. AI 초안은 자료 칸의 지금 글을 먼저 저장하고 그 글로 만든다. */}
      <form action={formAction} className="stack-form">
        <input type="hidden" name="contest_id" value={contestId} />
        <label>
          자료(근거 문장은 이 글에서 그대로 따와야 합니다)
          <textarea data-testid="source-text" name="source_text" defaultValue={sourceText} rows={8} maxLength={20000} />
        </label>
        <div className="row-buttons">
          <button data-testid="source-save" type="submit" name="intent" value="source" disabled={pending}>
            자료 저장
          </button>
          <button data-testid="ai-draft" type="submit" name="intent" value="ai" disabled={pending}>
            AI로 초안 만들기
          </button>
        </div>
        {pending && <p>처리하는 중입니다. AI 초안은 30초쯤 걸릴 수 있습니다.</p>}
      </form>

      <h3>문항 넣기</h3>
      {/* 저장에 성공하면 version이 바뀌어 빈 양식이 되고, 막히면 입력한 값으로 다시 채워진다. */}
      <form key={state?.version ?? 0} action={formAction} className="stack-form">
        <input type="hidden" name="intent" value="question" />
        <input type="hidden" name="contest_id" value={contestId} />
        <label>
          본문
          <textarea data-testid="question-body" name="body" defaultValue={v?.body} rows={3} maxLength={1000} required />
        </label>
        {[1, 2, 3, 4].map((n) => (
          <label key={n}>
            선택지 {n}
            <input
              data-testid={`question-choice-${n}`}
              name={`choice_${n}`}
              defaultValue={v?.[`choice_${n}`]}
              maxLength={200}
              required
            />
          </label>
        ))}
        <label>
          정답(선택지 번호 1~4)
          <input
            data-testid="question-correct"
            name="correct"
            type="number"
            min={1}
            max={4}
            defaultValue={v?.correct}
            required
          />
        </label>
        <label>
          판단 기준(「가장」, 「최초」, 「최고」, 「제일」, 「최대」, 「최소」가 있으면 무엇으로 잰 것인지, 언제 기준인지)
          <input data-testid="question-criterion" name="criterion" defaultValue={v?.criterion} maxLength={1000} />
        </label>
        <label>
          근거 문장(자료에서 그대로 따온 문장)
          <textarea data-testid="question-evidence" name="evidence" defaultValue={v?.evidence} rows={2} maxLength={2000} />
        </label>
        <label>
          근거의 출처(자료를 어디서 가져왔는지)
          <input
            data-testid="question-evidence-source"
            name="evidence_source"
            defaultValue={v?.evidence_source}
            maxLength={500}
          />
        </label>
        <button data-testid="question-save" type="submit" disabled={pending}>
          문항 저장(초안)
        </button>
      </form>

      <h3>초안 {drafts.length}개</h3>
      <ul className="question-list">
        {drafts.map((q) => (
          <li key={q.id}>
            <QuestionView q={q} />
            <div className="row-buttons">
              <form action={formAction}>
                <Hidden intent="approve" contestId={contestId} questionId={q.id} />
                <button data-testid="question-approve" type="submit" disabled={pending}>
                  승인
                </button>
              </form>
              <form action={formAction}>
                <Hidden intent="delete" contestId={contestId} questionId={q.id} />
                <button type="submit" disabled={pending}>
                  지우기
                </button>
              </form>
            </div>
          </li>
        ))}
      </ul>

      <h3>승인한 문항 {approved.length}개(응시하려면 5개 이상 20개 이하)</h3>
      <ul className="question-list">
        {approved.map((q) => (
          <li key={q.id}>
            <QuestionView q={q} />
            <form action={formAction}>
              <Hidden intent="unapprove" contestId={contestId} questionId={q.id} />
              {/* 승인 취소 단추에는 채점용 표지를 붙이지 않는다(공고 2.6.5). */}
              <button type="submit" disabled={pending}>
                승인 취소
              </button>
            </form>
          </li>
        ))}
      </ul>
    </section>
  );
}

function Hidden({ intent, contestId, questionId }: { intent: string; contestId: string; questionId: string }) {
  return (
    <>
      <input type="hidden" name="intent" value={intent} />
      <input type="hidden" name="contest_id" value={contestId} />
      <input type="hidden" name="question_id" value={questionId} />
    </>
  );
}

function QuestionView({ q }: { q: SetterQuestion }) {
  return (
    <div>
      <p className="question-body">{q.body}</p>
      <ol>
        {q.choices.map((c, i) => (
          <li key={i}>
            {c}
            {i + 1 === q.correct_choice && " (정답)"}
          </li>
        ))}
      </ol>
      <p className="question-meta">
        판단 기준: {q.criterion || "(없음)"} / 근거: {q.evidence || "(없음)"} / 출처: {q.evidence_source || "(없음)"}
      </p>
    </div>
  );
}
