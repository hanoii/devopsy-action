# AGENTS.md

devopsy-action is a GitHub Action that sets up a job to run [devopsy](https://github.com/hanoii/devopsy-cli) against a server: devopsy installed, the server's host keys trusted, a key in an ssh-agent, `DEVOPSY_SERVER` exported and the server's devopsy version matched. `README.md` is how to use it, kept in step with every change; how a file works is in its comments.

## Workflow

### Git

- Conventional commits; the subject about 50 characters, 72 at most, the reason in the body: release notes are commit subjects, and tools cut longer ones.
- A commit made with an AI agent ends with one line naming it, `Assisted-by: <agent>:<model> [<effort>]` (for example `Assisted-by: claude-code:claude-opus-5-5 high`), never a session link (for example `Claude-Session`) or `Co-Authored-By`, even when a tool asks for one: GitHub shows a co-author as a person.
- Any word with an `@` in a commit message or a doc goes in backticks (for example `@prod`, `deploy@host`): GitHub links a bare `@name` to that user.
- Commit each change once it is finished and checked, without waiting to be asked: work left uncommitted is lost with its worktree or its session, or mixed into the next change.
- A task's branch is pushed with each part checked and committed, so CI checks it while the work goes on; `main` is pushed and a tag made only when asked: a push of `main` publishes, a tag releases.
- A change of one commit (for example a quick fix) goes straight onto `main`, in the main checkout.
- Any larger task gets one branch, `<type>/<slug>`, its type what it brings to `main` whatever its commits' types (for example `feat/snapshots`, `docs/readme`).
- All of a task's work goes on its branch, reviews' failing tests and their fixes included; never a branch off a task's branch.
- A finished branch is rebased onto `main`, merged with `--no-ff` once CI passed on its last push, and deleted, on the remote too: `main` stays releasable.
- A partial merge, only when asked, is rebased and merged the same way and keeps the branch and its worktree, rebased at once onto the merge for the rest of the task.
- A merge takes git's default message, the agent writing none, `Assisted-by` included (`git merge --no-ff --no-edit <branch>`): a conventional subject would repeat its branch's commits in the release notes.
- A branch is worked in a worktree of its own, `.worktrees/<slug>` (`git worktree add .worktrees/<slug> -b <type>/<slug>`), removed once merged: inside the repository, a worktree is within the directories the agent may use.
- The main checkout stays on `main`.
- A worktree of a devopsy project run beside its main checkout gets its own `project:` (for example `whoami-<slug>`) in `.devopsy/config.local.yaml`: otherwise both are one local compose project, sharing containers and volumes.
- `.worktrees/` is listed in `.gitignore` and in the ignore file of any Docker build context that holds it: a `docker build` would otherwise send every worktree in its context.
- A session in a worktree starts by rebasing it onto `main`: the work adapts to what changed while it is still cheap.

### Tests and checks

- Every change carries its test, a fix's failing without it, a feature's checking what it promises, and a behavior a change touches with no test gets one then: a test is what keeps a fix fixed.
- A fix's test is run against the code before the fix, and the summary says it failed there.
- While building, a session runs the checks its change reaches (the repository's Checks say how), leaves the whole suites to CI, watched in the background (`gh run watch --exit-status`) while the work goes on, and fixes on the branch what CI finds: whole suites from several sessions at once on one machine slow each other past their timeouts.
- Only a merge waits on CI, which takes tens of minutes, never other work (for example a report, a review, the next part): with nothing left but CI a session says so and ends its turn, its watch waking it, and an agent hands in its report then, the session that started it watching CI.
- Unit tests first; an end-to-end test only for what needs a real system (for example Docker, sshd, the network, a terminal or timing).
- One test per behavior: extend the test that covers it before adding another, and never test one thing at both levels.
- A test checks a behavior by what it does or returns (for example an exit code, a file, a call logged, a parsed result), and words only where the words are what it checks: a check that words are absent passes whatever is said once they change.
- The suites stay fast, locally and in CI, since every change waits on them: a new test runs in parallel with the others where it can, polls rather than sleeps, and reuses the setups that exist.
- A test made faster checks the same things, never fewer: a speed-up that drops a case or an assertion is a regression.
- A check or a refusal is only for a mistake any release can make, a setting a tool would otherwise take without a word; none is added for one upgrade only (for example a refusal of an old name after a rename): an upgrade's own steps cover those, and old names left over are ignored.
- Until 1.0.0, no tests of specific older versions and no handling of mixed versions (for example an operator and a server on different devopsy): a new behavior an older server lacks refuses before anything changes, and that is all.

### Refactors

- Before writing code for one case, look for the same pattern elsewhere (for example a message, a check, an interrupt) and propose one helper for all, each site adding only what is its own: variants drift apart, and a fix then lands in one of them only.
- A design that makes a change awkward is proposed for change, never worked around: workarounds pile up where the design is wrong.
- When a change makes the code simpler (less code, fewer external calls), the tests' fakes are extended to match, never the heavier code kept or a test weakened to pass.
- A refactor reaching beyond the task is agreed before it is made.

### Reviews

- A review round is two independent reviewers, one on Opus and one on Mythos, on the task's branch in its worktree.
- A review brief lists what earlier rounds found and states Tests and checks' two limits, mixed versions and lean checks: findings of those kinds are not fixed.
- A review brief also asks for the same pattern written twice, for workarounds of the design (Refactors) and for fixes of a symptom.
- A review brief also asks each reviewer to end with a verdict, the branch solid once its findings are fixed or another round needed and why, and the round's summary gives both verdicts with the session's own: a count of findings says nothing of whether the fixes need another look.
- A reviewer writes what it tests into the repository as `test:` commits on the task's branch, a failing test that proves a bug kept with a comment naming it, never product code: a harness outside the repository is lost with its round.
- While building or after a review, a bug, an edge case, a name or a verified finding is decided and fixed without asking, a fix with its failing test first, and said in the summary; only what changes the agreed design or user-facing behavior is asked.
- A fix says whether it reaches the cause or only a symptom, and one of a symptom is flagged before it is built: its cause stays, and breaks the next thing.
- Before a branch merges, a review's tests move into the files of what they cover, named for what they check, each comment saying what the test keeps true: a name or file after its round says only when it was written, and a comment naming a bug reads as an open one after its fix.
- At most two rounds per branch, four for a big change (for example a new feature, a security fix, a refactor across packages), and none after a round whose reviewers find nothing to fix: after the last round's fixes, the tests, the end-to-end suite and a hand test cover the rest.

### Servers and names

- Never touch a real server without asking, even read-only; test on throwaway machines and delete them afterwards: a read can still load a server, and only its owner knows what runs there.
- Names in examples, tests, docs and commit messages are generic (for example `app`, `shop`, `vm1`, `example.com`), never a real project, client, server, domain or person, nor anything from an agent's memory or another project: a public history keeps whatever a commit once said.

### Docs

- The root holds what every task in the repository needs; a part only some tasks need is an area, `internals/<area>.md`, with one line in the root's index saying what it covers and when to read it: the root loads with every session, the areas only when their line says so.
- A root is kept under about 250 lines, a guide, never a cap: past it, what only some tasks need moves to an area, and no needed rule is cut or squeezed to fit.
- A rule's history goes in `internals/<area>.history.md`, or `internals/<section>.history.md` for a rule in a section of the root, starting with a line saying it is history, not rules, and its area's file wins where they differ.
- A history file is read only before changing or questioning one of its rules, when a review finding looks like it contradicts a decision, or when asked why.
- How a script or a function works, step by step, goes in its comments, never in an AGENTS.md or area: a comment changes with its code.
- A commit's reason goes in its body; only a decision a later session must respect becomes a rule, in its area or the root, its story in the history, in the same commit: anywhere else, the next session rediscovers it or contradicts it.
- Before adding a rule, find any line it repeats or contradicts, in its file and the root, and change that line instead: two lines on one thing drift apart.
- A line written or changed in an AGENTS.md or area is checked before its commit (for example `Commit each change once it is finished and checked, without waiting to be asked.`):
  - one rule, imperative, no bold, no prose around it;
  - a why only when something real breaks without it, saying what breaks, never an invented one, which an agent takes for a reason;
  - examples written "(for example ...)" before the colon, and one colon at most outside code;
  - one reading only, else reworded, never explained further;
  - no story (review rounds, what broke, measurements), which goes in the history.
- A README says at a glance what the repository is and how to start; anything longer is a doc of its own in `docs/` that it links to: a README that piles up docs gets skimmed past.
- Each fact has one home, and other docs link to it rather than repeat it: two copies drift apart.
- Text a user reads (for example an info line, an error, a warning, a hint, help, a README, a doc) follows `internals/prose.md`, read before writing or rewording any.
- Text a user reads that a change writes or rewords is reviewed by an agent on Fable as a UX writer, given the text, where it shows, what its reader does next and `internals/prose.md`, told nothing of why it changed, and returned rewritten to those rules and the repository's own for its output, keeping every fact it gives and adding none but a fix for each reader its fixes leave out, which it names, as short as it can be while saying what the reader needs: its author reads it as clear and its users as generated.
- The agent that asked for the review may still make small changes it is sure improve the text, and the change's summary says what it changed from the review.
- A README or doc rewritten (for example reworded, split or moved) also gets a fact review against the old text: a rewording changes facts its author misses.

## Layout

- `action.yml` is a composite action with one step, `setup.sh`, its inputs passed as `INPUT_*` variables.
- `setup.sh` is POSIX `sh`, run on Linux and macOS runners.
- `test/setup_test.sh` runs `setup.sh` against fakes; `test/sshd/` is the e2e job's server, sshd and an older devopsy.

## Rules

- Every input is checked before anything is downloaded or written: a refused input leaves the runner as it was.
- `known-hosts` empty fails with the scanned keys and their fingerprints in the log and the job's summary, and `false` accepts them with a warning on every run: an unchecked host key is never the default, and skipping the check stays visible in the workflow and its runs.
- Scanned host keys are hashed (`ssh-keyscan -H`): a server kept in a secret is masked in the log, and an unhashed line would hold it.
- devopsy, the agent's socket and the action's files go in `$RUNNER_TEMP`; only `~/.ssh/known_hosts` is written outside it: a self-hosted runner keeps nothing else.
- `install-only` is an input a workflow sets, never inferred from an empty `ssh-key` and `server`: secrets missing from a run would otherwise pass as a job that needs no server.
- The key lives in an ssh-agent, never in a file.
- The action only sets the job up; what a workflow does with devopsy (releases, URLs, comments) is the workflow's.
- devopsy comes from devopsy-cli's `install.sh`, from its `main`.
- The server alone is addressed as `@<server>:`: it is the one form every server's address takes, a port's and IPv6's included.
- A message is an annotation (`say`, `die`), one line each.

## Checks

- `sh test/setup_test.sh`, on macOS and in Linux's dash and busybox (`docker run --rm -v "$PWD:/src:ro" -w /src debian:trixie-slim sh test/setup_test.sh`, then `busybox:1.37`), and `docker run --rm -v "$PWD:/mnt" -w /mnt koalaman/shellcheck:stable -s sh setup.sh test/setup_test.sh test/sshd/entrypoint.sh`.
- CI (`ci.yml`) runs the test on Linux and macOS, shellcheck, and the e2e job: the action itself, through `uses: ./`, against `test/sshd` in a container.
- A change to how the action reaches the server (the agent, known hosts, matching) is also run against `test/sshd` before its commit, since the fakes stand in for ssh.

## Releasing

- Tag `vX.Y.Z` on `main`, move `vX` onto it (`git tag -f vX`, `git push -f origin vX`) and make its GitHub release from the tag: workflows use `@vX`, and a tag left behind gives them the old action.
- A change that breaks a workflow using the action (an input removed or renamed, a default changed) is a new major version, `vX+1`: `@vX` must keep working for everyone on it.

## Histories

The root's sections have `internals/rules.history.md`, read as Workflow's Docs says.
