// 2026-12-08 14:53 KST
"use client";
// 새 응시를 시작하는 단추(공고 2.6.6 start-attempt). 응시가 아직 없을 때만 서버가 그린다.
// 이어 풀기 링크는 대회 화면이 따로 그리며, 이 표지를 붙이지 않는다.

import { useActionState } from "react";
import { startAttempt } from "@/actions/attempt";
import Result from "@/components/Result";

export default function AttemptButton({ contestId }: { contestId: string }) {
  const [state, formAction, pending] = useActionState(startAttempt, null);
  return (
    <form action={formAction}>
      <input type="hidden" name="contest_id" value={contestId} />
      <button data-testid="start-attempt" type="submit" disabled={pending}>
        응시 시작(제한 시간 5분)
      </button>
      <Result message={state?.message} />
    </form>
  );
}
