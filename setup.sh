#!/bin/sh
# Sets up a job to run devopsy against a server, as action.yml's one step:
# installs the latest devopsy, trusts the server's host keys, loads the
# key into an ssh-agent, exports DEVOPSY_SERVER and DEVOPSY_RUN_URL, then
# makes the installed
# devopsy the server's release (--match-server-version). With install-only,
# it installs the latest devopsy and nothing else.
#
# Inputs come as INPUT_SSH_KEY, INPUT_SERVER, INPUT_KNOWN_HOSTS,
# INPUT_MATCH_SERVER_VERSION and INPUT_INSTALL_ONLY; the runner's files as GITHUB_ENV,
# GITHUB_PATH, GITHUB_OUTPUT, GITHUB_STEP_SUMMARY and RUNNER_TEMP; the
# run's address from GITHUB_SERVER_URL, GITHUB_REPOSITORY and GITHUB_RUN_ID.
# DEVOPSY_ACTION_INSTALL_URL replaces install.sh's address (the tests).
set -eu

# A message as an annotation, shown on the run's summary as well as in
# its log. One line: an annotation ends at the first newline.
say() {
	printf '::%s title=devopsy-action::%s\n' "$1" "$2"
}
die() {
	say error "$1"
	exit 1
}

key=${INPUT_SSH_KEY:-}
server=${INPUT_SERVER:-}
known=${INPUT_KNOWN_HOSTS:-}
match=${INPUT_MATCH_SERVER_VERSION:-true}
only=${INPUT_INSTALL_ONLY:-false}
url=${DEVOPSY_ACTION_INSTALL_URL:-https://raw.githubusercontent.com/hanoii/devopsy-cli/main/install.sh}

# Every check before anything is installed or written.
case ${RUNNER_OS:-} in
Windows) die "devopsy runs on Linux and macOS runners, not Windows" ;;
esac
nl='
'
case $only in
true)
	# Never a server's inputs ignored: the job would fail later, at its
	# first devopsy command on the server.
	[ -z "$key$server$known" ] || die "install-only is true: remove ssh-key, server and known-hosts, or remove install-only to use the server"
	;;
false)
	[ -n "$key" ] || die "ssh-key is empty: its secret is not set, or not passed to this run (a pull request from a fork gets none)"
	[ -n "$server" ] || die "server is empty: its secret or variable is not set, or not passed to this run (a pull request from a fork gets no secrets)"
	case $server in
	*"$nl"* | *' '*) die "server holds a space or a newline: it takes [<user>@]<host>[:<port>]" ;;
	esac
	case $match in
	true | false) ;;
	*) die "match-server-version is \"$match\": it takes true or false" ;;
	esac

	# The host and port ssh-keyscan asks, from devopsy's forms of a server:
	# [<user>@]<host>[:<port>], an IPv6 address bare or in brackets with a
	# port.
	rest=${server#*@}
	case $rest in
	\[*\]:*)
		host=${rest%%]*}
		host=${host#\[}
		port=${rest##*]:}
		;;
	\[*\])
		host=${rest#\[}
		host=${host%]}
		port=22
		;;
	*:*:*) host=$rest port=22 ;;
	*:*) host=${rest%:*} port=${rest##*:} ;;
	*) host=$rest port=22 ;;
	esac
	case $port in
	'' | *[!0-9]*) host= ;;
	esac
	[ -n "$host" ] || die "server \"$server\" is not [<user>@]<host>[:<port>]"
	;;
*) die "install-only is \"$only\": it takes true or false" ;;
esac

tmp=${RUNNER_TEMP:?RUNNER_TEMP is not set}/devopsy-action
bin=$tmp/bin
mkdir -p "$bin"

# devopsy, into the run's own temporary directory: nothing of it stays on
# a self-hosted runner, and --match-server-version can replace it there.
# On the PATH first, for this step and the next ones: install.sh would
# say it is not.
PATH=$bin:$PATH
echo "$bin" >>"$GITHUB_PATH"
curl -fsSL --retry 3 -o "$tmp/install.sh" "$url" || die "could not download $url"
DEVOPSY_INSTALL_DIR=$bin sh "$tmp/install.sh" || die "devopsy's install.sh failed"

# The installed version, as the action's output and in the log.
report() {
	version=$(devopsy --version | sed -n '1s/^devopsy //p')
	echo "version=$version" >>"$GITHUB_OUTPUT"
	echo "devopsy $version$1"
}
if [ "$only" = true ]; then
	report ""
	exit 0
fi

# The server's host keys. Hashed (-H): a line names no host, so it can
# be pasted from a log that masks the server's secret.
scan() {
	ssh-keyscan -H -T 10 -p "$port" "$host" 2>/dev/null | grep -v '^#' >"$tmp/scanned" || true
	[ -s "$tmp/scanned" ] || die "ssh-keyscan got no host key from the server (port $port)"
}
# fingerprints prints the scanned keys' fingerprints on one line.
fingerprints() {
	ssh-keygen -lf "$tmp/scanned" | awk '{ t = $NF; gsub(/[()]/, "", t); printf "%s%s %s", sep, t, $2; sep = ", " }'
}
ssh_dir=$HOME/.ssh
mkdir -p "$ssh_dir"
chmod 700 "$ssh_dir"
case $known in
'')
	scan
	echo "the server's host keys, to check and set as known-hosts:"
	cat "$tmp/scanned"
	{
		echo "### devopsy-action: known-hosts is empty"
		echo
		echo "The server answered with these host keys ($(fingerprints)). Check them against the server's, then set known-hosts to these lines (for example a variable \`DEVOPSY_KNOWN_HOSTS\`):"
		echo
		echo '```'
		cat "$tmp/scanned"
		echo '```'
	} >>"$GITHUB_STEP_SUMMARY"
	die "known-hosts is empty: set it to the server's host keys, listed in the log and the job's summary, or to false to accept whatever answers"
	;;
false)
	scan
	cat "$tmp/scanned" >>"$ssh_dir/known_hosts"
	say warning "known-hosts is false: the host keys that answered were accepted unchecked ($(fingerprints))"
	;;
*)
	printf '%s\n' "$known" | tr -d '\r' >>"$ssh_dir/known_hosts"
	;;
esac
chmod 600 "$ssh_dir/known_hosts"

# The key in an agent, never in a file: every ssh in the job finds it,
# devopsy's and the workflow's own, and nothing of it stays on disk. The
# agent lives until the job ends; its socket is in the run's temporary
# directory.
sock=$tmp/agent.sock
rm -f "$sock"
eval "$(ssh-agent -s -a "$sock")" >/dev/null
if ! printf '%s\n' "$key" | tr -d '\r' | ssh-add - 2>"$tmp/ssh-add.err"; then
	die "ssh-key is not a private key without a passphrase: $(tr '\n' ' ' <"$tmp/ssh-add.err")"
fi
# The run's URL, which devopsy writes into the server's activity log: its
# lines lead back to the run. None where the runner names no run.
run_url=
if [ -n "${GITHUB_SERVER_URL:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ] && [ -n "${GITHUB_RUN_ID:-}" ]; then
	run_url=$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID
	export DEVOPSY_RUN_URL="$run_url"
fi
{
	echo "SSH_AUTH_SOCK=$SSH_AUTH_SOCK"
	echo "SSH_AGENT_PID=$SSH_AGENT_PID"
	echo "DEVOPSY_SERVER=$server"
	if [ -n "$run_url" ]; then echo "DEVOPSY_RUN_URL=$run_url"; fi
} >>"$GITHUB_ENV"

# The server alone is @<server>: in every form, a port's or IPv6's
# included.
if [ "$match" = true ]; then
	echo "matching devopsy to the version the server runs (match-server-version)"
	devopsy "@$server:" --match-server-version
fi

report ", for $server"
