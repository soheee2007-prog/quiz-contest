// 2026-12-08 14:15 KST
// 한국 시각 해석과 표시(DESIGN 4.1절).
// Vercel 서버는 UTC로 돌기 때문에 new Date('2026-12-15T09:00')을 그대로 쓰면 9시간 어긋난다.

// 2026-12-15T09:00, 2026-12-15T09:00:00, 2026-12-15T09:00:00+09:00, ...Z 를 받는다.
const PATTERN = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2})?$/;

// 형식이 틀리거나 없는 날짜(2월 30일 등)이면 null
export function parseKst(input: string): Date | null {
  const m = PATTERN.exec(input.trim());
  if (!m) return null;
  const [, y, mo, d, h, mi, s = "00", zone] = m;
  const date = new Date(`${y}-${mo}-${d}T${h}:${mi}:${s}${zone ?? "+09:00"}`);
  if (Number.isNaN(date.getTime())) return null;

  // 자바스크립트는 2월 30일을 3월 2일로 넘겨 버리므로, 한국 시각으로 되돌려 같은지 본다.
  if (!zone || zone === "+09:00") {
    const back = new Date(date.getTime() + 9 * 3600_000).toISOString();
    if (back.slice(0, 16) !== `${y}-${mo}-${d}T${h}:${mi}`) return null;
  }
  return date;
}

const formatter = new Intl.DateTimeFormat("ko-KR", {
  timeZone: "Asia/Seoul",
  year: "numeric",
  month: "long",
  day: "numeric",
  weekday: "short",
  hour: "2-digit",
  minute: "2-digit",
  hour12: false,
});

export function formatKst(value: string | Date): string {
  return `${formatter.format(new Date(value))} (한국 시각)`;
}
