#!/usr/bin/env bash
# Lists the names of the app states that -KessikFixture loads in test mode.
#
#   UITests/list-states.sh          # both editions
#   UITests/list-states.sh home     # Kessik Home
#   UITests/list-states.sh public   # Kessik
#
# The names come from the tables of the UI tests. The test testNamesMatchTheApp of each edition
# fails when a table and the app differ.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

list() { sed -n 's/^ *UIState("\([A-Za-z]*\)".*/\1/p' "$here/$1/StateTests.swift"; }

case "${1:-both}" in
  home) list Home ;;
  public) list Public ;;
  both) echo "Kessik Home"; list Home | sed 's/^/  /'; echo "Kessik"; list Public | sed 's/^/  /' ;;
  *) echo "usage: $0 [home|public]" >&2; exit 2 ;;
esac
