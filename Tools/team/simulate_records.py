"""Offline demonstration only. No production import or chat-supplied records."""


def simulate(agent, settings, messages, scripted, project, records):
    def observe(worker):
        rows = [(revision, age, state) for scope, number, revision, age, state in records
                if scope == project and type(number) is int and str(number) == worker]
        unknown = agent.advisory([worker], "status")
        if not rows or any(type(rev) is not int or rev < 1 or type(age) is not int or age < 0
                           or state not in ("running", "finished", "failed", "stopped")
                           for rev, age, state in rows):
            return unknown
        latest = max(rev for rev, _, _ in rows)
        current = [(age, state) for rev, age, state in rows if rev == latest]
        states = {state for age, state in current}
        if len(states) != 1:
            return f"Records for worker {worker} conflict. Check Tasks for a newer result."
        state = states.pop()
        age = min(age for age, _ in current)
        elapsed = "1 second" if age == 1 else f"{age} seconds"
        if age > 60:
            return (f"The last report for worker {worker} was {state} {elapsed} ago. "
                    "Check Tasks for a current result.")
        return f"Tasks reported worker {worker} as {state} {elapsed} ago."

    return agent.final_reply(settings, messages, agent.propose(settings, messages, scripted), observe)
