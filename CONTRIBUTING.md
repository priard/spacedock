# Contributing to Spacedock

Thanks for considering a contribution to Spacedock.

## Branches and pull requests

- **Target the `new` branch.** `new` collects changes for the next release.
  `main` is reserved for released versions merged from `new` during a release.
- **Use a dedicated branch per pull request.** Fork the repository, start from
  the latest `new`, and create a separate topic branch for each pull request
  (for example `fix/window-focus` or `feat/de-translation`). Avoid committing
  changes directly to `main` or `new` in your fork.
- **Keep each pull request focused.** One topic per commit, with a commit body
  explaining *why* the change is needed.
- **Write everything in English:** code, comments, docs, changelog entries,
  commit messages and pull request descriptions.

```sh
git fetch upstream
git checkout -b feat/my-change upstream/new
```

## Code and styling

- **Keep logic testable.** Pure logic lives in `Model.js` and is covered by
  unit tests in `tests/`. QML files wire the model to Hyprland and draw the UI.
- **Match Omarchy's typography and style.** Use `Style.font.family` uniformly
  for text rather than introducing extra or mixed font families. Pull colours,
  spacing and corner radii from `qs.Commons` (`Commons.Color`, `Style`).
- **Keep borders crisp on fractional scales.** Size Rectangle borders with
  `Model.stroke(width, pixelScale)` and `border.pixelAligned: false`.
- **Keep QML text safe.** Set `textFormat: Text.PlainText` on `Text` items.

## Translations

1. Copy `i18n/en.json` to `i18n/<code>.json`, matching the language code Omarchy
   writes to `~/.config/omarchy/language`.
2. Keep `%1` / `%2` placeholders intact and match terminology from Omarchy's
   own catalogs under `/usr/share/omarchy/default/i18n/<code>/`.
3. Add the language to `README.md`, `tests/README.md`,
   `tests/live/appearance.qml` and `tests/live/popup.test.mjs` so 720p layout
   checks cover it.

## Testing and changelog

Run the test suite from the repository root before opening a pull request:

```sh
node --test tests/
```

When reloading changes on a live Omarchy desktop, plugin QML is not always
hot-reloaded reliably; restart the shell and check the journal:

```sh
omarchy restart shell
journalctl --user --since "-10 s" | grep spacedock
```

Add user-visible changes under `## [Unreleased]` in `CHANGELOG.md`. For UI
changes, include a screenshot and note which display scale or theme you checked.

## Recognition

Everyone who submits a merged pull request — or reports an issue or suggests a
change that makes it into a release — is thanked by `@username` with a link to
the PR or issue in `CHANGELOG.md` and the GitHub release notes. Authors of
merged pull requests are also listed in the **Contributors** section of
`README.md` and on the **About** page in Spacedock's settings.
