# Releasing dawlings

dawlings has a single release mechanism, cut by hand: run the **Stable Release** workflow from the
Actions tab. Each release (`v0.0.3`) is a GitHub release carrying a Linux zip and a Windows zip.
Nothing is released automatically on commit.

## Single source of truth

`VERSION` holds the **next target final version** (`0.0.3`). `scripts/set-version.sh` reads, bumps
and writes it, and CI stamps the concrete release string into `project.godot`'s `config/version`
just before an export.

## Pipeline

- `ci.yml` -- the headless suite, on pushes to any branch but `master`; also the test gate below.
- `release-check.yml` -- the suite, then dawkit's native core and a full Linux and Windows export,
  each with the modular room's engine in `rack/` beside the game (`tools/rack_ship.sh`: the engine, the
  voice's dictionary and every licence; Windows is cross-built with MinGW and Rust's
  `x86_64-pc-windows-gnu`), kept as artifacts. Runs on pull requests, on manual dispatch, and as the gate of the release.
- `release-stable.yml` -- manual: `release-check`, then a final release at `VERSION`'s base, then a
  PR bumping `VERSION` to the next development base (`patch` by default; `minor` or `major` by input).
  To cut a minor or major, first merge a PR bumping `VERSION`, then run the workflow.
- `dependabot.yml` -- weekly: GitHub Actions versions, and the `vendor/dawkit` submodule pin.

dawkit is a public submodule, so no deploy key or token is needed; the default `GITHUB_TOKEN`
creates the releases.

## itch.io

`release-stable.yml` also pushes each release to itch.io with butler: the Linux build to the `linux` channel and the
Windows build to `windows`, as plain folders, versioned with `VERSION`. butler uploads only what changed since the last
push, and the itch app updates its players' copies the same way. `deploy/itch/<os>.itch.toml` goes in as each
build's `.itch.toml`, telling the itch app which of a build's programs is the game.

It is skipped, with a notice, until both of these are set:

- the page exists (itch.io/game/new, Kind of project: Downloadable), and its `user/game` (from the page's address,
  `user.itch.io/game`) is the repository variable `ITCH_TARGET`;
- an itch.io API key (itch.io/user/settings/api-keys) is the repository secret `BUTLER_API_KEY`.

The page's description carries the credits: paste `CREDITS.md` (it is also in every build, with
`THIRD_PARTY_NOTICES.md` and the engine's `GODOT_LICENSE.txt`). Keep it in step when something is vendored or added.
