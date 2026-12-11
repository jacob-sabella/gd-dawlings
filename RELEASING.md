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

The Stable Release workflow also pushes each release to itch.io with butler. The Linux build goes to the `linux`
channel and the Windows build to `windows`, as plain folders, with `VERSION` as the version. butler only uploads what
changed since the last push, and the itch app updates players' copies the same way. Each build gets
`deploy/itch/<os>.itch.toml` as its `.itch.toml`, so the itch app knows which program is the game.

The step skips itself with a notice until two things are set up. The page has to exist (itch.io/game/new, with Kind
of project left on Downloadable), and its `user/game` from the page address goes in the repository variable
`ITCH_TARGET`. An itch.io API key from itch.io/user/settings/api-keys goes in the repository secret `BUTLER_API_KEY`.

The credits on the page are `CREDITS.md` pasted into the description. Every build has it too, along with
`THIRD_PARTY_NOTICES.md` and Godot's `GODOT_LICENSE.txt`. If something new gets vendored or added, it goes in
`CREDITS.md` as well.
