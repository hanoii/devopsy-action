# devopsy-action

A GitHub Action that sets up a job to run
[devopsy](https://github.com/hanoii/devopsy-cli) against a server. It
installs devopsy, trusts the server's host keys, loads a key into an
ssh-agent, exports `DEVOPSY_SERVER`, and makes the installed devopsy the
version the server runs.

```yaml
steps:
  - uses: actions/checkout@v5
  - uses: hanoii/devopsy-action@v1
    with:
      ssh-key: ${{ secrets.DEVOPSY_SSH_KEY }}
      server: ${{ secrets.DEVOPSY_SERVER }}
      known-hosts: ${{ vars.DEVOPSY_KNOWN_HOSTS }}
  - run: devopsy @prod --release --yes
```

It runs on Linux and macOS runners. `@v1` follows every 1.x release;
`@v1.0.0` or a commit's sha pins one.

## Inputs

| Input | | |
|---|---|---|
| `ssh-key` | required, except with `install-only` | A private key the server's deploy user accepts, without a passphrase. |
| `server` | required, except with `install-only` | The server as devopsy takes it, `[<user>@]<host>[:<port>]` (for example `devopsy@203.0.113.7:5369`). |
| `known-hosts` | `""` | The server's host keys, as `ssh-keyscan` prints them. Empty fails, `false` accepts whatever answers. |
| `match-server-version` | `true` | Make the installed devopsy the server's version; `false` keeps the latest. |
| `install-only` | `false` | `true` only installs the latest devopsy, for a job that reaches no server. |

## Without a server

A job that reaches no server, for example one that builds an image and pushes
it to a registry, needs only devopsy:

```yaml
  - uses: hanoii/devopsy-action@v1
    with:
      install-only: true
  - run: devopsy --context-hash app
```

It installs the latest devopsy and sets the `version` output, nothing else.
`ssh-key`, `server` and `known-hosts` are refused with it.

## The key

Make a pair for CI and authorize it on the server with `--restricted`
(no pty, no forwarding, no `~/.ssh/rc`). It still runs any command as
the user it logs in as, a shell without a pty included, so a leaked key
is that user:

```sh
devopsy --ssh-keys-generate --restricted
devopsy @<server> --ssh-keys add ~/.ssh/devopsy.ci.pub --restricted
```

Store `~/.ssh/devopsy.ci` as a secret. The action loads it into an ssh-agent,
never into a file, so every `ssh` in the job finds it.

## Host keys

`known-hosts` takes the lines `ssh-keyscan -p <port> <host>` prints. Check
their fingerprints against the ones the server prints:

```sh
for key in /etc/ssh/ssh_host_*_key.pub; do ssh-keygen -lf "$key"; done
```

Left empty, the action fails and lists the host keys that answered, with
their fingerprints, in the log and the job's summary, ready to check and
paste. Hashed, the lines hold no host name, so a server kept in a secret
stays masked.

`false` accepts whatever answers and warns on every run with the
fingerprints it accepted. Each run starts on a fresh runner, so this is
no check at all: a machine answering at the server's address gets the
release's upload. It is meant for a throwaway test server.

## Versions

`install.sh` installs the latest devopsy, and before 1.0.0 a new devopsy
may read a project differently than the one on the server. With
`match-server-version`, the job runs the server's release instead,
downloading nothing when they already match. To move a project to a new
devopsy, upgrade the server (`devopsy @<server> --upgrade`), and CI
follows.

## After it

With `install-only`, only the first and the last of these:

- `devopsy` is on the `PATH`, in the run's temporary directory.
- `DEVOPSY_SERVER` is the `server` input, so `devopsy @prod` needs no
  server in the address.
- `DEVOPSY_RUN_URL` is the run's URL, which devopsy writes into the
  server's activity log, so its lines there lead back to the run.
- `SSH_AUTH_SOCK` and `SSH_AGENT_PID` point at the agent holding the key,
  until the job ends.
- `~/.ssh/known_hosts` holds the server's host keys.
- The output `version` is the devopsy version installed (for example
  `0.70.0`).

## License

[MIT](LICENSE)
