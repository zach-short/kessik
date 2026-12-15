#!/bin/bash
# Regression run on the mini. All files go to a fresh private directory.
set -euo pipefail
umask 077
export HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_HUB_DISABLE_TELEMETRY=1
export DO_NOT_TRACK=1 TOKENIZERS_PARALLELISM=false QT_QPA_PLATFORM=offscreen
P="$HOME/Services/kessik-local/vision/env/bin/python"
B=Mac/Desktop
D=build/mac-desktop-proof
Q=$(mktemp -d build/reach-compound-XXXXXX)
echo "Private evidence in $Q"

extract_revision() {
    mkdir "$Q/$1"
    git archive "$2" Mac/Desktop | tar -xf - -C "$Q/$1"
}
extract_revision original 5c7e2f70b3753462b4eff5d9b9d5ae5ede7cfb58
extract_revision a dfc097543c5d0f9403c3cf66b09803828b486eba
extract_revision b cd1b19b6ee47bcbd647d7042b07b8c93cea5bb44
extract_revision c 128f635d6360bb6f91015151c62bd1aecb46b5f6
work="$Q/original/Mac/Desktop"
cp "$B/complex.json" "$Q/unseen.json"
"$P" -IB "$work/unseen.py" "$Q/original-apple.json" 732914
"$P" -IB - "$Q" "$work" <<'PY'
import json, pathlib, sys
base, work = map(pathlib.Path, sys.argv[1:])
cases = json.loads((base/"original-apple.json").read_bytes()) + json.loads((work/"extra.json").read_bytes())
for c in cases:
    for field in ("id", "app"):
        c[field] = c[field].replace("Blender", "Godot")
(base/"regression.json").write_text(json.dumps(cases, indent=2))
PY
cat > "$Q/fixed.sha" <<EOF
13c2fd83bef8e4bdf5eee0cb43f1d4d8ed602825312082953604385200d1486a  $work/compound.json
740757057a577defed1db52747ee0a8570179d1de1110d1c30219d9f0a523d17  $work/compound_scene.json
9f7a759a016e94fa937b30cc99ec376fad3419b0c75ad1a387d76fa4fac28caf  $Q/unseen.json
8002c116bc8d3d90ac3f3b5a84dd74b6cbbae5b6a7a9a1d76a3da91d7b6384b0  $Q/regression.json
4750d95a2162829e127a94e83ac350d498d02070aab216c4687da48804a06ffb  $HOME/Services/kessik-local/vision/models/qwen/model.safetensors
EOF
shasum -a 256 -c "$Q/fixed.sha"
"$P" -IB "$B/test_precision.py"
"$P" -IB "$B/test_selectors.py"
osacompile -o "$Q/apple.scpt" "$work/apple.applescript"
deny='(version 1)(allow default)(deny network*)'
unix="$deny(allow network* (local unix-socket))"

measure_round() {
    local b="$Q/$1/Mac/Desktop" x="$Q/$2"
    local file="$work/compound.json" scenes="$work/compound_scene.json"
    if [[ "$#" == 3 ]]; then file="$3"; scenes="$3"; fi
    mkdir "$x"
    { cat "$b/session.applescript"; sed -n '/^on textState(doc)/,$p' "$b/apple.applescript"; } > "$x/session.applescript"
    osacompile -o "$x/apple.scpt" "$b/apple.applescript"
    osacompile -o "$x/session.scpt" "$x/session.applescript"
    {
        date -u
        uptime
        "$P" -IBu "$b/precision.py" "$D" "$x/transfer" "$file" TextEdit Pages Numbers
        /usr/bin/sandbox-exec -p "$unix" "$P" -IBu "$b/precision.py" "$D" "$x/transfer" "$file" Chrome
        /usr/bin/sandbox-exec -p "$deny" "$P" -IBu "$b/precision.py" "$D" "$x/transfer" "$scenes" Godot
        date -u
        uptime
    } 2>&1 | tee "$Q/$2.log"
}

if [[ "$#" == 1 && "$1" == --prepare ]]; then exit 0; fi
if [[ "$#" != 0 ]]; then echo "Usage: bash Mac/Desktop/compound.sh [--prepare]" >&2; exit 2; fi
measure_round original start
for version in a b c; do
    measure_round "$version" "$version"1
    measure_round "$version" "$version"2
done
measure_round original end
measure_round c unseen "$Q/unseen.json"
measure_round c regression "$Q/regression.json"
shasum -a 256 -c "$Q/fixed.sha"
"$P" -IB "$B/compound_audit.py" "$Q" unseen regression c1 c2 start end a1 a2 b1 b2
"$P" -IB "$B/compound_report.py" "$Q"
echo "$Q/Reach - Compound tasks.html"
