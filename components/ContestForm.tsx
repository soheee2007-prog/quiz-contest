// 2026-12-08 14:15 KST
"use client";
// 대회 개최 양식(공고 2.6.3). 시각 칸은 한국 시각으로 읽는다(서버의 parseKst).

import { useActionState } from "react";
import { createContest } from "@/actions/contest";
import Result from "@/components/Result";

export default function ContestForm() {
  const [state, formAction, pending] = useActionState(createContest, null);
  const v = state?.values;

  return (
    <form action={formAction} className="stack-form">
      <label>
        대회 이름
        <input data-testid="contest-title" name="title" defaultValue={v?.title} maxLength={100} required />
      </label>
      <label>
        시작 시각(한국 시각)
        <input data-testid="contest-starts" name="starts_at" defaultValue={v?.starts_at} type="datetime-local" required />
      </label>
      <label>
        종료 시각(한국 시각, 시작 뒤 6분 이상 24시간 이하)
        <input data-testid="contest-ends" name="ends_at" defaultValue={v?.ends_at} type="datetime-local" required />
      </label>
      <label>
        자료(문항의 근거 문장을 따올 글, 나중에 대회 화면에서도 고칠 수 있습니다)
        <textarea data-testid="source-text" name="source_text" defaultValue={v?.source_text} rows={8} maxLength={20000} />
      </label>
      <button data-testid="contest-save" type="submit" disabled={pending}>
        저장
      </button>
      <Result message={state?.message} />
    </form>
  );
}
