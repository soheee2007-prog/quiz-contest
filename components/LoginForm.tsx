// 2026-12-05 01:58 KST
"use client";
// 채점용 이메일 로그인 양식(공고 2.6.2)

import { useActionState } from "react";
import { login } from "@/actions/auth";

export default function LoginForm() {
  const [message, formAction, pending] = useActionState(login, null);

  return (
    <form action={formAction} className="login-form">
      <label>
        이메일
        <input data-testid="login-email" name="email" type="email" autoComplete="username" required />
      </label>
      <label>
        비밀번호
        <input
          data-testid="login-password"
          name="password"
          type="password"
          autoComplete="current-password"
          required
        />
      </label>
      <button data-testid="login-submit" type="submit" disabled={pending}>
        로그인
      </button>
      {message && (
        <p data-testid="result" role="alert">
          {message}
        </p>
      )}
    </form>
  );
}
