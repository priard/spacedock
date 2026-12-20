# Spacedock presentation kit

Render an English demo, cover or comparison from the repository root on
Omarchy. Each command prints the output path. Use Python 3, Quickshell,
Sway, grim, FFmpeg and the Omarchy Papercraft icons. The typefaces are
Inter, Inter Display and JetBrainsMono Nerd Font.

```sh
tools/presentation/render.py tailscale
tools/presentation/render.py workspaces
tools/presentation/render.py cover
tools/presentation/render.py compare
```

| Scene | Output | What it shows |
| --- | --- | --- |
| [tailscale](tailscale.json) | 12.6 s GIF | Drag a file to a Mac and a folder to an Android phone via Taildrop |
| [workspaces](workspaces.json) | 12 s GIF | Preview two windows, drag their icon from workspace 3 to 5, then switch to one window |
| [cover](cover.json) | 1280 × 720 PNG | A two-line headline, the ringed planet and a dock |
| [compare](compare.json) | 2560 × 1440 PNG | Three configurations of the same workspaces with measured dock widths |

Output goes to `~/Pictures/Spacedock` by default. Add `--out DIRECTORY`
to change it. Rendering again replaces the file with the same name.
Each GIF loops at 960 × 540 and 20 fps. A scene with an `alt` field also
writes an English `.alt.txt` file for the image description on X.

## Make a new cover or comparison

Copy a preset, edit the copy, then pass the JSON path to the renderer.
The filename determines the output name. For example, this produces
`~/Pictures/Spacedock/launch.png`.

```sh
cp tools/presentation/cover.json /tmp/launch.json
$EDITOR /tmp/launch.json
tools/presentation/render.py /tmp/launch.json --out ~/Pictures/Spacedock
```

- Set `label` to a short topic. On a cover, `title` and `accent` form the
  first and second lines. Keep each to about 15 characters for large type.
- Give `apps` one array per workspace. Use the names in
  `/usr/share/omarchy/icons/papercraft/` without the `.svg.tpl` suffix.
  Repeat a name within a workspace for multiple windows of one app.
  `active` starts at 1. An empty array keeps a numbered drop target.
- Set `size` to 24–64 logical pixels. `density` accepts `relaxed`,
  `compact` (default) or `dense` (Extra compact). `foldSingle` folds
  inactive workspaces that have just one app.
- A comparison has one `title` and exactly three `rows`. Give each row its
  own `label`, `size`, `density` and optional `foldSingle`. All rows use
  the same app list, active workspace and scale. The displayed icon size
  and dock width come from the fitted dock in logical pixels. The PNG is
  captured at 2×. Keep size and folding constant to isolate spacing, or
  identify each changed setting when comparing full setups.

## Visual style

- Use the launch artwork in [assets](assets), the Fuchsblau palette in
  [colors.toml](colors.toml) and the Papercraft icons. The sky stays still.
  Leave the upper right for the planet, a drop source or a live preview.
- [Headline.qml](Headline.qml) places the three warm stripes and uppercase
  topic above the action. Use Inter Display at weight 780. The first line
  is cream `#fff1da`, the result is mint `#67e2d4` and the selected target
  can use amber `#ffb673`. Use Inter for labels and measurements.
- Compose on a 640 × 360 grid, with 36 px left padding and 50 px above
  the label. Leave the lower third for the dock. Comparisons double the
  grid and center each dock at the same scale.
- Show a short action, its destination and the visible result. Keep names
  and workspace numbers consistent across cuts. Pause before a drop and
  leave the result visible for at least a second. Return to the opening
  frame so a repeat makes sense without audio.
- Read the export at about 400 px wide. Check that the pointer, preview,
  guides and labels stay clear of each other and the result survives the
  loop. Verify the alt text after changing a sample or its numbers.

## Change an animation

For copy edits, duplicate either GIF preset and edit `cues` and `alt`.
The cue format is `[seconds, firstLine, secondLine, warm, maxWidth]`.
The last two fields are optional. Start at zero, use increasing times and
repeat the opening caption at the end. Use a smaller width beside a preview.
The existing gestures depend on the app lists and timing in the presets.

For new actions, copy [Sharing.qml](Sharing.qml) or [Moving.qml](Moving.qml)
and its JSON. Register the new type in `SCENES` in [render.py](render.py)
and in the story loader in [shell.qml](shell.qml). Set `duration` in seconds.
Use `prepare()` to find dock targets after layout. [Pointer.qml](Pointer.qml)
takes waypoints of `[seconds, x, y, optionalArcHeight]` and an array of click
times. [Guide.qml](Guide.qml) draws an arrow from the text to a target.
Emit `STAGE_OK` only after verifying the intended effect in the sample model.

## What the recording uses

The renderer starts a temporary headless Sway display with a private home,
theme and cache. It copies Spacedock's QML and JavaScript into the scene and
aligns the overlay margin in that copy. [DemoDock.qml](DemoDock.qml) supplies
sample windows and devices to the real dock components. The workspace scene
uses the preview layout with illustrated contents. The Taildrop scene checks
the selected recipients and shows the transfer result as an illustration.
Neither scene moves personal windows, reads a live tailnet or sends files.
Keep sample data and output media separate from personal desktop captures.
