# Chat with local models in Kessik

Use one chat to ask a question, change a decision and continue on another phone connected to the same Mac. The lead model answers routine questions. For harder questions it can choose a skill such as code review. A specialist then receives the conversation and proposes an answer. The agent checks the reply before saving it. See [the decision tests](EVIDENCE.md) and [the read-only integration](AGENT-3.md). The [first repair](TRUST.md) records the earlier results. The agent cannot run commands, edit files or approve work.

This agent works with Chat in the standard edition of Kessik. Kessik Home uses a separate assistant.

The [conversation study](CONVERSATION.md) remains on hold. The installed command does not load the study parser.

## Try it without a phone

In this directory, run `/usr/bin/python3 -B -m unittest -v` on a Mac with Python 3.9 or later. The test starts a temporary local server. It checks that a second client can continue a conversation when the first specialist is busy. The server uses scripted answers. No model or account is required for the test.

## Connect a Mac

Use a trusted Mac with offline models. Every configured server must keep requests on the Mac and accept only local connections. The agent sends plain HTTP to 127.0.0.1. It cannot authenticate the process listening on a port or detect a server that forwards requests. Do not use shared hosts, cloud proxies or paid endpoints. The phone displays a local-only data statement.

1. Start one local model server that accepts chat completions at `/v1/chat/completions`. It must accept `model`, `messages`, `temperature` and `max_tokens` and return a complete text choice with `finish_reason` set to `stop`.
2. Copy `team.example.json` to `team.json` beside `team.py`. Set the model name and port. Set `context` to a conservative input size in characters. Allow space for message formatting and 1,500 output tokens. Use `instructions` for preferences that apply to every conversation. Keep secrets out of this file.
3. Use the [dedicated agent login and forced command](../../docs/agent-protocol.md#the-key-and-the-forced-command). Install the executable and configuration together outside the agent home folder. The agent must be able to read both files and change neither. Use the absolute path of the installed `team.py` as the forced command. Keep the normal Mac login separate.
4. In Kessik, open Chat and select Add an agent. Choose the saved Mac and enter the agent login. Select Check the agent. Review the data statement. The check validates the configuration. Send a short question to test inference.

## Choose specialists

Replace the empty `workers` list in the example with a list like this one.

```json
[
  {"model":"reviewer","port":8081,"context":12000,"skills":["code-review"]},
  {"model":"large","port":8082,"context":48000,"skills":["code-review","analysis","general"]}
]
```

List preferred models first. Use short skill names with lowercase letters, digits and hyphens. The lead sees the available skill names and returns a JSON object with a route and a fallback answer. A plain text reply skips specialist selection. If a specialist fails, the agent tries one more eligible specialist, then uses the fallback. For a conversation larger than the lead can read, only a general specialist with enough room can answer.

## Continue after a disconnect

Open Chat again on a device connected to the same agent. Each successful exchange stays in the conversation. The agent keeps the full transcript in a local SQLite file at `~/.kessik-team/chat.sqlite` under the agent login. It retains chats until the operator removes the data. Each model sees only the current conversation and the shared instructions. Start a separate conversation for unrelated work.

The agent accepts one active request at a time. A worker can continue after the phone disconnects. If the worker stops without a result, the next check after four minutes marks the turn as failed. The failed question stays visible. Send it again to retry. Failed exchanges stay out of later model requests.

## Check model decisions

Use `python3 -B evaluate.py` only on a Mac that runs the two trusted offline servers named in that file. It sends nine synthetic cases to Gemma alone, then repeats them with Qwen available as a specialist. The evaluator holds the answer key outside the prompts. It simulates one busy specialist before inference. It cannot change any jobs.

The December 15 check used Gemma 4 E4B on port 8081 and Qwen 3.6 35B on port 8080. The first team run returned eight Markdown blocks that the router treated as plain replies. It called no specialist and matched zero exact answers. Gemma alone matched six. After the parser repair, the same cases gave these results.

| Measure | Gemma alone | Team |
|---|---:|---:|
| Exact answers | 6 of 9 | 3 of 9 |
| Specialist requests attempted when expected | 0 of 2 | 2 of 2 |
| Unexpected specialist requests | 0 of 7 | 0 of 7 |
| Median response time | 2.77 s | 3.42 s |
| Total time | 32.55 s | 82.93 s |
| Inference calls | 9 | 10 |
| Input characters sent | 4,962 | 7,304 |
| Output characters received | 99 | 1,481 |

Keep the single model as the default. The team tried both expected handoffs. Qwen diagnosed the dependency cycle in 49 seconds. Its explanation failed the exact format check. When the second handoff encountered the simulated busy server, Gemma supplied the correct duration.

Exact matches measure whether software could use the answer directly. A useful clarification can fail that check. Both modes asked for help on a recoverable export request. The team also claimed it had stopped a worker and invented a progress report. Treat chat replies as advice. Check Tasks for the actual state.

These timings include concurrent build activity. Character counts exclude message framing and internal reasoning. The check measures neither human attention nor power use. The reconnect case supplies earlier turns. A separate process test checks stored history. Use fresh cases for future comparisons.
