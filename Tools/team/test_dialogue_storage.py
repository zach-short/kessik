"""Check the independent answer replay through the stored conversation."""
from contextlib import ExitStack, closing
from pathlib import Path
import signal
import tempfile
import unittest
from unittest.mock import patch

import blind_chat
from conversation_study import agent as team


class Storage(unittest.TestCase):
    def test_blind_replies_survive_storage(self):
        direct = blind_chat.replay(team)
        answer = team.answer
        for arm, draft in blind_chat.DRAFTS.items():
            for case in direct[arm]["rows"]:
                with self.subTest(arm=arm, case=case["case"]), ExitStack() as stack:
                    folder = stack.enter_context(tempfile.TemporaryDirectory())
                    turns = blind_chat.QUESTIONS[case["case"]]
                    stack.enter_context(patch.object(team, "STATE", Path(folder)))
                    stack.enter_context(patch.object(team, "config", lambda: blind_chat.SETTINGS))
                    stack.enter_context(patch.object(signal, "alarm"))
                    stack.enter_context(patch.object(team, "answer",
                                                     lambda cfg, m: answer(cfg, m, lambda *_: draft)))
                    db = stack.enter_context(closing(team.database()))
                    with db:
                        db.executemany("INSERT INTO turns(conv_id,status,question,reply) "
                                       "VALUES(1,'done',?,?)", zip(turns[::2], turns[1::2]))
                        tid = db.execute("INSERT INTO turns(conv_id,status,question) "
                                         "VALUES(1,'queued',?)", (turns[-1],)).lastrowid
                    team.work()
                    page = team.request("conv 1 %d" % (2*tid-2))
                    self.assertEqual(page["turn"]["status"], "done")
                    self.assertEqual(page["messages"][-1]["text"], case["reply"])
                    self.assertEqual(team.request("convs")["convs"][0]["last"], case["reply"])
                    with db:
                        after = db.execute("INSERT INTO turns(conv_id,status,question) "
                                           "VALUES(1,'queued','Continue?')").lastrowid
                    self.assertEqual(team.history(db, after, 1)[-2]["content"], case["reply"])
