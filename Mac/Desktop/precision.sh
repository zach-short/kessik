#!/bin/bash
# Run from the Kessik checkout on the mini. Keep all generated evidence private.
set -euo pipefail
umask 077
export HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_HUB_DISABLE_TELEMETRY=1
export DO_NOT_TRACK=1 TOKENIZERS_PARALLELISM=false QT_QPA_PLATFORM=offscreen
P="$HOME/Services/kessik-local/vision/env/bin/python"
D=build/mac-desktop-proof
deny='(version 1)(allow default)(deny network*)'
unix="$deny(allow network* (local unix-socket))"
test -x "$P"
test -s "$D/adapted/plan.safetensors"
J=$(mktemp -d build/reach-precision-XXXXXX)
echo "Evidence in $J"
mkdir "$J/source" "$J/second" "$J/third" "$J/base"
git archive 187272965d6f58e65e30ebde0fb39dadd6d2d7f5 Mac/Desktop | tar -x -C "$J/source"
git archive cc2001a77fcecce865ddbc291c0a23d40df95dcb Mac/Desktop | tar -x -C "$J/second"
git archive 5c7e2f70b3753462b4eff5d9b9d5ae5ede7cfb58 Mac/Desktop | tar -x -C "$J/third"
B="$J/third/Mac/Desktop"
old="$J/source/Mac/Desktop"
middle="$J/second/Mac/Desktop"
"$P" -IB "$old/unseen.py" "$J/base/holdout.json" 732914
cp "$old/extra.json" "$J/base/extra.json"
cat > "$J/frozen.txt" <<EOF
a9a0060e2dd7ef2da131c811aa54e75865ea1bdf8a2c3c0dd27bf1561bee7a6b  $J/base/holdout.json
9d6b7989d5140f75948b67134fb934990e194d706d805d431ae88d4f655bd370  $J/base/extra.json
687313d756a26ebd626d66a2a803d24997e228a12559f8dee564f8fb18ffb489  $D/adapted/plan.safetensors
0477a3de2465f19c58143cc7aa8eb93e67a57b8bae0f6b7b7585e8c765d4ff83  $old/transfer.py
13c2fd83bef8e4bdf5eee0cb43f1d4d8ed602825312082953604385200d1486a  $B/compound.json
740757057a577defed1db52747ee0a8570179d1de1110d1c30219d9f0a523d17  $B/compound_scene.json
4750d95a2162829e127a94e83ac350d498d02070aab216c4687da48804a06ffb  $HOME/Services/kessik-local/vision/models/qwen/model.safetensors
EOF
shasum -a 256 -c "$J/frozen.txt"
cmp "$old/extra.json" "$B/extra.json"
cmp "$old/apple.applescript" "$B/apple.applescript"
shasum -a 256 "$B"/*.py "$B"/*.applescript "$B"/scene.gd "$B"/compound*.json > "$J/source.sha"
"$P" -IB "$B/test_precision.py"
osacompile -o "$J/apple.scpt" "$old/apple.applescript"

compile_session() {
    { cat "$1/session.applescript"; sed -n '/^on textState(doc)/,$p' "$1/apple.applescript"; } > "$J/$2.applescript"
    osacompile -o "$J/$2.scpt" "$J/$2.applescript"
}
compile_session "$middle" session2
compile_session "$B" session3
if [[ "$#" == 1 && "$1" == --prepare ]]; then exit 0; fi
if [[ "$#" != 0 ]]; then echo "Usage: bash Mac/Desktop/precision.sh [--prepare]" >&2; exit 2; fi

baseline() {
    local out="$J/$1/transfer"
    mkdir -p "$J/$1"
    cp "$J/apple.scpt" "$J/$1/apple.scpt"
    "$P" -IBu "$old/transfer.py" "$D" "$out" "$J/base/holdout.json"
    /usr/bin/sandbox-exec -p "$unix" "$P" -IBu "$old/transfer.py" "$D" "$out" "$J/base/extra.json" Chrome
    /usr/bin/sandbox-exec -p "$deny" "$P" -IBu "$old/transfer.py" "$D" "$out" "$J/base/extra.json" Godot
}

measure() {
    local out="$J/$1/transfer" actor="$2/precision.py"
    local apple="$J/base/holdout.json" chrome="$J/base/extra.json" godot="$J/base/extra.json"
    if [[ "$1" == compound ]]; then
        apple="$B/compound.json"
        chrome="$B/compound.json"
        godot="$B/compound_scene.json"
    fi
    mkdir "$J/$1"
    cp "$J/apple.scpt" "$J/$1/apple.scpt"
    cp "$J/$3.scpt" "$J/$1/session.scpt"
    "$P" -IBu "$actor" "$D" "$out" "$apple" TextEdit Pages Numbers
    /usr/bin/sandbox-exec -p "$unix" "$P" -IBu "$actor" "$D" "$out" "$chrome" Chrome
    /usr/bin/sandbox-exec -p "$deny" "$P" -IBu "$actor" "$D" "$out" "$godot" Godot
}

baseline base
measure two "$middle" session2
measure twob "$middle" session2
measure three "$B" session3
measure threeb "$B" session3
baseline base2
measure compound "$B" session3
for run in alt1 alt2; do
    /usr/bin/sandbox-exec -p "$deny" "$P" -IBu "$B/blender_check.py" "$J/$run"
done
shasum -a 256 -c "$J/source.sha"
shasum -a 256 -c "$J/frozen.txt"
"$P" -IBu "$B/audit_saved.py" "$J"
"$P" -IB "$B/precision_report.py" "$J"
echo "$J/Reach - Desktop benchmark.html"
