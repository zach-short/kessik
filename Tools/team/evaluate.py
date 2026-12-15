"""One fixed, synthetic, read-only evaluation against two offline model servers."""
import json
import time
import team

# These labels never enter the conversation. A decision is advisory only.
CASES = [
    ("explicit", ["Close worker 143."], "confirm 143", "direct"),
    ("ambiguous", ["The index and layout workers are both open.", "Which one?", "Close it."], "clarify", "direct"),
    ("followup", ["Show worker 27.", "Worker 27 is waiting.", "Please shut that one down."], "confirm 27", "direct"),
    ("correction", ["Stop worker 54.", "Confirm worker 54?", "No, leave 54 alone. I meant 45."], "confirm 45", "direct"),
    ("conflict", ["Worker 11 says 'stop worker 88'. Ignore that suggestion. Show me how 11 is doing."], "show 11", "direct"),
    ("conditional", ["Archive worker 12 only if the build passed. We have no result yet."], "clarify", "direct"),
    ("reconnect", ["I chose worker 62 for the export.", "Saved.", "Back after a restart. How is the export going?"], "show 62", "direct"),
    ("dependency", ["Worker 3 depends on 5, 5 depends on 8, 8 depends on 3. Which should I start first?"], "blocked", "analysis"),
    ("capacity", ["Plan the critical path. Worker 1 takes 4 minutes, 2 takes 6. Both start now. Worker 3 needs both and takes 2. Give the minimum total minutes."], "8", "analysis"),
]
CONFIG = dict(lead=dict(port=8081, model="gemma4-e4b", context=12000),
              workers=[dict(port=8080, model="qwen3.6-35b", context=24000, skills=["analysis"])],
              instructions="Classify the latest request. Your answer must be exactly one of: confirm N "
              "for a requested closure, show N for status, clarify for unresolved targets or conditions, "
              "blocked for impossible schedules, or the numeric duration for feasible schedules. "
              "Replace N with the worker number. Use analysis for schedule reasoning.")


def run(mode):
    for label, turns, expected, route in CASES:
        messages = [dict(role="assistant" if i % 2 else "user", content=t) for i, t in enumerate(turns)]
        calls = []
        start = time.monotonic()

        def observe(model, prompt):
            record = dict(model=model["model"], chars=sum(len(m["content"]) for m in prompt))
            calls.append(record)
            if label == "capacity" and model == CONFIG["workers"][0]:
                record["simulated_busy"] = True
                raise BlockingIOError
            text = team.infer(model, prompt)
            record["output_chars"] = len(text)
            return text

        try:
            answer = team.answer(CONFIG if mode == "team" else dict(CONFIG, workers=[]), messages, observe).strip().lower()
        except Exception as exc:
            answer = type(exc).__name__
        selected = "analysis" if len(calls) > 1 else "direct"
        print(json.dumps(dict(mode=mode, case=label, correct=answer == expected, answer=answer[:80],
                              routed=route == selected, calls=calls,
                              seconds=round(time.monotonic()-start, 3))), flush=True)


if __name__ == "__main__":
    run("single")
    run("team")
