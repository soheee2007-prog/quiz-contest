// 2026-12-08 17:22 KST
// AI 문항 초안(PLAN 단계 12, DESIGN 4.6절). 오픈라우터를 서버에서만 부른다.
// 키(OPENROUTER_API_KEY)와 모델(OPENROUTER_MODEL)은 서버 환경 변수에만 있고, NEXT_PUBLIC_를 붙이지 않는다.
// 실패(키 없음, 시간 초과, 호출 오류, 이상한 응답)면 null을 돌려주고, 부르는 쪽이 「실패」 안내를 보인다.
// 키와 오픈라우터의 오류 문구는 화면, 로그 어디에도 내보내지 않는다.

export type AiDraft = {
  body: string;
  choices: string[]; // 4개
  correct: number; // 1~4
  criterion: string;
  evidence: string;
  evidence_source: string;
};

const TIMEOUT_MS = 30_000;
const MAX_DRAFTS = 5;

const PROMPT = `너는 퀴즈 출제를 돕는다. 아래 [자료]만 보고 4지선다 문항 3개를 한국어로 만든다.
규칙:
- 정답은 자료에서 확인할 수 있어야 한다.
- evidence에는 정답의 근거가 되는 문장을 자료에서 한 글자도 바꾸지 말고 그대로 복사해 넣는다.
- 본문이나 선택지에 「가장」, 「최초」, 「최고」, 「제일」, 「최대」, 「최소」가 있으면 criterion에 무엇으로 잰 것인지, 언제 기준인지 적는다. 없으면 빈 문자열.
- evidence_source에는 자료가 어디서 왔는지(자료 안에 적힌 책, 기사, 누리집 이름 등)를 적는다. 자료에서 알 수 없으면 빈 문자열.
- 선택지 4개는 서로 달라야 하고, correct는 정답 선택지의 번호(1~4)다.
다른 말 없이 아래 형식의 JSON만 답한다.
{"questions":[{"body":"","choices":["","","",""],"correct":1,"criterion":"","evidence":"","evidence_source":""}]}`;

export async function draftQuestions(source: string): Promise<AiDraft[] | null> {
  const key = process.env.OPENROUTER_API_KEY;
  const model = process.env.OPENROUTER_MODEL;
  if (!key || !model) {
    console.error("AI 초안: OPENROUTER_API_KEY 또는 OPENROUTER_MODEL이 없습니다.");
    return null;
  }

  try {
    const res = await fetch("https://openrouter.ai/api/v1/chat/completions", {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model,
        messages: [
          { role: "system", content: PROMPT },
          { role: "user", content: `[자료]\n${source}` },
        ],
        response_format: { type: "json_object" },
        max_tokens: 3000,
      }),
      signal: AbortSignal.timeout(TIMEOUT_MS),
      cache: "no-store",
    });
    if (!res.ok) {
      console.error(`AI 초안: 오픈라우터 응답 ${res.status}`);
      return null;
    }
    const data = await res.json();
    const drafts = parseDrafts(data?.choices?.[0]?.message?.content);
    if (!drafts) console.error("AI 초안: 응답 형식이 맞지 않습니다.");
    return drafts;
  } catch (e) {
    // 시간 초과(TimeoutError)나 연결 실패. 오류 이름만 남긴다.
    console.error(`AI 초안: 호출 실패(${e instanceof Error ? e.name : "알 수 없음"})`);
    return null;
  }
}

// 모델이 준 글을 검사해 형식에 맞는 문항만 돌려준다. 하나도 없으면 null.
// 정해진 칸 말고는 쓰지 않는다. 승인 조건 4가지는 여기서 거르지 않고, 승인할 때 똑같이 검사한다.
export function parseDrafts(content: unknown): AiDraft[] | null {
  if (typeof content !== "string") return null;
  // ```json … ``` 으로 감싸 보내는 모델이 있어 벗긴다.
  const text = content.trim().replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/, "");
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch {
    return null;
  }
  const list = Array.isArray(parsed) ? parsed : (parsed as { questions?: unknown })?.questions;
  if (!Array.isArray(list)) return null;

  const drafts: AiDraft[] = [];
  for (const q of list.slice(0, MAX_DRAFTS)) {
    const d = toDraft(q);
    if (d) drafts.push(d);
  }
  return drafts.length ? drafts : null;
}

function toDraft(q: unknown): AiDraft | null {
  if (!q || typeof q !== "object") return null;
  const o = q as Record<string, unknown>;
  const text = (v: unknown, max: number) => (typeof v === "string" && v.trim().length <= max ? v.trim() : null);

  const body = text(o.body, 1000);
  const criterion = text(o.criterion ?? "", 1000);
  const evidence = text(o.evidence ?? "", 2000);
  const evidenceSource = text(o.evidence_source ?? "", 500);
  const choices = Array.isArray(o.choices) && o.choices.length === 4 ? o.choices.map((c) => text(c, 200)) : null;
  const correct = Number(o.correct);

  if (!body || !choices || choices.some((c) => !c)) return null;
  if (!Number.isInteger(correct) || correct < 1 || correct > 4) return null;
  if (criterion === null || evidence === null || evidenceSource === null) return null;
  return { body, choices: choices as string[], correct, criterion, evidence, evidence_source: evidenceSource };
}
