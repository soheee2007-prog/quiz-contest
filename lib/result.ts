// 2026-12-08 14:15 KST
// DB 오류를 result 문구(「막힘: …」)로 바꾼다(DESIGN 4.11절).
// 트리거(T1~T14)와 DB 함수(QZ…)의 오류 문구는 사용자에게 보여도 되는 글로 만들어 두었다.
// 그 밖의 오류는 내부 정보가 새지 않게 정해 둔 문구만 쓴다.

type DbError = { code?: string; message?: string } | null | undefined;

export function blocked(error: DbError, fallback = "요청을 처리할 수 없습니다."): string {
  const code = error?.code ?? "";
  const message = error?.message ?? "";

  // 트리거(raise exception 기본 코드 P0001, 문구가 "T8: …"로 시작)
  if (code === "P0001" && /^T\d+: /.test(message)) return `막힘: ${message.replace(/^T\d+: /, "")}`;
  // DB 함수(QZ401, QZ403, QZ404, QZ409, QZ422)
  if (code.startsWith("QZ")) return `막힘: ${message}`;
  // RLS, 권한
  if (code === "42501") return "막힘: 권한이 없습니다.";
  // 제약(CHECK, UNIQUE, FK, NOT NULL)
  if (code.startsWith("23")) return "막힘: 값이 규칙에 맞지 않습니다.";
  return `막힘: ${fallback}`;
}
