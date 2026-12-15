"""Fixed single-model control and team replay. No live inference."""
import json
import time
import unittest

LEAD = dict(model="local", port=8080, context=16000)
TEAM = dict(lead=LEAD, workers=[
    dict(model="small", port=8081, context=2000, skills=["code"]),
    dict(model="large", port=8082, context=32000, skills=["code", "analysis"]),
    dict(model="backup", port=8083, context=32000, skills=["analysis"])])
CASES = [
    ("Say hello", "direct", [], "local"),
    ("Find the error in this function", "code", [], "small"),
    ("Review this migration", "analysis", [], "large"),
    ("Review this migration", "analysis", ["large"], "backup"),
    ("Compare these implementations " + "x"*4000, "code", [], "large"),
]


def replay(route):
    start = time.perf_counter()
    results = []
    for question, skill, busy, expected in CASES:
        def infer(model, messages):
            name = model["model"]
            if name in busy:
                raise BlockingIOError
            if name == "local" and "route" in messages[0]["content"]:
                return json.dumps(dict(route=skill, answer=name))
            return name

        result = route(TEAM, [dict(role="user", content=question)], infer)
        results.append(result == expected)
    print(results, "seconds", time.perf_counter()-start)
    return sum(results)


class Routing(unittest.TestCase):
    def test_routes(self):
        import team
        self.assertEqual(replay(team.answer), len(CASES))


if __name__ == "__main__":
    print("Single fixed model control")
    replay(lambda config, messages, infer: infer(config["lead"], messages))
