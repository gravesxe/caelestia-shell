# Fork-specific conflict resolution for the shell (sourced by sync-upstream.sh).
# flake.lock: take upstream's, then re-lock the caelestia-cli input (our fork).
if git diff --name-only --diff-filter=U | grep -qx flake.lock; then
  git checkout upstream/main -- flake.lock
  if [ "${SKIP_BUILD:-0}" != 1 ]; then nix flake update caelestia-cli; fi
  git add flake.lock
fi
