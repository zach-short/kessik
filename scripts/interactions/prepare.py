"""Build a disposable Home source tree. Never edit the input tree."""
import argparse
from pathlib import Path
import shutil
import subprocess
import sys

root = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("destination", type=Path)
parser.add_argument("wire", nargs="?", type=Path, default=root / "Remote/Sources/RemoteWire")
parser.add_argument("--stock", action="store_true", help="Keep the app identical to the input")
args = parser.parse_args()
dest = args.destination.resolve()
if dest.exists() or dest.is_relative_to(root):
    sys.exit("Choose a new directory outside the input tree")
dest.mkdir(parents=True)
for name in ("Config", "Kessik", "KessikTests", "UITests"):
    shutil.copytree(root / name, dest / name, ignore=shutil.ignore_patterns("Local.xcconfig"))
shutil.copy2(root / "project.yml", dest)
shutil.copy2(root / "release-notes.json", dest)
shutil.copytree(args.wire, dest / "Remote/Sources/RemoteWire")
if args.stock:
    subprocess.run(["xcodegen", "generate"], cwd=dest, check=True)
    sys.exit(0)


def insert(path, anchor, replacement):
    file = dest / "Kessik" / path
    source = file.read_text()
    if source.count(anchor) != 1:
        sys.exit(f"Review fixture adapter for {path}: expected one {anchor}")
    file.write_text(source.replace(anchor, replacement))

assistant = "Features/Assistant/"
insert(assistant + "Testing/UITestFixtures.swift", 'fixture("longChat") { longChat },', '''
            fixture("longChat") { longChat },
            fixture("dispatchDesk") {
                var data = longChat
                let review = "Review board row 143 for duplicate invoice retries"
                data.jobs = [
                    job(872, "sample-app", review, "waiting", "needs"),
                    job(143, "sample-site", "Repair broken links in the release notes", "started", "started"),
                    job(315, "sample-app", "Rebuild the offline index", "started", "started")
                ]
                data.chat[115] = message(146, "assistant", "", card: card(315, "started", "Old export request"))
                data.chat[116] = message(147, "user", "Check the invoice changes.")
                data.chat[117] = message(148, "assistant", "", card: card(872, "waiting", review))
                data.chat[118] = message(149, "assistant", "Worker 872 is reviewing row 143 in sample-app.")
                data.chat[119] = message(150, "user", "Keep the invoice history.")
                return data
            },''')
# Observe the Chat state that sample cancellation can actually change.
insert("Testing/DebugStateElement.swift", "var minimized = false", """
    var closes = 0
    var inventory = [String]()
    var conversation = ""
    var minimized = false""")
insert("Testing/DebugStateElement.swift", '"minimized": minimized,', '''
            "size": UIApplication.shared.preferredContentSizeCategory.rawValue,
            "motionReduced": UIAccessibility.isReduceMotionEnabled,
            "locale": Locale.current.identifier,
            "scale": window?.screen.scale ?? 0,
            "closes": closes, "inventory": inventory, "conversation": conversation,
            "minimized": minimized,''')
insert(assistant + "ChatView.swift", "private func noteClosed(_ id: Int) {", """
    private func noteClosed(_ id: Int) {
        #if DEBUG && targetEnvironment(simulator)
        DebugState.shared.closes += 1
        #endif""")
insert(assistant + "ChatView.swift", ".onChange(of: closeChoices)", '''
            #if DEBUG && targetEnvironment(simulator)
            .onChange(of: jobs, initial: true) { _, snapshot in
                DebugState.shared.conversation = target.instance.uuidString
                DebugState.shared.inventory = snapshot.map { job in
                    [String(job.id), job.repo, job.task, job.status, job.archivedAt ?? ""].joined(separator: "|")
                }.sorted()
            }
            #endif
            .onChange(of: closeChoices)''')
subprocess.run(["xcodegen", "generate"], cwd=dest, check=True)
