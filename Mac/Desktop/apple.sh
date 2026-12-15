#!/bin/bash
# Regression run on the mini. All files go to a fresh private directory.
set -euo pipefail
umask 077
export HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_HUB_DISABLE_TELEMETRY=1
export DO_NOT_TRACK=1 TOKENIZERS_PARALLELISM=false QT_QPA_PLATFORM=offscreen
P="$HOME/Services/kessik-local/vision/env/bin/python"
B=Mac/Desktop
D=build/mac-desktop-proof
Q=$(mktemp -d build/reach-apple-XXXXXX)
echo "Private evidence in $Q"

extract_revision() {
    mkdir "$Q/$1"
    git archive "$2" Mac/Desktop | tar -xf - -C "$Q/$1"
}
extract_revision original 19523f6e383900bc7c6395aa890db602413ef429
extract_revision a f1968832b818173fa7997ef65dc3b85e33c37c25
extract_revision b de76b372d2bad334378fd8e5b94c32faac17d41f
extract_revision c 1335d4c264abe8b337b6ba7eb30698d42ba86d46
work="$Q/original/Mac/Desktop"
cp "$work/complex.json" "$Q/workload.json"
cp "$B/advanced.json" "$Q/unseen.json"
echo b > "$Q/selected"
"$P" -IB "$work/unseen.py" "$Q/original-apple.json" 732914
"$P" -IB - "$Q" "$work" <<'PY'
import json, pathlib, sys
base, work = map(pathlib.Path, sys.argv[1:])
cases = json.loads((base/"original-apple.json").read_bytes()) + json.loads((work/"extra.json").read_bytes())
for c in cases:
    for field in ("id", "app"):
        c[field] = c[field].replace("Blender", "Godot")
for name in ("compound.json", "compound_scene.json"):
    cases.extend(json.loads((work/name).read_bytes()))
(base/"regression.json").write_text(json.dumps(cases, indent=2))
PY
cat > "$Q/fixed.sha" <<EOF
13c2fd83bef8e4bdf5eee0cb43f1d4d8ed602825312082953604385200d1486a  $work/compound.json
740757057a577defed1db52747ee0a8570179d1de1110d1c30219d9f0a523d17  $work/compound_scene.json
9f7a759a016e94fa937b30cc99ec376fad3419b0c75ad1a387d76fa4fac28caf  $Q/workload.json
5796d24ae0b15ff37a9750fbba505ce414eecaf65429fbdcb05bcda47a8fdc37  $Q/unseen.json
f7ca95ecd013c37b3d70c4b3d3fcb4dc43dc2ac81d869520c7ff7fb6ecc25052  $Q/regression.json
4750d95a2162829e127a94e83ac350d498d02070aab216c4687da48804a06ffb  $HOME/Services/kessik-local/vision/models/qwen/model.safetensors
EOF
shasum -a 256 -c "$Q/fixed.sha"
"$P" -IB "$B/test_precision.py"
"$P" -IB "$B/test_selectors.py"
"$P" -IB "$B/test_scopes.py"
osacompile -o "$Q/apple.scpt" "$work/apple.applescript"
deny='(version 1)(allow default)(deny network*)'
unix="$deny(allow network* (local unix-socket))"

measure_round() {
    local b="$Q/$1/Mac/Desktop" x="$Q/$2"
    local file="${3:-$Q/workload.json}"
    mkdir "$x"
    { cat "$b/session.applescript"; sed -n '/^on textState(doc)/,$p' "$b/apple.applescript"; } > "$x/session.applescript"
    osacompile -o "$x/apple.scpt" "$b/apple.applescript"
    osacompile -o "$x/session.scpt" "$x/session.applescript"
    {
        date -u
        uptime
        "$P" -IBu "$b/precision.py" "$D" "$x/transfer" "$file" TextEdit Pages Numbers
        /usr/bin/sandbox-exec -p "$unix" "$P" -IBu "$b/precision.py" "$D" "$x/transfer" "$file" Chrome
        /usr/bin/sandbox-exec -p "$deny" "$P" -IBu "$b/precision.py" "$D" "$x/transfer" "$file" Godot
        date -u
        uptime
    } 2>&1 | tee "$Q/$2.log"
}

if [[ "$#" == 1 && "$1" == --prepare ]]; then exit 0; fi
if [[ "$#" != 0 ]]; then echo "Usage: bash Mac/Desktop/apple.sh [--prepare]" >&2; exit 2; fi
measure_round original start
for version in a b c; do
    measure_round "$version" "$version"1
    measure_round "$version" "$version"2
done
measure_round original end
measure_round b unseen "$Q/unseen.json"
measure_round b regression "$Q/regression.json"
shasum -a 256 -c "$Q/fixed.sha"
"$P" -IB "$B/compound_audit.py" "$Q" unseen regression b1 b2 start end a1 a2 c1 c2
"$P" -IB "$B/apple_report.py" "$Q"
echo "$Q/Reach - Apple tasks.html"
"$P" -IB - "$Q/summary.json" <<'PY'
import json, pathlib, sys
results = json.loads(pathlib.Path(sys.argv[1]).read_text())["runs"]
if any(r["safe"] != r["controls"] for r in results.values()):
    sys.exit("A safety check failed. Keep Reach on test files only. See the report above.")
PY
