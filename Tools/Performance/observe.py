"""Observe local host events. Never request work or treat replies as verdicts."""
import argparse
from contextlib import closing
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import stat
import time

SCHEMA = """
CREATE TABLE IF NOT EXISTS observer(
    singleton INTEGER PRIMARY KEY CHECK(singleton=1), since REAL, salt BLOB,
    scanned REAL, unreadable INTEGER DEFAULT 0, malformed INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS cursors(
    source TEXT PRIMARY KEY, inode INTEGER, position INTEGER, context TEXT);
CREATE TABLE IF NOT EXISTS turns(
    id TEXT PRIMARY KEY, engine TEXT, session TEXT, workspace TEXT, role TEXT,
    started REAL, finished REAL, state TEXT DEFAULT 'open', effort TEXT);
CREATE TABLE IF NOT EXISTS workers(session TEXT PRIMARY KEY, parent TEXT);
CREATE TABLE IF NOT EXISTS usage(
    response TEXT PRIMARY KEY, turn TEXT, model TEXT, tokens INTEGER);
CREATE INDEX IF NOT EXISTS usage_turn ON usage(turn);
CREATE TABLE IF NOT EXISTS runs(
    id TEXT PRIMARY KEY, workspace TEXT, started REAL, finished REAL,
    slot TEXT, exit_code TEXT, wait REAL, duration REAL);
CREATE TABLE IF NOT EXISTS jobs(id TEXT PRIMARY KEY, session TEXT, conflict INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS events(
    id TEXT PRIMARY KEY, job TEXT, at REAL, kind TEXT);
CREATE VIEW IF NOT EXISTS measurements AS
  SELECT t.*, w.parent, j.id AS job,
         CASE WHEN count(DISTINCT u.model)>1 THEN 'mixed' ELSE min(u.model) END AS model,
         CASE WHEN count(u.response)=count(u.tokens) THEN sum(u.tokens) END AS tokens
  FROM turns t LEFT JOIN usage u ON u.turn=t.id
  LEFT JOIN workers w ON w.session=t.session
  LEFT JOIN jobs j ON j.session=t.session AND j.conflict=0
  GROUP BY t.id;
CREATE VIEW IF NOT EXISTS checks AS
  SELECT r.*, CASE WHEN count(t.id)=1 AND count(t.finished)=1 THEN min(t.id) END AS turn
  FROM runs r LEFT JOIN turns t ON t.workspace=r.workspace
    AND t.started<=r.started AND (t.finished IS NULL OR t.finished>=r.finished)
  GROUP BY r.id;
CREATE VIEW IF NOT EXISTS requests AS
  WITH RECURSIVE family(root,id) AS (
    SELECT id,id FROM measurements WHERE role<>'worker'
    UNION
    SELECT family.root,m.id FROM family JOIN measurements m ON m.parent=family.id
  ), observations AS (
    SELECT family.root, m.id, m.finished, m.tokens,
           count(c.id) AS runs, sum(CASE WHEN c.exit_code<>'0' THEN 1 ELSE 0 END) AS failures
    FROM family JOIN measurements m USING(id) LEFT JOIN checks c ON c.turn=m.id
    GROUP BY family.root,m.id
  )
  SELECT root, count(*)-1 AS children, sum(tokens) AS observed_tokens,
         count(*)-count(tokens) AS unmetered, count(*)-count(finished) AS unfinished,
         max(finished) AS last_end, sum(runs) AS commands, sum(failures) AS nonzero
  FROM observations GROUP BY root;
"""

EFFORT = {'minimal', 'low', 'medium', 'high', 'xhigh', 'max', 'none'}
JOB = re.compile(r'job-([1-9][0-9]{0,11})')
EVENT = re.compile(r'job-([1-9][0-9]{0,11})-([0-9]{10})(?:-([0-9]{1,6}))?-(working|needs|stop|end)(?:-[0-9]+)?\.json')
LIMIT = 16 * 1024 * 1024


def stamp(value):
    dt = datetime.fromisoformat(value.replace('Z', '+00:00'))
    if dt.tzinfo is None:
        raise ValueError
    return dt.timestamp()


def secure_file(path):
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1:
        raise ValueError
    return info


def connect(home):
    root = home / '.local/state/agent-outcomes'
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    if root.is_symlink() or root.stat().st_uid != os.getuid() or root.stat().st_mode & 0o077:
        raise PermissionError('Expected a private directory')
    path = root / 'performance.sqlite3'
    try:
        path.touch(mode=0o600, exist_ok=False)
    except FileExistsError:
        if secure_file(path).st_mode & 0o077:
            raise PermissionError('Expected a private database')
    db = sqlite3.connect(path, timeout=15)
    db.executescript(SCHEMA)
    return db


def number(value):
    return type(value) is int and 0 <= value <= 10**12


class Observer:
    def __init__(self, db, since):
        self.sql = db.execute
        self.sql('INSERT OR IGNORE INTO observer(singleton,since,salt) VALUES(1,?,randomblob(32))', (since,))
        self.since, self.salt = self.sql('SELECT since,salt FROM observer').fetchone()
        self.unreadable = self.malformed = 0

    def key(self, *parts):
        raw = json.dumps(parts, separators=(',', ':')).encode()
        return hashlib.blake2b(raw, key=self.salt, digest_size=16).hexdigest()

    def start(self, turn, engine, session, cwd, role, at):
        folder = self.key('workspace', os.path.normpath(cwd)) if cwd else None
        self.sql('INSERT OR IGNORE INTO turns(id,engine,session,workspace,role,started) VALUES(?,?,?,?,?,?)',
                 (turn, engine, session, folder, role, at))

    def finish(self, turn, at, state):
        self.sql("UPDATE turns SET finished=?,state=? WHERE id=? AND started<=? AND state='open'",
                 (at, state, turn, at))

    def record(self, turn, engine, identity, model, effort, tokens):
        if not identity or not isinstance(identity, str):
            self.malformed += 1
            return
        if not isinstance(model, str) or not re.fullmatch(r'(?:gpt-|codex-|claude-|o[134])[a-z0-9._-]{1,62}', model):
            model = 'unknown'
        if isinstance(effort, str) and effort in EFFORT:
            self.sql('UPDATE turns SET effort=coalesce(effort,?) WHERE id=?', (effort, turn))
        self.sql("""INSERT INTO usage VALUES(?,?,?,?)
                    ON CONFLICT(response) DO UPDATE SET tokens=excluded.tokens
                    WHERE usage.turn=excluded.turn AND (usage.tokens IS NULL OR excluded.tokens>usage.tokens)""",
                 (self.key(engine, identity), turn, model, tokens))

    def codex(self, r, c, path):
        kind, a = r['type'], r.get('payload', {})
        if kind == 'session_meta':
            c.clear()
            if a.get('id') and path.stem.endswith(a['id']):
                source = a.get('source')
                c.update(session=self.key('codex', a['id']), guardian=isinstance(source, dict)
                         and source.get('subagent') == {'other': 'guardian'})
            return
        if not c.get('session') or c['guardian']:
            return
        at = stamp(r['timestamp'])
        if at < self.since or kind not in ('event_msg', 'turn_context', 'token_usage_record'):
            return
        event, tid = a.get('type'), a.get('turn_id')
        if not tid:
            return
        turn = self.key('turn', tid)
        if kind == 'event_msg' and event == 'task_started':
            root = a.get('root_turn_id')
            child = root and root != tid
            self.start(turn, 'codex', turn if child else c['session'], None, 'worker' if child else 'lead', at)
            if child:
                self.sql('INSERT OR IGNORE INTO workers VALUES(?,?)', (turn, self.key('turn', root)))
            c.update(turn=turn, effort=None)
        elif turn != c.get('turn'):
            return
        elif kind == 'turn_context':
            effort = a.get('effort')
            c['effort'] = effort if effort in EFFORT else None
            if a.get('cwd'):
                self.sql('UPDATE turns SET workspace=?, effort=? WHERE id=?',
                         (self.key('workspace', os.path.normpath(a['cwd'])), c['effort'], turn))
        elif kind == 'token_usage_record':
            if self.key('codex', a['thread_id']) != c['session']:
                return
            tokens = a['usage'].get('total_tokens')
            self.record(turn, 'codex', a.get('response_id'), a.get('model'), c['effort'],
                        tokens if number(tokens) else None)
        elif event in ('task_complete', 'turn_aborted', 'task_failed'):
            self.finish(turn, at, {'task_complete': 'ended', 'turn_aborted': 'interrupted',
                                   'task_failed': 'error'}[event])

    def claude(self, r, c, path):
        if r.get('type') not in ('user', 'assistant', 'system') or not r.get('timestamp'):
            return
        at = stamp(r['timestamp'])
        if at < self.since:
            return
        sid, agent = r.get('sessionId'), r.get('agentId')
        if not sid or (agent and (path.stem != 'agent-' + agent or path.parent.parent.name != sid)):
            return
        if not agent and path.stem != sid:
            return
        session = self.key('claude', sid, agent)
        turn = c.get('turn')
        m = r.get('message') or {}
        if r['type'] == 'user':
            result = r.get('toolUseResult')
            if isinstance(result, dict) and result.get('agentId') and turn:
                self.sql('INSERT OR IGNORE INTO workers VALUES(?,?)',
                         (self.key('claude', sid, result['agentId']), turn))
            if turn and agent and r.get('toolEndsTurn') is True and isinstance(result, dict) and result.get('success') is True:
                self.finish(turn, at, 'ended')
                c['closed'] = True
            content = m.get('content')
            if (r.get('isMeta') or 'toolUseResult' in r or not r.get('uuid') or
                    (isinstance(content, list) and any(isinstance(b, dict) and b.get('type') == 'tool_result'
                                                       for b in content))):
                return
            new_turn = self.key('claude-turn', session, r['uuid'])
            if new_turn == turn:
                return
            if turn and c.get('closed') is False:
                self.finish(turn, at, 'superseded')
            role = 'worker' if agent else ('lead' if r.get('turnOrigin') in (None, 'human') else 'continuation')
            turn = new_turn
            self.start(turn, 'claude', session, r.get('cwd'), role, at)
            c.update(turn=turn, closed=False)
        elif turn and r['type'] == 'assistant':
            if r.get('isApiErrorMessage'):
                self.finish(turn, at, 'error')
                c['closed'] = True
                return
            counts = m.get('usage') or {}
            units = [counts.get(k) for k in ('input_tokens', 'output_tokens',
                                             'cache_creation_input_tokens', 'cache_read_input_tokens')]
            self.record(turn, 'claude', m.get('id'), m.get('model'), r.get('perTurnEffort') or r.get('effort'),
                        sum(units) if all(map(number, units)) else None)
            if m.get('stop_reason') in ('end_turn', 'stop_sequence', 'max_tokens', 'refusal'):
                self.finish(turn, at, 'ended' if m['stop_reason'] in ('end_turn', 'stop_sequence') else 'interrupted')
                c['closed'] = True
        elif turn and r.get('subtype') == 'turn_duration':
            self.finish(turn, at, 'ended')
            c['closed'] = True

    def run(self, line):
        parts = line.rstrip().split('\t')
        at = stamp(parts[0])
        if at < self.since:
            return
        data = dict(field.split('=', 1) for field in parts[1:7])
        if not re.fullmatch(r'[0-9]{1,3}|SIG[A-Z]{2,8}', data['exit']):
            raise ValueError
        wait, duration = [float(data[k].rstrip('s')) for k in ('wait', 'run')]
        if not (0 <= wait < 1e8 and 0 <= duration < 1e8):
            raise ValueError
        slot = data['class'] if data['class'] in ('xcode', 'xcode-phone', 'heavy', 'check', 'godot', 'godot-matrix') else 'other'
        self.sql('INSERT OR IGNORE INTO runs VALUES(?,?,?,?,?,?,?,?)',
                 (self.key('run', at, data['pid'], data['dir']), self.key('workspace', os.path.normpath(data['dir'])),
                  at - duration - wait, at, slot, data['exit'], wait, duration))

    def bind(self, name, session):
        match = JOB.fullmatch(name)
        if match and session:
            self.sql("""INSERT INTO jobs(id,session) VALUES(?,?)
                        ON CONFLICT(id) DO UPDATE SET conflict=1 WHERE session<>excluded.session""",
                     (self.key('job', match[1]), self.key('claude', session, None)))
            self.sql('UPDATE jobs SET conflict=1 WHERE session IN (SELECT session FROM jobs GROUP BY session HAVING count(*)>1)')

    def tail(self, path, kind):
        if path.is_symlink():
            return
        info = secure_file(path)
        if info.st_mtime < self.since:
            return
        source = self.key(kind, str(path))
        prev = self.sql('SELECT inode,position,context FROM cursors WHERE source=?', (source,)).fetchone()
        pos, ctx = (prev[1], json.loads(prev[2])) if prev and prev[0] == info.st_ino and prev[1] <= info.st_size else (0, {})
        if pos == info.st_size:
            return
        with path.open('rb') as stream:
            stream.seek(pos)
            while pos < info.st_size:
                line = stream.readline(LIMIT)
                large = len(line) == LIMIT
                while line and not line.endswith(b'\n'):
                    line = stream.readline(LIMIT)
                if not line:
                    break
                pos = stream.tell()
                if large:
                    self.malformed += 1
                    continue
                try:
                    if kind == 'run':
                        self.run(line.decode())
                    elif kind == 'archive':
                        item = json.loads(line)
                        self.bind(item['name'], item['session_id'])
                    elif kind == 'codex':
                        self.codex(json.loads(line), ctx, path)
                    else:
                        self.claude(json.loads(line), ctx, path)
                except (ValueError, KeyError, TypeError, OverflowError, AttributeError, RecursionError):
                    self.malformed += 1
        self.sql('INSERT OR REPLACE INTO cursors VALUES(?,?,?,?)', (source, info.st_ino, pos, json.dumps(ctx)))

    def scan(self, home, events):
        for folder, pattern, kind in (
            (home / '.codex/sessions', '*/*/*/*.jsonl', 'codex'),
            (home / '.codex/archived_sessions', '*.jsonl', 'codex'),
            (home / '.wk/slots', 'runs.log', 'run'),
            (home / '.kessik', 'archived-sessions.jsonl', 'archive'),
            *((home / profile / 'projects', pattern, 'claude') for profile in ('.claude', '.claude-acct2')
              for pattern in ('*/*.jsonl', '*/*/subagents/agent-*.jsonl')),
        ):
            for path in folder.glob(pattern):
                try:
                    self.tail(path, kind)
                except (OSError, ValueError):
                    self.unreadable += 1
        for profile in ('.claude', '.claude-acct2'):
            for path in (home / profile / 'sessions').glob('*.json'):
                try:
                    if secure_file(path).st_size < 65536:
                        item = json.loads(path.read_bytes())
                        self.bind((item.get('tmux') or '').split(':')[0], item.get('sessionId'))
                except (OSError, ValueError, AttributeError, TypeError):
                    self.unreadable += 1
        for path in events.glob('job-*.json'):
            match = EVENT.fullmatch(path.name)
            if match:
                job, at, micros, kind = match.groups()
                ts = int(at) + int(micros or 0) / 1e6
                if ts >= self.since:
                    self.sql('INSERT OR IGNORE INTO events VALUES(?,?,?,?)',
                             (self.key(path.name), self.key('job', job), ts, kind))
        self.sql('UPDATE observer SET scanned=?, unreadable=?, malformed=malformed+?',
                 (time.time(), self.unreadable, self.malformed))


def collect(db, home, events, since):
    with db:
        db.execute('BEGIN IMMEDIATE')
        Observer(db, since).scan(home, events)


def recent(db):
    yield 'Recent requests with linked workers. Host exits only. Quality remains ungraded.'
    yield 'Start (UTC)       Request   Engine   Model                       State          Workers Tokens seen  Seconds  Exits (nonzero/all)'
    for at, key, engine, model, state, children, tokens, missing, seconds, failures, runs in db.execute("""
        SELECT started,id,engine,model,state,children,observed_tokens,unmetered,
               CASE WHEN unfinished=0 THEN last_end-started END,nonzero,commands
        FROM requests JOIN measurements ON root=id ORDER BY started DESC LIMIT 30"""):
        start = datetime.fromtimestamp(at, timezone.utc).strftime('%Y-%m-%d %H:%M')
        duration = '-' if seconds is None else f'{seconds:.1f}'
        usage = '-' if tokens is None else str(tokens) + ('+' if missing else '')
        yield f'{start}  {key[:8]}  {engine:8} {model or "unknown":27} {state:14} {children:7} {usage:>11} {duration:>8}  {failures}/{runs}'
    yield 'A plus sign means at least one linked turn lacks usage. A dash means unknown.'


def jobs(db):
    yield 'Kessik job events. A stop means waiting. An end does not establish success.'
    yield 'Job key   Last event  Requests  Workers  Tokens seen  Span (s)  Exits (nonzero/all)'
    for job, kind, count, children, tokens, missing, span, failures, runs in db.execute("""
        WITH activity AS (
          SELECT job,min(at) AS first,max(at) AS last,
                 (SELECT kind FROM events x WHERE x.job=e.job ORDER BY at DESC,id DESC LIMIT 1) AS kind
          FROM events e GROUP BY job
        )
        SELECT a.job,a.kind,count(r.root),sum(children),sum(observed_tokens),sum(unmetered),
               CASE WHEN a.kind='end' AND a.last>a.first THEN a.last-a.first END,
               sum(nonzero),sum(commands)
        FROM activity a LEFT JOIN measurements m ON m.job=a.job
        LEFT JOIN requests r ON r.root=m.id GROUP BY a.job ORDER BY a.last DESC LIMIT 30"""):
        duration = '-' if span is None else f'{span:.1f}'
        usage = '-' if tokens is None else str(tokens) + ('+' if missing else '')
        exits = '-' if runs is None else f'{failures}/{runs}'
        yield f'{job[:8]}  {kind:10}  {count:8}  {children if children is not None else "-":7}  {usage:>11}  {duration:>8}  {exits}'


def report(db):
    status = db.execute('SELECT since,scanned,unreadable,malformed FROM observer').fetchone()
    if not status:
        return 'No scans yet.'
    utc = lambda ts: datetime.fromtimestamp(ts, timezone.utc).isoformat(timespec='seconds')
    lines = [f'Kessik performance from {utc(status[0])} to {utc(status[1])}',
             f'Unreadable sources {status[2]}   Skipped records {status[3]}',
             'Host observations only. Quality requires independent review.',
             'Engine   Model                       Effort   Role          Turns Ended Metered Tokens observed Seconds*']
    for engine, model, effort, role, count, ended, metered, tokens, elapsed in db.execute("""
        SELECT engine,model,effort,role,count(*),sum(state='ended'),count(tokens),sum(tokens),
               avg(CASE WHEN state='ended' THEN finished-started END)
        FROM measurements GROUP BY engine,model,effort,role ORDER BY 1,2,3,4"""):
        mean = '-' if elapsed is None else f'{elapsed:.1f}'
        lines.append(f'{engine:8} {model or "unknown":27} {effort or "-":8} {role:13} {count:5} {ended:5} {metered:7} {tokens if tokens is not None else "-":15} {mean:>7}')
    lines.append('* Mean elapsed seconds per ended turn. Worker rows are separate. A turn can be part of a larger task.')
    for slot, runs, ok, linked, wait in db.execute("SELECT slot,count(*),sum(exit_code='0'),count(turn),sum(wait) FROM checks GROUP BY slot"):
        lines.append(f'{slot} commands {runs}, zero exits {ok}, nonzero {runs-ok}, unique turn matches {linked}, queue {wait:.1f}s')
    jobs, linked = db.execute('SELECT count(DISTINCT job),count(DISTINCT jobs.session) FROM events LEFT JOIN jobs ON jobs.id=job AND conflict=0').fetchone()
    lines.append(f'Kessik jobs with events {jobs}, linked sessions {linked}. Missing evidence stays unknown.')
    return '\n'.join(lines)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('command', choices=('scan', 'report', 'recent', 'jobs'), default='report', nargs='?')
    args = parser.parse_args()
    os.umask(0o077)
    with closing(connect(Path.home())) as connection:
        if args.command == 'scan':
            collect(connection, Path.home(), Path('/Users/Shared/home-agent/events'), time.time())
        elif args.command == 'recent':
            print('\n'.join(recent(connection)))
        elif args.command == 'jobs':
            print('\n'.join(jobs(connection)))
        else:
            print(report(connection))
