// 2026-12-08 14:15 KST
// 문항 승인 조건 4가지(DESIGN 4.5절, 공고 2.5절 3번). 서버의 2차 검사다.
// 최종 판정은 DB 트리거 T8이 한다. 두 곳의 규칙이 같아야 하므로 T8과 똑같이 쓴다.
// - 공백류와 폭 없는 글자의 범위는 마이그레이션 20261209151201의 qz_ws_strip, qz_ws_trim, qz_zw_strip과 같다.

const SUPERLATIVE = /가장|최초|최고|제일|최대|최소/;
const WS = "\\s\\u0085\\u00a0\\u1680\\u180e\\u2000-\\u200f\\u2028-\\u202f\\u205f-\\u2064\\u3000\\ufeff";
const WS_ALL = new RegExp(`[${WS}]`, "g");
const WS_ENDS = new RegExp(`^[${WS}]+|[${WS}]+$`, "g");
const ZERO_WIDTH = /[\u00ad\u180e\u200b-\u200f\u202a-\u202e\u2060-\u2064\ufeff]/g;
const NOT_LETTER = /[^0-9A-Za-z가-힣]/g;
export const MIN_EVIDENCE_LETTERS = 4;

// 공백류를 모두 지운 값(빈 칸 판정, 선택지 비교에 쓴다)
const wsStrip = (s: string) => s.replace(WS_ALL, "");
// 앞뒤 공백류만 자른 값(근거 문장을 자료에서 찾을 때 쓴다)
export const wsTrim = (s: string) => s.replace(WS_ENDS, "");
const zwStrip = (s: string) => s.replace(ZERO_WIDTH, "");

export type QuestionForRules = {
  body: string;
  choices: string[];
  criterion: string;
  evidence: string;
  evidence_source: string;
};

// 어긴 조건이 있으면 그 이유를, 없으면 null을 돌려준다. 검사 순서도 T8과 같다.
export function approvalProblem(q: QuestionForRules, sourceText: string): string | null {
  const hasSuperlative = [q.body, ...q.choices].some((t) => SUPERLATIVE.test(zwStrip(t)));
  if (hasSuperlative && wsStrip(q.criterion) === "") {
    return "최상급 표현이 있는 문항은 판단 기준을 적어야 합니다.";
  }
  const evidence = wsTrim(q.evidence);
  if (wsStrip(evidence) === "") return "근거 문장이 비어 있습니다.";
  if (evidence.replace(NOT_LETTER, "").length < MIN_EVIDENCE_LETTERS) {
    return `근거 문장은 글자(한글, 영문, 숫자)가 ${MIN_EVIDENCE_LETTERS}자 이상이어야 합니다.`;
  }
  if (!sourceText.includes(evidence)) return "근거 문장이 자료에 없습니다.";
  if (wsStrip(q.evidence_source) === "") return "근거의 출처를 적어야 합니다.";
  const distinct = new Set(q.choices.map(wsStrip).filter((c) => c !== ""));
  if (q.choices.length !== 4 || distinct.size !== 4) return "선택지 4개는 비어 있지 않고 서로 달라야 합니다.";
  return null;
}
