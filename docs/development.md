# spacedock: working notes

Omarchy dock plugin (Quickshell / QML), loaded live from
`~/.config/omarchy/plugins/priard.spacedock`: every file change reloads it.

- Everything in the repo is in English: names, comments, docs, changelog,
  commits, PRs. Talk to the user in Polish.
- No AI attribution anywhere. One topic per commit, body explaining why.
- Work on `new`, starting from the latest `main` for each release cycle.
  Keep `main` for releases merged through pull requests. Community pull
  requests should target `new` from a dedicated per-PR branch in the
  contributor's fork (see `CONTRIBUTING.md`). If a community PR targets
  `main`, retarget its base to `new` or merge it into `new` (preserving
  contributor commits and attribution) rather than merging directly to `main`.
- Keep typography and visuals unified with Omarchy: use `Style.font.family`
  consistently across text and SVG labels (avoid introducing extra or mixed
  font families), follow `Commons.Color` / `Style` tokens, and size borders
  with `Model.stroke(..., pixelScale)` and `border.pixelAligned: false`.
- Update CHANGELOG.md with every user-visible change. Credit every community
  contributor — both PR authors and anyone who suggested a change or filed an
  issue that led to it — by `@username` with a link to the PR or issue. List
  only authors of merged PRs in `README.md` (with GitHub profile links) and on
  the About page in `SettingsPanel.qml`. Bump `manifest.json` on release and
  follow the release steps below.
- Tests: `node --test tests/`. Logic lives in `Model.js` (pure, tested); QML
  only wires it to Hyprland and draws.
- Plugin QML is not hot-reloaded reliably: `omarchy restart shell`, then
  `journalctl --user --since "-10 s" | grep spacedock`.
- Never synthesise keyboard input. Moving the pointer is fine; clicks and
  drags are tested by the user.
- Never edit `/usr/share/omarchy`.
- Config: `~/.config/omarchy/spacedock.json`.

## Releasing Spacedock

**Patch releases** (`vX.Y.Z` with `Z > 0`, such as `v0.15.1`) open directly
with the fixes. Skip the cover comment, image generation and upload.
**Major and minor releases** (`vX.Y.0`) include a locally generated cover.
A request to prepare a release or preview a cover stops before pushing
tags or publishing anything.

1. Review the changes since the previous release. Match the version in
   `manifest.json`, the dated `CHANGELOG.md` heading and the `vX.Y.Z` tag.
   Verify that every community contribution (pull requests, bug reports and
   suggestions that shaped the release) has a thank-you with `@username` and
   PR/issue links in `CHANGELOG.md`, and that each merged PR's author is listed in
   `README.md` (with their GitHub profile link) and in `SettingsPanel.qml`'s
   About contributors list. Run the tests from the repository root before
   committing and tagging.

   ```sh
   tag="v$(jq -r .version manifest.json)"
   node --test tests/
   uv run --with pillow python -m unittest tests/release_cover_test.py
   ```

2. **For major and minor releases only**, choose two or three short English
   highlights yourself from the changes users will notice. Write one line
   directly under the new heading, with at most 28 characters per point.

   ```md
   <!-- cover: Choose any screen edge | Minimize to the dock | Restore on any workspace -->
   ```

   Preview the PNG at the printed path before committing. Check the version
   and readability at phone width. Shorten any text that does not fit and
   render again. Include the cover line in the release commit.

   ```sh
   uv run tools/presentation/release_cover.py "$tag"
   ```

3. When publishing, push `new` with the release commit and open a pull
   request from `new` into `main`. Merge it once the required checks and
   reviews pass. Fetch the merged commit, run the tests on it and tag that
   exact commit on `main`. Push the tag and create the GitHub release with
   its English notes. Leave out the README screenshot and the cover comment.
   Keep all contributor thank-yous, `@username` mentions and PR/issue links.

4. **For major and minor releases only**, attach the cover from this checkout
   as soon as the release exists.

   ```sh
   uv run tools/presentation/release_cover.py "$tag" --publish
   ```

5. Check the published notes with `gh release view "$tag" --json url,body,assets`.
   Patch notes should start with text. For other releases, verify the single
   leading cover loads from the uploaded PNG. If the cover step fails, fix it
   and retry on the existing release. Return the release link and report any
   outstanding problems.
