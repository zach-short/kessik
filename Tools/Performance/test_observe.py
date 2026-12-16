import json
from pathlib import Path
import shutil
import tempfile
import unittest

import observe


class ObserverTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = Path(folder.name)
        self.db = observe.connect(self.home)
        self.addCleanup(self.db.close)
        self.claude = self.home / '.claude/projects/p/s.jsonl'
        self.codex = self.home / '.codex/sessions/2026/12/01/rollout-thread.jsonl'
        self.events = self.home / 'events'
        self.events.mkdir()
        self.since = observe.stamp('2026-12-01T10:00:00Z')

    def scan(self):
        observe.collect(self.db, self.home, self.events, self.since)

    def rows(self, sql):
        return self.db.execute(sql).fetchall()

    def write(self, path, line):
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open('a') as stream:
            stream.write(line)

    def event(self, path, second, **r):
        self.write(path, json.dumps(dict(timestamp=f'2026-12-01T10:00:{second:02}Z', **r)) + '\n')

    def request(self, path, second=1, **kw):
        self.event(path, second, type='user', sessionId='s', uuid=str(second),
                   cwd='/private/SECRET', message={'content': 'SECRET'}, **kw)

    def answer(self, path, second=8, count=2, **kw):
        self.event(path, second, type='assistant', sessionId='s', effort='medium',
                   message=dict(id='msg' + path.stem, model='claude-opus-5-5', stop_reason='end_turn',
                                content='Everything passed. SECRET', usage=dict(input_tokens=5,
                                cache_read_input_tokens=7, cache_creation_input_tokens=9,
                                output_tokens=count)), **kw)

    def command(self, result):
        self.write(self.home / '.wk/slots/runs.log', '2026-12-01T10:00:06Z\tclass=xcode\tpid=8\texit='
                   + result + '\twait=1.0s\trun=2.0s\tdir=/private/SECRET\tcmd=SECRET\n')

    def codex_event(self, second, kind, **kw):
        self.event(self.codex, second, type=kind, payload=kw)

    def start_codex(self):
        self.codex_event(1, 'session_meta', id='thread', source='vscode')
        self.codex_event(2, 'event_msg', type='task_started', turn_id='tid', root_turn_id='tid')
        self.codex_event(3, 'turn_context', turn_id='tid', cwd='/private/SECRET', effort='high')

    def test_self_report_cannot_override_exit(self):
        self.request(self.claude)
        self.command('65')
        self.answer(self.claude)
        self.scan()
        self.assertEqual(self.rows('SELECT state,tokens,nonzero FROM measurements JOIN requests ON root=id'),
                         [('ended', 23, 1)])
        self.assertNotIn('SECRET', '\n'.join(self.db.iterdump()) + observe.report(self.db) + str(list(observe.recent(self.db))))
        self.assertIn('ungraded', next(observe.recent(self.db)))

    def test_parent_and_worker_time_not_summed(self):
        worker = self.claude.parent / 's/subagents/agent-a.jsonl'
        self.request(self.claude)
        self.request(self.claude, 2, toolUseResult={'agentId': 'a'})
        self.request(worker, 3, agentId='a')
        self.answer(worker, 4, agentId='a')
        self.answer(self.claude, 5)
        self.scan()
        self.assertEqual(self.rows('SELECT children,observed_tokens,last_end-started FROM requests JOIN turns ON root=id'),
                         [(1, 46, 4)])

    def test_partial_and_duplicate_streaming_replay(self):
        self.request(self.claude)
        self.answer(self.claude, count=1)
        self.answer(self.claude)
        self.write(self.claude, '{"type":"user"')
        self.scan()
        self.scan()
        self.assertEqual(self.rows('SELECT tokens FROM measurements'), [(23,)])
        self.write(self.claude, ',"sessionId":"s","timestamp":"2026-12-01T10:00:10Z","uuid":"two"}\n')
        self.scan()
        self.assertEqual(self.rows('SELECT state,tokens FROM measurements ORDER BY started'), [('ended', 23), ('open', None)])

    def test_codex_usage_and_archive_are_counted_once(self):
        self.start_codex()
        for i, response in enumerate(('a', 'b', 'b')):
            self.codex_event(4+i, 'token_usage_record', turn_id='tid', thread_id='thread', response_id=response,
                             model='gpt-6.3-astra', usage={'total_tokens': 40, 'cached_input_tokens': 10})
        self.codex_event(7, 'event_msg', type='token_count', info={'total_token_usage': {'total_tokens': 80}})
        self.codex_event(8, 'event_msg', type='turn_aborted', turn_id='tid')
        self.scan()
        archive = self.home / '.codex/archived_sessions'
        archive.mkdir()
        shutil.move(str(self.codex), archive)
        self.scan()
        self.assertEqual(self.rows('SELECT tokens,effort,state FROM measurements'), [(80, 'high', 'interrupted')])

    def test_ambiguous_workspace_does_not_assign_gate(self):
        self.start_codex()
        self.request(self.claude)
        self.answer(self.claude)
        self.command('SIGTERM')
        self.scan()
        self.assertEqual(self.rows('SELECT exit_code,turn FROM checks'), [('SIGTERM', None)])
        self.assertEqual(self.rows("SELECT tokens,finished FROM measurements WHERE engine='codex'"), [(None, None)])

    def test_job_link_and_conflict(self):
        self.request(self.claude)
        self.write(self.home / '.claude/sessions/42.json', json.dumps(dict(tmux='job-47:@1.%0', sessionId='s')))
        self.write(self.events / f'job-47-{int(self.since)+1}-needs-1.json', 'SECRET')
        self.scan()
        self.assertEqual(self.rows('SELECT count(*) FROM measurements JOIN events USING(job)'), [(1,)])
        self.assertEqual(list(observe.jobs(self.db))[-1].split()[1:3], ['needs', '1'])
        self.write(self.home / '.kessik/archived-sessions.jsonl', '{"name":"job-47","session_id":"other"}\n')
        self.scan()
        self.assertEqual(self.rows('SELECT count(*) FROM measurements JOIN events USING(job)'), [(0,)])
        self.assertEqual(self.rows('SELECT kind FROM events'), [('needs',)])
        self.assertEqual(list(observe.jobs(self.db))[-1].split()[1:3], ['needs', '0'])

    def test_job_without_session_is_visible_and_unscored(self):
        self.write(self.events / f'job-88-{int(self.since)+1}-working-1.json', 'SECRET')
        self.write(self.events / f'job-88-{int(self.since)+8}-end-2.json', 'SECRET')
        self.scan()
        self.assertEqual(list(observe.jobs(self.db))[-1].split()[1:], ['end', '0', '-', '-', '7.0', '-'])

    def test_command_count_does_not_multiply_tokens(self):
        self.request(self.claude)
        self.command('0')
        self.write(self.home / '.wk/slots/runs.log', '2026-12-01T10:00:07Z\tclass=xcode\tpid=9\texit=1'
                   + '\twait=0s\trun=1s\tdir=/private/SECRET\tcmd=SECRET\n')
        self.answer(self.claude)
        self.scan()
        self.assertEqual(self.rows('SELECT observed_tokens,commands,nonzero FROM requests'), [(23, 2, 1)])

    def test_other_profile_and_bad_line(self):
        path = self.home / '.claude-acct2/projects/p/s.jsonl'
        self.write(path, 'SECRET\n')
        self.request(path)
        self.answer(path)
        self.scan()
        self.scan()
        self.assertEqual(self.rows('SELECT malformed FROM observer'), [(1,)])
        self.assertEqual(self.rows('SELECT count(*) FROM measurements'), [(1,)])

    def test_previous_turn_and_guardian_excluded(self):
        self.request(self.claude)
        self.answer(self.claude)
        self.since += 2
        self.codex_event(3, 'session_meta', id='thread', source={'subagent': {'other': 'guardian'}})
        self.codex_event(4, 'event_msg', type='task_started', turn_id='tid')
        self.scan()
        self.assertEqual(self.rows('SELECT * FROM turns'), [])

    def test_missing_telemetry_is_unknown(self):
        self.request(self.claude)
        self.event(self.claude, 2, type='assistant', sessionId='s',
                   message=dict(id='abc', model='SECRET', usage=dict(output_tokens=3)))
        self.scan()
        self.assertEqual(self.rows('SELECT model,tokens FROM measurements'), [('unknown', None)])
        self.assertEqual(self.rows('SELECT unmetered,unfinished FROM requests'), [(1, 1)])

    def test_restrict_storage(self):
        path = self.home / '.local/state/agent-outcomes/performance.sqlite3'
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        path.chmod(0o644)
        with self.assertRaises(PermissionError):
            observe.connect(self.home)
