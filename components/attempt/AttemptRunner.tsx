// 2026-12-08 14:53 KST
"use client";
// 응시 화면의 움직이는 부분(S6): 문항 전체를 한 화면에 보이고, 답을 고를 때마다 저장한다.
// - 문항마다 attempt-question 1개, 그 안에 answer-choice 4개(공고 2.6.6, 보완 12/4).
// - 저장 요청은 차례로 줄 세워 보낸다. 앞 요청이 끝나야 다음 요청이 나간다(DESIGN 4.9절).
// - 제한 시간이 지나도 선택지를 끄지 않는다. 판정은 DB가 한다.

import { useEffect, useRef, useState } from "react";
import { recordLeave, saveAnswer, submitAnswers } from "@/actions/attempt";
import Result from "@/components/Result";

export type AttemptItem = {
  question_id: string;
  position: number;
  body: string;
  choices: string[];
  selected: number | null; // 이미 고른 답의 화면 위치(1~4)
};

type Props = {
  contestId: string;
  deadline: string;
  serverNow: string;
  leaveCount: number;
  items: AttemptItem[];
};

export default function AttemptRunner({ contestId, deadline, serverNow, leaveCount, items }: Props) {
  const initial = () => Object.fromEntries(items.map((i) => [i.question_id, i.selected]));
  const [selected, setSelected] = useState<Record<string, number | null>>(initial);
  const saved = useRef<Record<string, number | null>>(initial()); // DB에 저장된 것으로 확인한 답
  const queue = useRef<Promise<void>>(Promise.resolve());
  const [message, setMessage] = useState<string | null>(null);
  const secondsLeft = useSecondsLeft(deadline, serverNow);
  const leaves = useLeaveCount(contestId, leaveCount);

  function choose(questionId: string, position: number) {
    setSelected((s) => ({ ...s, [questionId]: position }));
    queue.current = queue.current.then(async () => {
      let problem: string | null;
      try {
        problem = await saveAnswer(contestId, questionId, position);
      } catch {
        problem = "막힘: 답을 저장하지 못했습니다. 다시 골라 주세요.";
      }
      if (problem) {
        // 저장에 실패하면 마지막으로 저장된 답으로 되돌린다.
        setSelected((s) => ({ ...s, [questionId]: saved.current[questionId] ?? null }));
        setMessage(problem);
      } else {
        saved.current[questionId] = position;
        setMessage(null);
      }
    });
  }

  // 제출은 같은 줄 뒤에 세운다. 답을 고르자마자 눌러도 남은 저장이 모두 끝난 뒤에 나간다.
  // 낸 뒤에도 단추와 선택지는 끄지 않는다. 다시 누르면 서버와 DB가 「막힘: 이미 냈음」을 돌려준다.
  function submit() {
    queue.current = queue.current.then(async () => {
      try {
        setMessage(await submitAnswers(contestId));
      } catch {
        setMessage("막힘: 제출하지 못했습니다. 다시 눌러 주세요.");
      }
    });
  }

  return (
    <section className="attempt">
      <p className="timer">
        {secondsLeft > 0
          ? `남은 시간 ${Math.floor(secondsLeft / 60)}분 ${String(secondsLeft % 60).padStart(2, "0")}초`
          : "제한 시간이 지났습니다. 지금 내면 지각(0점)으로 처리됩니다."}
      </p>
      {leaves > 0 && (
        <p className="leave-notice">응시 화면을 {leaves}번 벗어났습니다. 이 횟수는 출제자에게 보입니다.</p>
      )}
      <ol className="attempt-list">
        {items.map((item) => (
          <li key={item.question_id} data-testid="attempt-question" className="attempt-question">
            <p className="question-body">{item.body}</p>
            {item.choices.map((choice, i) => (
              <label key={i} data-testid="answer-choice" className="answer-choice">
                <input
                  type="radio"
                  name={`q-${item.question_id}`}
                  value={i + 1}
                  checked={selected[item.question_id] === i + 1}
                  onChange={() => choose(item.question_id, i + 1)}
                />
                {choice}
              </label>
            ))}
          </li>
        ))}
      </ol>
      <button data-testid="submit-answers" type="button" onClick={submit}>
        답안 제출
      </button>
      <Result message={message} />
    </section>
  );
}

// 화면 이탈 횟수(DESIGN 4.7절). 탭을 숨기거나(visibilitychange) 창의 초점을 잃으면(blur) 센다.
// 두 이벤트가 함께 와도 "벗어난 상태"인 동안에는 1번만 세고, 돌아오면(보임, focus) 표시를 지운다.
// 브라우저는 "1번 벗어났다"는 신호만 보내고, 화면의 숫자는 DB가 돌려준 값으로만 바꾼다.
function useLeaveCount(contestId: string, initial: number) {
  const [count, setCount] = useState(initial);
  useEffect(() => {
    let away = false;
    const leave = () => {
      if (away) return;
      away = true;
      recordLeave(contestId)
        .then((n) => {
          if (n !== null) setCount(n);
        })
        .catch(() => {});
    };
    const back = () => {
      away = false;
    };
    const onVisibility = () => (document.hidden ? leave() : back());
    document.addEventListener("visibilitychange", onVisibility);
    window.addEventListener("blur", leave);
    window.addEventListener("focus", back);
    return () => {
      document.removeEventListener("visibilitychange", onVisibility);
      window.removeEventListener("blur", leave);
      window.removeEventListener("focus", back);
    };
  }, [contestId]);
  return count;
}

// 남은 시간(초). DB 현재 시각과 이 브라우저 시계의 차이를 맞춰 계산한다. 표시용이고 판정은 DB가 한다.
function useSecondsLeft(deadline: string, serverNow: string) {
  const end = Date.parse(deadline);
  const [now, setNow] = useState(() => Date.parse(serverNow));
  useEffect(() => {
    const offset = Date.parse(serverNow) - Date.now();
    const id = setInterval(() => setNow(Date.now() + offset), 1000);
    return () => clearInterval(id);
  }, [serverNow]);
  return Math.max(0, Math.ceil((end - now) / 1000));
}
