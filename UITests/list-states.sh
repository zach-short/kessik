#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

list() { sed -n 's/^ *UIState("\([A-Za-z]*\)".*/\1/p' "$here/$1/StateTests.swift"; }

case "${1:-both}" in
  home) list Home ;;
  public) list Public ;;
  both) echo "Kessik Home"; list Home | sed 's/^/  /'; echo "Kessik"; list Public | sed 's/^/  /' ;;
  *) echo "usage: $0 [home|public]" >&2; exit 2 ;;
esac
