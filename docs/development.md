# spacedock: working notes

Omarchy dock plugin (Quickshell / QML), loaded live from
`~/.config/omarchy/plugins/priard.spacedock`: every file change reloads it.

- Everything in the repo is in English: names, comments, docs, changelog,
  commits, PRs. Talk to the user in Polish.
- No AI attribution anywhere. One topic per commit, body explaining why.
- Update CHANGELOG.md with every user-visible change. Bump `manifest.json`
  on release and follow the release steps below.
- Tests: `node --test tests/`. Logic lives in `Model.js` (pure, tested); QML
  only wires it to Hyprland and draws.
- Plugin QML is not hot-reloaded reliably: `omarchy restart shell`, then
  `journalctl --user --since "-10 s" | grep spacedock`.
- Never synthesise keyboard input. Moving the pointer is fine; clicks and
  drags are tested by the user.
- Never edit `/usr/share/omarchy`.
- Config: `~/.config/omarchy/spacedock.json`.

## Releasing Spacedock

When asked to release Spacedock, include a cover as part of the task.
Generate it locally. A request to prepare a release or preview a cover
stops before pushing tags or publishing anything.

1. Review the changes since the previous release. Match the version in
   `manifest.json`, the dated `CHANGELOG.md` heading and the `vX.Y.Z` tag.
   Choose two or three short English highlights yourself from the changes
   users will notice. One is enough for a single fix. Write one line
   directly under the new heading, with at most 28 characters per point.

   ```md
   <!-- cover: Choose any screen edge | Minimize to the dock | Restore on any workspace -->
   ```

2. Before committing and tagging, run the tests and preview the cover from
   the repository root. Inspect the PNG at the printed path. Check the
   version and readability at phone width. Shorten any text that does
   not fit and render again. Include the cover line in the release commit.

   ```sh
   tag="v$(jq -r .version manifest.json)"
   node --test tests/
   uv run --with pillow python -m unittest tests/release_cover_test.py
   uv run tools/presentation/release_cover.py "$tag"
   ```

3. When publishing, push the release commit and tag and create the GitHub
   release with its English notes. Leave out the README screenshot and
   the cover comment. Keep contributor credits and links. As soon as the
   release exists, attach the cover from this checkout.

   ```sh
   tag="v$(jq -r .version manifest.json)"
   uv run tools/presentation/release_cover.py "$tag" --publish
   gh release view "$tag" --json url,body,assets
   ```

4. Verify the notes start with one cover pointing to the uploaded PNG,
   the image loads and the rest of the notes are intact. If the cover
   step fails, fix it and retry on the existing release. Return the
   release link and report any outstanding problems.
