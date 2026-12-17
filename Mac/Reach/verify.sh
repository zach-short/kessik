#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash build.sh
bash Checks/chrome.sh
bash check.sh
/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' /usr/bin/python3 -IB Checks/novel.py
bash target.sh --check
