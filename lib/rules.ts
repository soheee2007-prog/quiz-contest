// 2026-12-08 14:15 KST
// 문항 승인 조건 4가지(DESIGN 4.5절, 공고 2.5절 3번). 서버의 2차 검사다.
// 최종 판정은 DB 트리거 T8이 한다. 두 곳의 규칙이 같아야 하므로 T8과 똑같이 쓴다.
// - Postgres의 btrim(x)은 스페이스(' ')만 잘라 낸다. 그래서 여기서도 스페이스만 자른다.

const SUPERLATIVE = /가장|최초|최고|제일|최대|최소/;

export const btrim = (s: string) => s.replace(/^ +| +$/g, "");

export type QuestionForRules = {
  body: string;
  choices: string[];
  criterion: string;
  evidence: string;
  evidence_source: string;
};

// 어긴 조건이 있으면 그 이유를, 없으면 null을 돌려준다. 검사 순서도 T8과 같다.
export function approvalProblem(q: QuestionForRules, sourceText: string): string | null {
  if ((SUPERLATIVE.test(q.body) || q.choices.some((c) => SUPERLATIVE.test(c))) && btrim(q.criterion) === "") {
    return "최상급 표현이 있는 문항은 판단 기준을 적어야 합니다.";
  }
  if (btrim(q.evidence) === "") return "근거 문장이 비어 있습니다.";
  if (!sourceText.includes(btrim(q.evidence))) return "근거 문장이 자료에 없습니다.";
  if (btrim(q.evidence_source) === "") return "근거의 출처를 적어야 합니다.";
  const distinct = new Set(q.choices.map(btrim).filter((c) => c !== ""));
  if (q.choices.length !== 4 || distinct.size !== 4) return "선택지 4개는 비어 있지 않고 서로 달라야 합니다.";
  return null;
}
