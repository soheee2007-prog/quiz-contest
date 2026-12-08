// 2026-12-08 14:15 KST
"use client";
// 역할과 표시 이름을 고르는 양식(S3)

import { useActionState } from "react";
import { chooseRole } from "@/actions/profile";
import Result from "@/components/Result";

export default function RoleForm({ defaultName }: { defaultName: string }) {
  const [message, formAction, pending] = useActionState(chooseRole, null);

  return (
    <form action={formAction} className="stack-form">
      <p>역할은 한 번 정하면 바꿀 수 없습니다.</p>
      <fieldset>
        <legend>역할</legend>
        <label>
          <input type="radio" name="role" value="setter" required /> 출제자(대회를 엽니다)
        </label>
        <label>
          <input type="radio" name="role" value="player" /> 응시자(대회에 응시합니다)
        </label>
      </fieldset>
      <label>
        표시 이름(순위표에 보입니다)
        <input name="display_name" defaultValue={defaultName} maxLength={30} required />
      </label>
      <button type="submit" disabled={pending}>
        정하기
      </button>
      <Result message={message} />
    </form>
  );
}
