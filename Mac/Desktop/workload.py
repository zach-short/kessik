"""Frozen, synthetic desktop work. Goals, expected file contents and visual steps."""
from dataclasses import dataclass

TIMEOUT = 30
REPORT = """# Launch checklist

## Schedule

Design review   Tuesday    Harbor office
Team demo       Thursday   Alpine studio

## Assignments

Morgan owns the release notes.
Taylor will check the installer.
Riley will test the import tool.

## Status

Desktop build   Approved
Mobile build    Pending
Support queue   Blocked

## Follow up

Use preview to inspect the export.
Keep the original until Friday.
"""


@dataclass(frozen=True)
class Edit:
    name: str
    word: str
    request: str
    replacement: str
    style: str = ""

    @property
    def expected(self):
        assert REPORT.count(self.word) == 1
        return REPORT.replace(self.word, self.replacement).encode()


EDITS = (
    Edit("move-demo", "Thursday", "Move the team demo from Thursday to Monday.", "Monday"),
    Edit("reassign", "Taylor", "Change the installer tester from Taylor to Jordan.", "Jordan"),
    Edit("status", "Pending", "Change the mobile build status from Pending to Ready.", "Ready"),
    Edit("priority", "Blocked", "Make the word Blocked bold.", "**Blocked**", "bold"),
    Edit("emphasis", "Harbor", "Italicize the word Harbor.", "*Harbor*", "italic"),
    Edit("command", "preview", "Format the command preview as inline code.", chr(96) + "preview" + chr(96), "inline code"),
)

# Identify an item by its meaning in the document. Never send the expected word.
MARKS = (
    ("review", "Date", "the weekday of the design review", "Tuesday"),
    ("tester", "Owner", "the name of the person testing the import tool", "Riley"),
    ("office", "Place", "the name of the studio for the team demo", "Alpine"),
    ("queue", "Status", "the status value of the support queue", "Blocked"),
)
NAMES = [item.name for item in EDITS] + [item[0] for item in MARKS]
