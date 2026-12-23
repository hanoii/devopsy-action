# Rules: history

The history of the root's Rules, not rules: `AGENTS.md` wins where they differ.

- The action (2026-11-14) came from each project's workflow carrying the same steps: install devopsy, write `known_hosts`, load the key into an agent, turn a server with a port into an `~/.ssh/config` `Host`. devopsy takes a port in a server since then, so `DEVOPSY_SERVER` is the input as given, with no `Host` block.
- `match-server-version` defaults to true because CI broke on each new devopsy release: `install.sh` installs the latest, and before 1.0.0 a release may read a project differently than the server's devopsy does. A `version` input was left out: with matching on, the installed version only needs `--match-server-version`, from v0.70.0.
- `known-hosts` was first required. Making it optional with trust on first use was set aside: every run is a fresh runner, so it trusts whatever answers on every run, and the release's upload reaches it. An explicit `false` with a warning on every run was taken instead, as `curl -k` or an ssh action's "skip" value, and an empty input fails with the lines to paste, so a first run sets it up without trusting anything.
- The action lives in a repository of its own, versioned apart from devopsy (a moving major tag), rather than in devopsy-cli, whose tags release the CLI.
- Composite with a shell script rather than JavaScript: no build, no `node_modules`, and the script is tested with fakes and shellcheck as devopsy's server scripts are.
- `install-only` (2026-12-23) came from a job that builds an image for a registry with devopsy and reaches no server, which otherwise repeated the `install.sh` step. Leaving out both `ssh-key` and `server` to mean the same was set aside: a release's job whose secrets are unset, or a fork's pull request, would pass the setup and fail later.
