#!/bin/sh
# Review round 2 (mythos3). BUG: in a job in a container (root over the
# runner user's checkout) setup.sh names the workspace safe only in
# GITHUB_ENV, which later steps read, and then runs devopsy itself for
# match-server-version, in the workspace, without it: devopsy refuses the
# checkout's .devopsy/ there before it connects ("refused: ... is
# runner's, not root's", exit 1), so the action's own step fails in the
# very job the variable was added for. Seen with the real devopsy: as
# root in another user's checkout, `devopsy @<server>: --match-server-version`
# exits 1, and goes on with DEVOPSY_SAFE_PROJECTS naming the checkout.
#
# The fake devopsy logs the DEVOPSY_SAFE_PROJECTS it was run with.
#
#   sh test/review_mythos3_test.sh
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fakes=$work/fakes
mkdir -p "$fakes" "$work/home" "$work/tmp" "$work/ws"

cat >"$fakes/curl" <<'FAKE'
#!/bin/sh
while [ $# -gt 0 ]; do
	[ "$1" = -o ] && out=$2
	shift
done
cat >"$out" <<'INSTALL'
#!/bin/sh
cat >"$DEVOPSY_INSTALL_DIR/devopsy" <<'DEVOPSY'
#!/bin/sh
echo "devopsy $* safe=${DEVOPSY_SAFE_PROJECTS:-}" >>"$LOG"
[ "$1" = --version ] && echo "devopsy 0.70.0"
exit 0
DEVOPSY
chmod +x "$DEVOPSY_INSTALL_DIR/devopsy"
INSTALL
FAKE
cat >"$fakes/ssh-agent" <<'FAKE'
#!/bin/sh
echo "SSH_AUTH_SOCK=$3; export SSH_AUTH_SOCK; SSH_AGENT_PID=4242; export SSH_AGENT_PID; echo Agent pid 4242;"
FAKE
cat >"$fakes/ssh-add" <<'FAKE'
#!/bin/sh
cat >/dev/null
FAKE
# The job's user is root, as in a container.
cat >"$fakes/id" <<'FAKE'
#!/bin/sh
[ "$1" = -u ] && { echo 0; exit 0; }
PATH=/usr/bin:/bin exec id "$@"
FAKE
chmod +x "$fakes"/*
[ "$(id -u)" != 0 ] || chown 1001 "$work/ws"

: >"$work/log"
env -i PATH="$fakes:/usr/bin:/bin" HOME="$work/home" RUNNER_TEMP="$work/tmp" \
	GITHUB_ENV="$work/env" GITHUB_PATH="$work/path" GITHUB_OUTPUT="$work/output" \
	GITHUB_STEP_SUMMARY="$work/summary" LOG="$work/log" GITHUB_WORKSPACE="$work/ws" \
	INPUT_SSH_KEY=KEY INPUT_SERVER=vm1 INPUT_KNOWN_HOSTS="vm1 ssh-ed25519 AAAAone" \
	sh "$root/setup.sh" >"$work/out" 2>&1 || { echo "FAIL: setup.sh: $(cat "$work/out")"; exit 1; }

if grep -qF -- "devopsy @vm1: --match-server-version safe=$work/ws" "$work/log"; then
	echo ok
else
	echo "FAIL: the action's own devopsy ran without the workspace named safe:"
	grep -F -- --match-server-version "$work/log" || true
	exit 1
fi
