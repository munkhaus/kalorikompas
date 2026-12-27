#!/usr/bin/env bash
# Generic Consumer App Factory Maestro Black-Box E2E Runner.
# Runs compiled APK/IPA black-box flows externally via Flutter's Semantics Tree.
#
# Usage:
#   bash tool/run_blackbox_maestro.sh                 # Run all flows in maestro/flows/
#   bash tool/run_blackbox_maestro.sh --tag smoke     # Run flows matching tag
#   bash tool/run_blackbox_maestro.sh --flow qa01     # Run single flow matching substring
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${REPO_ROOT}/build/blackbox_e2e"
mkdir -p "${OUT_DIR}"

TAG=""
FLOW=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --tag)
      TAG="$2"
      shift 2
      ;;
    --flow)
      FLOW="$2"
      shift 2
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

if ! command -v maestro >/dev/null 2>&1; then
  echo "ERROR: maestro CLI is not installed." >&2
  echo "Install: curl -Ls \"https://get.maestro.mobile.dev\" | bash" >&2
  exit 1
fi

if [[ ! -d "${REPO_ROOT}/maestro/flows" ]]; then
  echo "ERROR: ${REPO_ROOT}/maestro/flows does not exist." >&2
  exit 1
fi

TARGET="${REPO_ROOT}/maestro/flows"
if [[ -n "${FLOW}" ]]; then
  MATCH="$(find "${REPO_ROOT}/maestro/flows" -maxdepth 1 \( -name "*${FLOW}*.yaml" -o -name "*${FLOW}*.yml" \) | head -n 1)"
  if [[ -z "${MATCH}" ]]; then
    echo "ERROR: No Maestro flow matching '${FLOW}' in maestro/flows/" >&2
    exit 1
  fi
  TARGET="${MATCH}"
fi

ARGS=(test "${TARGET}" --format junit --output "${OUT_DIR}/junit.xml" --debug-output "${OUT_DIR}/debug")
if [[ -n "${TAG}" ]]; then
  ARGS+=(--include-tags "${TAG}")
fi

echo "==> Running Maestro black-box E2E: maestro ${ARGS[*]}"
maestro "${ARGS[@]}"
echo "==> Done! JUnit report: ${OUT_DIR}/junit.xml"
