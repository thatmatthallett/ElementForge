#!/usr/bin/env bash
# The repo's checks. Exit 0 only when the branch is fit to review.
#
# The gate runs this script from the main checkout with the job's worktree as
# the working directory. Keep it fast, deterministic and non-interactive: no
# watch modes, no prompts, nothing that rewrites files.
set -euo pipefail

# 1. Dependencies. A fresh worktree has no node_modules; reinstall only when the
#    lockfile changed, because `npm ci` wipes Vite's dependency cache too.
stamp=node_modules/.factory-lockfile
if [ ! -d node_modules ] || ! cmp -s package-lock.json "$stamp"; then
  echo "== npm ci"
  npm ci --prefer-offline --no-audit --no-fund
  cp package-lock.json "$stamp"
fi

# 2. Typecheck (tsconfig has noEmit).
echo "== tsc"
npx --no-install tsc

# 3. Build: `tsc && vite build`.
echo "== npm run build"
npm run build

# 4. Tests: Storybook stories run as Vitest browser tests (headless Chromium
#    via Playwright). On a cold Vite cache Vitest re-optimizes deps mid-run,
#    reloads, and fails every file ("Vite unexpectedly reloaded a test"). The
#    second run is warm and real. Retry once only for that failure.
#    (Lasting fix: list the deps in optimizeDeps.include in vitest.config.ts.)
echo "== vitest"
log=$(mktemp)
trap 'rm -f "$log"' EXIT
if ! npx --no-install vitest run 2>&1 | tee "$log"; then
  if grep -q "Vite unexpectedly reloaded a test" "$log"; then
    echo "== vitest (retry: cold dependency cache)"
    npx --no-install vitest run
  else
    exit 1
  fi
fi
