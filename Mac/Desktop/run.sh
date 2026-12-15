#!/bin/bash
set -euo pipefail
umask 077
base=$(cd "$(dirname "$0")" && pwd)
root="$HOME/Services/kessik-local/vision"
export HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_HUB_DISABLE_TELEMETRY=1
export DO_NOT_TRACK=1 TOKENIZERS_PARALLELISM=false QT_QPA_PLATFORM=offscreen
exec /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' \
    "$root/env/bin/python" -IB "$base/run.py" "$root" "${1:?Specify a new output folder}" "${2:-vision}"
