#!/bin/sh
# Runs setup.sh against fakes of curl (and the install.sh it fetches),
# devopsy, ssh-keyscan, ssh-keygen, ssh-agent and ssh-add, one case per
# behavior: what each input makes it write, call or refuse. The real
# tools against a real sshd are .github/workflows/ci.yml's e2e job.
#
#   sh test/setup_test.sh
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fakes=$work/fakes
mkdir "$fakes"

# Each fake logs its call to $LOG.
cat >"$fakes/curl" <<'EOF'
#!/bin/sh
echo "curl $*" >>"$LOG"
while [ $# -gt 0 ]; do
	[ "$1" = -o ] && out=$2
	shift
done
cat >"$out" <<'INSTALL'
#!/bin/sh
echo "install PATH=$PATH" >>"$LOG"
cat >"$DEVOPSY_INSTALL_DIR/devopsy" <<'DEVOPSY'
#!/bin/sh
echo "devopsy $*" >>"$LOG"
[ "$1" = --version ] && echo "devopsy 0.70.0" && echo "commit abc"
exit 0
DEVOPSY
chmod +x "$DEVOPSY_INSTALL_DIR/devopsy"
INSTALL
EOF
cat >"$fakes/ssh-keyscan" <<'EOF'
#!/bin/sh
echo "ssh-keyscan $*" >>"$LOG"
[ -n "${FAKE_NO_KEYS:-}" ] && exit 1
echo "# host:22 SSH-2.0-OpenSSH_10.0"
echo "|1|salt=|hash= ssh-ed25519 AAAAfake"
EOF
cat >"$fakes/ssh-keygen" <<'EOF'
#!/bin/sh
while read -r l; do echo "256 SHA256:fake ${l%% *} (ED25519)"; done <"$2"
EOF
cat >"$fakes/ssh-agent" <<'EOF'
#!/bin/sh
echo "ssh-agent $*" >>"$LOG"
echo "SSH_AUTH_SOCK=$3; export SSH_AUTH_SOCK; SSH_AGENT_PID=4242; export SSH_AGENT_PID; echo Agent pid 4242;"
EOF
cat >"$fakes/ssh-add" <<'EOF'
#!/bin/sh
cat >"$ADDED"
grep -q BAD "$ADDED" && { echo 'Error loading key "(stdin)": invalid format' >&2; exit 1; }
exit 0
EOF
chmod +x "$fakes"/*

failed=0
fail() {
	echo "FAIL $case: $1"
	failed=1
}

# run <case> <expected exit> [<VAR=value>...] runs setup.sh in a fresh
# directory $d with the inputs given, the runner's files under $d.
run() {
	case=$1 want=$2
	shift 2
	d=$work/$case
	mkdir -p "$d/home" "$d/tmp"
	: >"$d/log"
	set +e
	env -i PATH="$fakes:/usr/bin:/bin" HOME="$d/home" RUNNER_TEMP="$d/tmp" \
		GITHUB_ENV="$d/env" GITHUB_PATH="$d/path" GITHUB_OUTPUT="$d/output" \
		GITHUB_STEP_SUMMARY="$d/summary" LOG="$d/log" ADDED="$d/added" \
		INPUT_SSH_KEY="KEY" "$@" sh "$root/setup.sh" >"$d/out" 2>&1
	got=$?
	set -e
	[ "$got" = "$want" ] || fail "exit $got, want $want: $(cat "$d/out")"
}
# has <file> <text> and lacks <file> <text>: the text, as a fixed string.
has() {
	grep -qF -- "$2" "$1" 2>/dev/null || fail "$(basename "$1") lacks \"$2\""
}
lacks() {
	! grep -qF -- "$2" "$1" 2>/dev/null || fail "$(basename "$1") has \"$2\""
}

# Host keys given: written as they are, carriage returns dropped, no
# scan; the key in the agent; the server exported and matched as the
# server alone; the version an output.
cr=$(printf '\r')
run given 0 INPUT_SERVER=devopsy@vm1:5369 \
	GITHUB_SERVER_URL=https://github.com GITHUB_REPOSITORY=example/app GITHUB_RUN_ID=42 \
	INPUT_KNOWN_HOSTS="[vm1]:5369 ssh-ed25519 AAAAone$cr
[vm1]:5369 ssh-rsa AAAAtwo$cr" INPUT_SSH_KEY="-----KEY-----$cr"
has "$d/home/.ssh/known_hosts" "[vm1]:5369 ssh-ed25519 AAAAone"
has "$d/home/.ssh/known_hosts" "[vm1]:5369 ssh-rsa AAAAtwo"
lacks "$d/home/.ssh/known_hosts" "$cr"
lacks "$d/log" ssh-keyscan
has "$d/added" "-----KEY-----"
lacks "$d/added" "$cr"
has "$d/log" "curl -fsSL --retry 3 -o $d/tmp/devopsy-action/install.sh https://raw.githubusercontent.com/hanoii/devopsy-cli/main/install.sh"
has "$d/log" "ssh-agent -s -a $d/tmp/devopsy-action/agent.sock"
has "$d/log" "devopsy @devopsy@vm1:5369: --match-server-version"
has "$d/out" "matching devopsy to the version the server runs (match-server-version)"
has "$d/env" "DEVOPSY_SERVER=devopsy@vm1:5369"
has "$d/env" "DEVOPSY_RUN_URL=https://github.com/example/app/actions/runs/42"
has "$d/env" "SSH_AUTH_SOCK=$d/tmp/devopsy-action/agent.sock"
has "$d/env" "SSH_AGENT_PID=4242"
has "$d/path" "$d/tmp/devopsy-action/bin"
# On the PATH as install.sh runs, which otherwise says it is not.
has "$d/log" "install PATH=$d/tmp/devopsy-action/bin:"
has "$d/output" "version=0.70.0"
[ "$(stat -c %a "$d/home/.ssh" 2>/dev/null || stat -f %Lp "$d/home/.ssh")" = 700 ] || fail ".ssh is not 700"

# false: the scanned keys written, hashed, without ssh-keyscan's
# comments, and a warning naming their fingerprints; every form of a
# server scanned at its host and port, and matched as the server alone.
for form in "vm1|-p 22 vm1" "devopsy@vm1|-p 22 vm1" "devopsy@vm1:5369|-p 5369 vm1" \
	"devopsy@2001:db8::1|-p 22 2001:db8::1" "[2001:db8::1]|-p 22 2001:db8::1" \
	"devopsy@[2001:db8::1]:5369|-p 5369 2001:db8::1"; do
	server=${form%%|*}
	run "false-$(printf '%s' "$server" | tr -c 'a-z0-9' -)" 0 INPUT_SERVER="$server" INPUT_KNOWN_HOSTS=false
	has "$d/log" "ssh-keyscan -H -T 10 ${form#*|}"
	has "$d/log" "devopsy @$server: --match-server-version"
	has "$d/home/.ssh/known_hosts" "|1|salt=|hash= ssh-ed25519 AAAAfake"
	lacks "$d/home/.ssh/known_hosts" "#"
	has "$d/out" "::warning title=devopsy-action::known-hosts is false: the host keys that answered were accepted unchecked (ED25519 SHA256:fake)"
done

# Empty: fails before the agent and the match, with the scanned lines in
# the log and the job's summary, nothing trusted.
run empty 1 INPUT_SERVER=vm1
has "$d/out" "::error title=devopsy-action::known-hosts is empty"
has "$d/out" "|1|salt=|hash= ssh-ed25519 AAAAfake"
has "$d/summary" "|1|salt=|hash= ssh-ed25519 AAAAfake"
has "$d/summary" "ED25519 SHA256:fake"
[ ! -e "$d/home/.ssh/known_hosts" ] || fail "known_hosts written"
lacks "$d/log" ssh-agent
lacks "$d/log" --match-server-version

# No answer to the scan: fails, with nothing trusted.
run no-keys 1 INPUT_SERVER=vm1 INPUT_KNOWN_HOSTS=false FAKE_NO_KEYS=1
has "$d/out" "::error title=devopsy-action::ssh-keyscan got no host key from the server (port 22)"
[ ! -e "$d/home/.ssh/known_hosts" ] || fail "known_hosts written"

# match-server-version false: the latest kept. A runner that names no run
# exports no run's URL.
run no-match 0 INPUT_SERVER=vm1 INPUT_KNOWN_HOSTS=x INPUT_MATCH_SERVER_VERSION=false
lacks "$d/log" --match-server-version
lacks "$d/out" matching
has "$d/output" "version=0.70.0"
lacks "$d/env" DEVOPSY_RUN_URL

# A key ssh-add refuses: its error in the message, no environment
# exported.
run bad-key 1 INPUT_SERVER=vm1 INPUT_KNOWN_HOSTS=x INPUT_SSH_KEY=BAD
has "$d/out" "::error title=devopsy-action::ssh-key is not a private key without a passphrase: Error loading key \"(stdin)\": invalid format"
[ ! -e "$d/env" ] || fail "environment exported"

# install-only: devopsy on the PATH and its version, with no server: no
# key, host keys, match or environment.
run install-only 0 INPUT_SSH_KEY= INPUT_INSTALL_ONLY=true
has "$d/log" "install PATH=$d/tmp/devopsy-action/bin:"
has "$d/path" "$d/tmp/devopsy-action/bin"
has "$d/output" "version=0.70.0"
lacks "$d/log" ssh-
lacks "$d/log" --match-server-version
[ ! -e "$d/home/.ssh" ] || fail ".ssh made"
[ ! -e "$d/env" ] || fail "environment exported"

# Inputs refused before anything is downloaded or written.
for given in INPUT_SSH_KEY=KEY INPUT_SERVER=vm1 INPUT_KNOWN_HOSTS=false; do
	run "install-only-${given%%=*}" 1 INPUT_SSH_KEY= INPUT_INSTALL_ONLY=true "$given"
	has "$d/out" "::error title=devopsy-action::install-only is true"
	lacks "$d/log" curl
done
run bad-install-only 1 INPUT_SERVER=vm1 INPUT_INSTALL_ONLY=yes
has "$d/out" "::error title=devopsy-action::install-only is \"yes\": it takes true or false"
lacks "$d/log" curl
run no-key 1 INPUT_SERVER=vm1 INPUT_SSH_KEY=
has "$d/out" "::error title=devopsy-action::ssh-key is empty"
lacks "$d/log" curl
run no-server 1
has "$d/out" "::error title=devopsy-action::server is empty"
lacks "$d/log" curl
run bad-match 1 INPUT_SERVER=vm1 INPUT_MATCH_SERVER_VERSION=yes
has "$d/out" "::error title=devopsy-action::match-server-version is \"yes\": it takes true or false"
lacks "$d/log" curl
for server in "vm1:x" "vm1:" "devopsy@" "[2001:db8::1]:" "vm 1"; do
	run "bad-server-$(printf '%s' "$server" | tr -c 'a-z0-9' -)" 1 INPUT_SERVER="$server"
	lacks "$d/log" curl
done
run windows 1 INPUT_SERVER=vm1 RUNNER_OS=Windows
has "$d/out" "::error title=devopsy-action::devopsy runs on Linux and macOS runners, not Windows"

[ "$failed" = 0 ] && echo "ok"
exit "$failed"
