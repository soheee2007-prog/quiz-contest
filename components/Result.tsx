// 2026-12-08 14:15 KST
// 결과 안내 상자(공고 2.6.6 result). 문구는 「제출」, 「지각」, 「막힘」, 「실패」로 시작한다.
export default function Result({ message }: { message: string | null | undefined }) {
  if (!message) return null;
  return (
    <p data-testid="result" role="alert" className="result">
      {message}
    </p>
  );
}
