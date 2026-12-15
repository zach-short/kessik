# Read one selected task

Use the interface from 4a35720. The integration point is in process. Standard Local Team Chat has no reader. Its SSH command, JSON config and history cannot supply one.

For a task question, the trusted host resolves an immutable rounds.Job and an evidence.Binding. Call the observer once through this adapter.

```python
reader = evidence.Reader(binding, current_binding, monitor.observe)
team.work(reader=reader)
```

The example assumes a single queued Local Team turn in the selected thread. Route it exclusively to this worker. Do not start the normal CLI worker for that turn. The host owns the database, turn routing and storage isolation. For a different store use team.selected_reply(reader, cid, tid, messages) and reader.finish(reply) under the same checks as team.work. Save only the final text in the original active thread.

## Caller guarantees

- Authenticate the Mac and account. Authorize the selected project, task, live thread and topic. Bind the exact turn and question. Use a separate history per authorized context. A worker number in text can veto a mismatch. It cannot select another job.
- Resolve the job home, database, event store, unique printable label and current 32 digit hexadecimal attempt from trusted records. Use safe display labels. Bind the revision to the attempt, records and selection. Advance it on changes, including changes that later reverse. Flag conflicting records.
- Supply a trusted freshness watermark in local monotonic seconds. The example limit is 60 seconds. Reading a cache does not renew it. Reject unknown freshness. Return the same snapshot from current_binding only while all guarantees still hold. Revalidate before and after observation and under the final save transaction. Hold the selection stable through commit and check access again on display.
- Use only monitor.observe. Never supply a sweep, send, recovery, retry or acknowledgement callback. A status read writes only chat state. The host must enforce the read boundary and serialize access to a task turn.

A Result cannot prove any caller binding or its own freshness. Even a valid head and message cannot distinguish two attempts with the same name. A stale same-name result mislabeled as fresh by the caller is undetectable here. The caller must provide the actual result of this observation. The record also cannot show who saw a notice, the health of other jobs or whether power can be removed.

## Offline compatibility check

From Tools/team run `python3 -B -m unittest -v test_evidence` with TMPDIR in private storage. The synthetic observer uses the Job and Result field names, types, order and defaults from rounds. For a later check with the real class, run this in a trusted integration test after importing rounds and evidence.

```python
r = rounds.Result("manifest", "verified", 0, 68, "d2" * 20)
assert "notice 68" in evidence.describe(r, "manifest")
assert evidence.describe(r, "another") is None
```

For "Did it finish? Can I go to bed?" in Delta task 317, Result("manifest", "unconfirmed") gives "Your reply may have arrived. Delivery is unconfirmed. Check delivery before any resend." The verified example gives "Finished. The selected change was verified at commit d2d2d2d2d2d2. Result notice 68 is in this thread." The reply limits the conclusion to this task.

A live check still needs a real authorized observer, the actual thread store and reconnect transport. Race a new attempt and an account change against save and display. Check the notice against the verified commit and the original answer. Compare executor, send, approval and read receipt counts before and after each status request.
