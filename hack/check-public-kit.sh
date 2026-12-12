#!/usr/bin/env bash
# Public-kit convention check (WS00-T56). This repository is public, so the agent kit here is a
# reviewed subset: no hooks, no program paths, no internal hosts, addresses, accounts or ticket ids.
# Checks: every file of .cursor/kit.json exists, every file under .cursor is listed, the required
# rules exist, and neither .cursor/ nor AGENTS.md matches a non-public pattern.
#
#   hack/check-public-kit.sh            check this repository
#   hack/check-public-kit.sh --root DIR check DIR instead (the CI self-test uses it)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
if [[ "${1:-}" == "--root" ]]; then
  ROOT="${2:?--root needs a directory}"
elif [[ $# -ne 0 ]]; then
  echo "usage: hack/check-public-kit.sh [--root DIR]" >&2
  exit 2
fi
cd "${ROOT}"

fail=0
bad() { echo "FAIL [public-kit] $*" >&2; fail=1; }

manifest=.cursor/kit.json
[[ -f "${manifest}" ]] || { bad "${manifest} is missing"; exit 1; }
[[ -f AGENTS.md ]] || bad "AGENTS.md is missing"

# Files named by the manifest (one "path" per line, no jq needed).
listed="$(grep -o '"\.cursor/[^"]*"' "${manifest}" | tr -d '"' | sort -u || true)"
for f in .cursor/rules/00-program.mdc .cursor/rules/10-git-pr.mdc .cursor/rules/30-hard-limits.mdc .cursor/BUGBOT.md; do
  grep -qx "${f}" <<<"${listed}" || bad "${f} is not listed in ${manifest}"
done
while IFS= read -r f; do
  [[ -z "${f}" ]] && continue
  [[ -f "${f}" ]] || bad "${f} is listed in ${manifest} but missing"
done <<<"${listed}"
while IFS= read -r f; do
  [[ "${f}" == "${manifest}" ]] && continue
  grep -qx "${f}" <<<"${listed}" || bad "${f} exists but is not listed in ${manifest}"
done < <(find .cursor -type f | sort)
[[ -e .cursor/hooks.json || -e .cursor/hooks ]] && bad "hooks are not part of the public kit"

# Non-public patterns. Extended regex, case-insensitive.
patterns=(
  '([0-9]{1,3}\.){3}[0-9]{1,3}'      # an IPv4 address
  '\.ts\.net'                        # a tailnet name
  'sil-(prod|test)'                  # internal host or cluster names
  'C:\\Users|/Users/|/home/[a-z]'    # a local path
  'silesios-program|ledger/|DECISIONS-LOG|ENABLEMENT'  # the private program
  'jira|atlassian|confluence'        # the internal tracker
  '(^|[^A-Za-z])PT-[0-9]+'           # internal ticket ids
  'WS[0-9]+-T[0-9]+'                 # program card ids
  'portal\.silesios|silesios\.com'   # production hosts
  'azure|key ?vault'                 # internal secret stores
  'BEGIN [A-Z ]*PRIVATE KEY|ghp_[A-Za-z0-9]|github_pat_'  # key material
)
files=(AGENTS.md)
while IFS= read -r f; do files+=("${f}"); done < <(find .cursor -type f | sort)
for p in "${patterns[@]}"; do
  if matches="$(grep -n -I -i -E -e "${p}" "${files[@]}" 2>/dev/null)"; then
    printf '%s\n' "${matches}" >&2
    bad "non-public pattern /${p}/ in the kit files above"
  fi
done

((fail == 0)) || exit 1
echo "public-kit: ${manifest} consistent, no non-public pattern in AGENTS.md and .cursor/"
