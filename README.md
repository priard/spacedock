![Spacedock on Omarchy, with the active workspace open between folded app stacks and pinned folders](docs/screenshots/spacedock.png)

# Spacedock

Spacedock is a [Quickshell](https://quickshell.org/) plugin for
[Omarchy](https://omarchy.org) that groups apps by [Hyprland](https://hypr.land/)
workspace. Drag a workspace number to move its windows, pins and layout together.
Keep everyday apps on the shelf and browse your folders without leaving the dock.

[Install](#install) · [Remove](#remove) · [Dependencies](#dependencies) · [Screenshots](#screenshots) · [Features](#features) · [Configuration](#config) · [Contributing](#contributing) · [Changelog](CHANGELOG.md) · [@priard on X](https://x.com/priard)

## Install

To install and enable Spacedock, run

```sh
omarchy plugin add https://github.com/priard/spacedock.git --enable
```

Right-click the apps button or an empty part of the dock to open **Settings**.
You can also open the panel from a terminal.

```sh
omarchy-shell spacedock settings
```

To update an existing installation, run

```sh
omarchy plugin update priard.spacedock
```

### Choose what happens to Omarchy’s dock

When both docks are active, the welcome dialog offers three choices.
You can change your choice later under **Spacedock settings → Behavior →
Omarchy dock**.

- **Disable plugin** selects **Plugin disabled**. Spacedock disables
  `omarchy.dock`, clears its background and restores the visibility setting
  that Omarchy’s minimize command needs. Only Spacedock appears.
  `Super+M`, the title bar’s − button and the right-click menu on an app
  all minimize windows to Spacedock.
- **Hide dock** saves the previous visibility and runs `omarchy dock visibility off`.
  Omarchy restores minimized windows and pauses `Super+M` and the title
  bar’s − button. You can still right-click a running app to minimize it.
  Choose **Restore dock** to undo the change or **Keep hidden** to finish.
- **Keep both** or close the dialog to leave Omarchy unchanged.

If you disabled the built-in plugin elsewhere while its visibility was off,
choose **Enable minimizing** on the Behavior page to restore `Super+M` and −.

For unattended setup, set `"onboardingHideDock": true` in
`~/.config/omarchy/spacedock.json` before first launch to request the same
**Hide dock** action once. Spacedock waits for unlock, checks that the dock
is active and clears the flag before acting. Disabling the built-in plugin
always requires a separate choice. Spacedock follows Omarchy’s display language.
English, Polish and Brazilian Portuguese are available.

### Launcher shortcut

`Super+Space` opens the Omarchy menu. By default, `Super+Alt+Space` opens
the app grid through Omarchy’s dock plugin. Hiding the dock keeps this
shortcut working. Disabling the plugin stops it.

You can still open the grid with `omarchy-shell spacedock apps` or set
**Settings → Behavior → Apps button** to **App launcher** and click it.
Spacedock never changes your keybindings automatically.

**Optional** — To make `Super+Alt+Space` open the grid through Spacedock,
paste this block into a terminal. It adds the binding once and reloads Hyprland.

```sh
(
  file="$HOME/.config/hypr/bindings.lua"
  line='o.rebind("SUPER + ALT + SPACE", "Spacedock apps", hl.dsp.global("spacedock:apps"))'
  [ -r "$file" ] || exit 1
  grep -Fqx -- "$line" "$file" || printf '\n%s\n' "$line" >> "$file" || exit 1
  hyprctl reload && hyprctl configerrors
)
```

For manual setup, **Settings → Behavior → Copy binding** copies the same
line. Paste it at the end of `~/.config/hypr/bindings.lua` and run
`hyprctl reload`. If you customized `o.bind` to mirror Alt to AltGr, put
`hl.unbind("SUPER + MOD5 + SPACE")` just above the new line to avoid
triggering both actions with AltGr.

To undo the change, remove the lines you added and run `hyprctl reload`.

## Remove

If you hid Omarchy’s dock or disabled its plugin in Spacedock,
set **Settings → Behavior → Omarchy dock** back to **Visible** first. This
re-enables `omarchy.dock` and restores the saved visibility and background.
Then run

```sh
omarchy plugin remove priard.spacedock
```

Omarchy asks for confirmation before deleting the plugin directory.
Your pins and preferences stay in `~/.config/omarchy/spacedock.json`.
Save receipts (`.spacedock-last-save` and `.spacedock-moves`) can remain
beside it. Cached file previews in `thumbs/`, rendered icons in `icons/` and
the `backdrop` colour sample can remain under `$XDG_CACHE_HOME/spacedock`
(default `~/.cache/spacedock`). You can remove those cache files once the
dock has stopped. Remove any agent hooks, [launcher shortcut](#launcher-shortcut)
or Hyprland fallback configuration you added separately.
To keep the plugin installed but stop it, use `omarchy plugin disable priard.spacedock`.

## Dependencies

Spacedock runs inside Omarchy's Quickshell session on Hyprland. Its local
helpers use Bash, Python 3, PyGObject (`python-gobject`) and GIO. It uses
Omarchy's CLI, `hyprctl`, `uwsm-app` and `xdg-open` to manage workspaces,
launch apps and open files.

The following tools support individual features.

- **Folders** use `inotifywait` for live updates. Image and video thumbnails
  use `vipsthumbnail` and `ffmpegthumbnailer` when a cached thumbnail is
  unavailable. **Trash** uses GIO and GVfs.
- **Appearance** uses ImageMagick for wallpaper contrast. Spacedock
  checks icon sets with librsvg and Qt's `qml6`.
- **Removable drives** use `lsblk` and `findmnt` from util-linux.
  Eject uses `udisksctl` and `notify-send`.
- **Tailnet** is optional. It uses the local Tailscale service and CLI,
  `curl`, `jq` and `bsdtar`. Folio opens SFTP locations, `wl-copy` copies
  addresses and the desktop portal provides the file picker.
- **[Agent badges](#agent-badges)** can read local herdr sessions and
  T3 Code's SQLite database. Neither app is required to use the dock.
  Turn off both **Agent status** and **Agent icons** under **Icons** to stop
  local process scans and the database watcher. Turn off **Tailnet** under
  **Extras** to stop local device discovery and clear the device list.

## Screenshots

**Switch workspaces.** The active workspace stays open. Hover over a folded
stack to reveal its apps, then click the window you want.

![Workspace 4 expands to reveal two apps, with the pointer over Thunderbird](docs/screenshots/hover-open.webp)

**Pin a folder.** Drag a directory from Files and release it on **+ Pin folder**
to add a shortcut. Dropping it on an existing folder copies it there.

![The Pin folder target above the folder shortcuts](docs/screenshots/pin-folder.webp)

**Preview a file.** Open a folder, point to a file and press **Space** for
Quick Look. Press **Space** again to return to the grid.

![Quick Look displays Liftoff.png beside the contents of the Orion folder](docs/screenshots/quick-look.webp)

<details>
<summary><strong>See the folder fan and appearance settings</strong></summary>

Choose a fan for a few recent files, a grid for thumbnails or a list for long filenames.

![A fan of five files above the Launch folder](docs/screenshots/folder-fan.webp)

Under **Appearance → Spacing**, choose **Relaxed**, **Compact** or **Extra compact**.
The last option also reduces the padding around the dock without shrinking the icons.

![Appearance settings with Compact spacing selected](docs/screenshots/appearance.webp)

</details>

The screenshots show Spacedock with the Fuchsblau theme, Omarchy's Papercraft
icons and a few local icon overrides. The spaceport illustration was created
for Spacedock. The windows and files are examples.

Use the [presentation kit](tools/presentation/README.md) to render a demo GIF,
make a cover or compare dock widths with the same set of apps.

Read about the [workspace model](docs/concept.md) and
[ideas for future versions](docs/ideas.md).

## Features

- **Sections.** Each workspace with pinned apps or windows (and the one in
  front) gets a section: its label, the apps pinned to it, then the apps
  running there unpinned. Each app shows up to three dots in window
  cycling order. The focused window's dot stretches into a bar. If there
  are more windows, they share the last solid dot. A hollow dot for
  minimized windows takes one of the three spots. A faint dot under a pin
  means the app only runs on another workspace.
  Omarchy gives every monitor its own block of ten workspaces, so the dock
  on each monitor shows that block, numbered 1–10 as on the bar and as
  Super + number counts them.
- **Pinned to a workspace.** Clicking an app in a section brings its window
  forward (again: the next one). With no window there, the pin takes you to
  the app on another workspace. An app that isn't running starts on the pin's
  workspace. Right-click the pin to bring a window over or open a new one.
- **Workspace as a set.** Click a workspace’s number to go there.
  Double-click an empty one to also start its pinned apps, or right-click any
  number and choose **Start pinned apps on workspace N**. Apps already open or
  minimized anywhere are skipped. To start them with one click, choose
  **Settings → Workspaces → Start pinned apps → Single click**.
- **Reorder workspaces.** Drag a number and the other sections slide
  aside. Drop **4** before **1** to make it the new **1**. Workspaces
  **1–3** shift to **2–4** with their windows, pins and saved Omarchy
  layouts. The bar and `Super` + number follow the new order. Release
  outside the workspace row to cancel.
- **Shelf.** A launcher for apps you use everywhere. A click opens the app on
  the workspace in front, even if it already has a window there. A minimized
  window is restored first. Open windows, attention cues and agent badges
  show in the workspace sections, not on the shelf. The shelf folds into
  a stack like the other sections and opens on hover (or stays open).
  The first time Spacedock runs, before it has saved any settings, the
  shelf starts with the apps pinned to Omarchy's dock, in the same order.
- **Drag** an app onto a section to pin it there. Its windows follow from
  the original workspace once the pin is saved, and you stay where you are.
  Hold **Ctrl** while dropping to go there with them. **Settings → Behavior →
  Follow dragged apps** makes following the default, and **Ctrl** then stays
  put. Drag it onto the shelf to pin it there or off the dock to unpin it.
  Right-click to pin, unpin, minimize or close windows.
  The menu lists the app's windows by title, so
  you can choose one to focus or minimize. The shelf and workspace pins list
  windows across workspaces with their numbers. An unpinned icon lists only
  the windows on its workspace.
- **Minimized windows.** Windows parked on Omarchy's `special:minimized`
  workspace appear as 16:10 cards beside Trash. Each snapshot is centred
  and cropped to fill its card without stretching. Three or more
  windows fold into one stack. Hover over the stack or click it to spread
  the cards out. The stack folds again when you leave the dock. Open **»**
  for any cards that don't fit. Hover over a card for the app name and
  window title, click to restore on the current workspace, or
  right-click to restore here, return to the original workspace, or close.
  A hollow dot under a workspace pin marks a minimized window. When the pin
  has no open window on its workspace, click it to restore one there. A
  window minimized from another workspace comes back this way if the app has
  no open window at all.
  A shelf pin uses the current workspace. Right-click either pin for
  the same restore choices as the card.
  Restoring elsewhere leaves the pin in place and shows the running window
  on its new workspace.
  Spacedock keeps up to eight snapshots per dock in memory, each at most
  128 pixels on its longest side. Later cards show app icons. Adding another
  window or folding the stack preserves existing snapshots. Each capture
  waits for Hyprland to confirm both outputs are awake and the session is
  unlocked. While the tray is visible, the dock
  rechecks once per second. A lock, sleep, unknown state or a reply older than
  two seconds releases the frame. Hidden trays release it too. Turn off
  **Settings → Workspaces → Minimized window thumbnails** to use icon cards. Right-click any running app to minimize it, run
  `omarchy-shell spacedock minimize` for the focused window, or choose
  **Settings → Behavior → Omarchy dock → Plugin disabled** (disables the
  built-in `omarchy.dock` plugin and keeps Omarchy's dock background clear so
  Hyprland blur settings stay intact) so floating titlebar `−` buttons and
  `Super + M` minimize directly into Spacedock without showing a second dock.
  Setting **Omarchy dock** to **Hidden** runs `omarchy dock visibility off`, which
  also restores any windows currently minimized on `special:minimized`.
- **Collapse.** Sections other than the one in front fold into a small stack
  and open out when you rest the pointer on them or go to the workspace.
  Folded sections and the shelf show up to three full-opacity icons.
- **Screen fit.** As space runs out, gaps shrink, inactive groups fold and
  icons get smaller. The dock prioritizes workspace numbers and the active
  and hovered sections. Open **»** for the remaining items. During a drag
  the dock can unfold a group and checks the target before accepting a drop.
  If a different item moves under the pointer, move out of the original
  slot and back onto the intended target before releasing the file.
  In a context menu, use ↑ and ↓ to select, Enter to activate, → to enter
  a submenu and ← or Escape to go back.
- The **apps button** opens the Omarchy menu or Omarchy's app launcher, or
  is hidden. Drag an app out of the launcher onto the dock to pin it there:
  a folded section or shelf opens while you hold it over it, and the icons
  part to make room where it will land. Run `omarchy-shell spacedock apps`
  to toggle the app grid even with the button hidden.
- **Pin a folder.** Drag one local directory from Files onto the dock, then
  release it on **+ Pin folder** beside the folder shortcuts. This adds a shortcut
  even when the row is empty. Dropping on an existing folder copies the
  directory into it. The pin target stays hidden for existing shortcuts.
- **Folders.** Choose a fan of recent files, a grid or a list.
  Right-click to sort by date added, modified, created, name or kind.
  Show the folder as an icon or a stack of its newest files.
  Click a subfolder to step into it. The path on top,
  Backspace, Alt+Left or the mouse's back button lead back. Drag a file out
  onto an app's window, a folder or an app on the dock.
  If a fan would extend off the screen, the dock uses a scrollable grid.
  A stack requests three files and an open folder shows up to 120.
  For very large or slow folders the dock flags a partial listing. Open
  the folder in Files for the complete contents. With `inotifywait`, one
  watcher follows stacks, open folders and their current subfolders.
  It reconnects when a folder is moved and replaced. Thumbnail updates
  preserve your scroll position in the grid and list.
  Without it, folders refresh once a minute while the display is awake.
- **Drives.** USB sticks, drives and SD cards sit at the dock's end while
  Omarchy has them mounted, drawn as a USB stick in the theme's accent, and
  work as folders do: their contents, drops, sort and view (shared by all
  drives). Eject checks the disk and its mount points, unmounts the
  volumes, locks encrypted ones and requests power-off. Spacedock reports
  safe removal only when UDisks confirms power-off. Readers without
  power control can report a failure even after a successful unmount.
  A changed disk or mount point, a missing disk sequence number, or an
  active RAID or LVM mapping stops ejection. Before copying to a drive
  the dock checks the disk sequence and mount ID against the open
  destination. If that check fails, select the mounted drive again.
  If the drive list cannot be read, the dock keeps the previous list
  and retries once. Copying and ejecting still require a fresh check.
- **Quick Look.** Space over a file in a folder shows it; Space or Escape
  closes it.
- **Drop local files** on an app that supports their file types to open them
  with it. The dock checks the launcher again and waits up to 1.2 seconds
  for the target workspace to become active. An app may reuse an existing
  window on a different workspace. Drop files on a folder to copy them in.
  Name collisions get a numbered copy. Each drop accepts up to 1,024 local
  paths and 128 KiB of path arguments in total. Split larger selections
  into smaller batches. For an app to receive multiple files at once, its
  desktop entry must accept a list (an unquoted `%F` or `%U` argument
  in `Exec`). For other apps, drop one file at a time.
- **Trash.** The basket at the end of the dock fills when there are items in the
  system Trash. Hover for the count, or enable a badge in Settings → Extras.
  Drop local files and folders on it to move them to Trash. Click to open
  it in your default file manager. Flea 0.4.3 opens the local Trash folder
  as a regular directory. To restore items to their original locations,
  right-click the basket and choose **Restore files in Folio…**.
  Dragging a pinned app or folder shortcut from the dock onto the
  basket only unpins it.
  Right-click and confirm **Empty Trash** to permanently remove the checked
  items, including those on mounted drives. A change invalidates the
  confirmation. The confirmation opens on **Cancel** and ignores an
  immediate second click on Delete. If emptying stops partway through,
  the dock reports how many entries it removed. On the next check it
  restores temporary names and restore records for remaining items
  without resuming deletion. Reconnect the original drive if recovery
  is pending. Other available Trash locations can still be checked.
  When emptying, the dock writes a private `.spacedock-volume` marker
  in each participating Trash root, outside the files and info folders.
  Recovery after a device number change checks this marker, the original
  mount path and the directory inode numbers.
  If a crash leaves the last removal unconfirmed and the item is gone,
  the dock keeps a private copy of the restore information in
  `$XDG_DATA_HOME/spacedock/trash-unresolved-*.json` (normally under
  `~/.local/share`). The next empty operation needs a new confirmation.
  Use your file manager if Spacedock cannot verify the items
  or if there are more than 4,096 entries including directory contents,
  or folders nested more than 32 levels deep.
- **Tailnet.** While Tailscale runs, its online machines sit at the dock's
  end, folded into the Tailscale mark (or open, or folded only above three,
  as set). Without Tailscale, or while it is stopped or logged out, nothing
  shows. Drop files or folders on one to send them with Taildrop. Choose
  the original file or folder when the selection is a symbolic link.
  Allow space for temporary copies and folder ZIP archives. The dock
  rechecks the device identity, DNS name and file sharing permission
  after preparing the selection. Click a device to open it in Omarchy's
  Files over SFTP, send files or copy its name, DNS name or addresses.
  The desktop file chooser accepts individual files, including names with
  line breaks. To send a folder, drag it directly to the device.
  Each machine shows its OS on a screen in the theme’s accent color.
- **Appearance.** In **Settings → Appearance → Spacing**, **Compact** (the
  default) keeps apps close together and **Relaxed** spreads them out.
  **Extra compact** also trims the space around each icon and along all
  four edges, making the dock narrower and shorter at the same icon size.
  Omarchy keeps Hyprland's blur off unless one of its glassy toggles is on,
  so with **Blur** on Spacedock turns on the same glass Omarchy's dock and
  bar use whenever blur is currently off, leaving custom user or theme blur
  settings alone. A session that renders on the CPU stays without blur.
  With auto-hide off and Hyprland's blur optimizations enabled, the dock
  blurs the wallpaper so nearby windows don't change its tint. Popups and
  auto-hidden docks still blur the windows underneath them.
  With **Background → None** or zero opacity, only the active workspace
  has a tinted highlight with local blur where the compositor supports it.
  Choosing **None** turns off the dock border and hides its switch.
  Restoring the background brings back the previous opacity, blur and
  shadow settings. The border stays off until you turn it on again.
  Corners also control the workspace highlight and the running indicators.
- **Icons.** Adjust icon size, hover effects and attention cues. Choose a
  set just for the dock or follow Omarchy's selection under Look → Icons.
  Spacedock centres visible artwork within the selected size and adjusts
  for transparent margins. Solid squares appear slightly narrower than
  circles so they look similar in size.
  Folders and Trash use Omarchy's app icon palette, with a contrasting
  outline when the main colour blends into the wallpaper.
  Papercraft gives Spotify dark waves in the dock while preserving
  custom icons and the desktop theme. If an SVG fails to load, the dock
  keeps the last working icon set. It checks SVG files with the Qt
  image decoder before replacing the cache.
- **Dock position.** Right-click the apps button or empty dock space and
  choose **Dock position**, or use **Settings → Behavior → Dock position**.
  Pick any edge free of the Omarchy bar. A hidden bar leaves all four
  available. If the bar moves onto the dock's edge, the dock temporarily
  moves to the opposite edge and returns once its preferred edge is free.
- **Auto-hide.** Smart (the default) hides the dock when a window reaches
  its edge. You can also choose Always or Off. Rest the pointer on the
  chosen screen edge to bring the dock back and keep it open. Smart
  auto-hide is also a switch in the apps button's right-click menu.
  A scratchpad hides the dock on its own monitor.
- **Previews.** Rest the pointer on another workspace to see it live; click
  a window to jump to it. Up to four visible windows stream live. The
  others remain clickable with their app icons. Capture waits for Hyprland
  to confirm both displays are awake and the session is unlocked. A lock,
  missing lock data, sleep or a report older than 1.5 seconds stops capture.
  Turn off **Workspace previews** under **Workspaces** to disable them. With a folder or
  menu open, or while a display sleeps, the dock checks monitor state
  once a second so it can release focus and return on wake.
- **Agent badges.** A terminal running a coding agent shows whether it works,
  waits for you, or is done, with the agent's icon in its corner; T3 Code
  shows its threads the same way (see [Agent badges](#agent-badges)).
- **Settings** (right-click the apps button or the dock's empty space, or
  `omarchy-shell spacedock settings`): pages for appearance, icons,
  behavior, workspaces, the shelf, folders, Extras and About. Extras groups
  Trash, tailnet machines and removable drives with their options.
  **About** shows the installed version, source code and a link to [@priard on X](https://x.com/priard).

## Config

Workspace reordering works out of the box with Hyprland's
`hl.dsp.workspace.change_id`. It only uses visible numbers in the same
monitor's block of ten. Hidden numbers keep their assignments. Spacedock
cancels a move if it would affect a workspace borrowed from a disconnected
monitor, a workspace with windows minimized by Omarchy, or an unrecognised
Omarchy layout file. Rejected moves restore the previous pins and layouts
where possible. An interrupted move leaves a private transaction record
until Spacedock can determine its outcome. While a move is unresolved,
further saves pause. The dock checks for a late reply without repeating
the move. If the compositor loaded a temporary layout, Spacedock reapplies
the current layout files before resuming saves. If synchronization
is still pending at startup, the dock opens in read-only mode.

If windows shift by one workspace after the monitor wakes, see
[Workspaces after monitor sleep](#workspaces-after-monitor-sleep).

The settings panel saves to `~/.config/omarchy/spacedock.json` and watches
for edits. Use a regular file owned by your user, up to 256 KiB. If the
file becomes unreadable, Spacedock keeps the last good settings and pauses
writes until you fix it. A conflicting save reloads the file. Use absolute
folder paths or paths starting with `~/`. The dock ignores repeated slashes
and `.` components. Paths containing `..` stay in the file but remain hidden
to avoid resolving a parent across a symbolic link. Editing the folder list
preserves hidden entries and unrecognized fields. A private
`.spacedock-last-save` receipt beside the configuration lets the dock
check whether a pin was saved if the helper exited before replying.
The adjacent `.spacedock-moves` file keeps the last 32 workspace move
results so the dock can match a delayed reply to the original request.

The dock follows Quickshell's application list. With `inotifywait` it
also detects in-place edits to `.desktop` files directly inside the XDG
`applications` directories.

```json
{
  "shelf": true,
  "collapse": true,
  "pins": { "shelf": ["zen"], "3": ["org.mozilla.Thunderbird", "mattermost-desktop"] },
  "layoutIcons": true,
  "folders": [{ "path": "~/Downloads", "name": "Downloads", "icon": "folder-download",
                "sort": "added", "view": "auto", "display": "stack" }],
  "position": "bottom", "autohide": "smart",
  "background": "theme", "opacity": 85, "blur": true, "shadow": false,
  "corners": "theme", "density": "compact",
  "iconSize": 36, "hover": "lift", "attention": "bounce", "menuButton": "grid",
  "motion": "theme"
}
```

`position` accepts `top`, `bottom` (default), `left` or `right` and applies to
all monitors. Each dock fits its icons to the space on its own screen.

Pins are desktop ids. `shelf: false` hides the shelf (its pins are kept),
`collapse: false` shows every section open; `defaultSpaces: false` drops
the monitor's empty workspaces 1–5. `layoutIcons: true` marks each workspace's layout
next to its number, as Omarchy's bar does: a square tiles, a circle scrolls, a
triangle floats. A folder's `icon` is `folder`,
`folder-download`, `folder-documents`, `folder-pictures`, `folder-music` or
`folder-videos`. Its `sort` is `added`,
`modified`, `created`, `name` or `kind`, its `view` `auto`, `fan`, `grid` or
`list`, its `display` `folder` or `stack`. `drives: false` hides plugged-in
drives; `driveFolder` holds their `sort`, `view` and `display`. `tailnet: false` hides the
tailnet's machines; `tailnetFold` is `folded` (the default), `auto` (fold
above three) or `open`. `trash: false` hides the basket and stops watching Trash.
`trashCount: true` adds a badge to a full basket. Spacedock uses GIO and
GVfs from the standard Omarchy installation. If the system Trash is
unavailable, the basket stays hidden. A failed drop never falls back to
permanent deletion.
Everything else has a row in the settings.

Without a file, the dock starts compact with the theme's background at 36%
opacity, blur and a shadow, no border and smart auto-hide. It has the app
grid as its first button, Downloads, Trash, drives and the tailnet folded
into one icon. A folder that
does not exist yet keeps its icon and fills in once it is created.

### Workspaces after monitor sleep

On Omarchy 4.6.1, windows on workspace 1 can return on 2 while the
pin stays on 1, even if you never dragged a workspace. This can happen
when the last monitor disconnects during sleep. Omarchy assigns new
workspace numbers to Hyprland's temporary `FALLBACK` output and can
lose the original numbering when the display returns.

The **optional** [Hyprland helper](scripts/workspace-fallback.lua)
prevents [this shift](https://github.com/omacom/omarchy/issues/22530)
on future disconnects. Move any affected windows back manually.
Installing the dock leaves your Hyprland config unchanged. If you
already applied the workaround inline, skip these steps.

First, copy the helper into your Hyprland config directory.

```sh
cp -i ~/.config/omarchy/plugins/priard.spacedock/scripts/workspace-fallback.lua ~/.config/hypr/spacedock-fallback.lua
```

Then add this line at the end of `~/.config/hypr/hyprland.lua`, after Omarchy's defaults.

```lua
require("default.hypr.require_optional").module("hypr.spacedock-fallback")
```

Run `hyprctl reload` and check that `hyprctl configerrors` prints no errors.
The helper lets Omarchy handle disconnects when it already excludes
`FALLBACK`. To remove the workaround, delete the line and the copied
file, then reload Hyprland.

## Tests

The suite uses Node.js, Lua 5.3 or later, Python 3 and Omarchy's
`python-gobject` package. Tests use temporary files and simulated drives.
See [testing and resource measurements](tests/README.md) for the isolated
Qt and Wayland checks, the [repeatable dock benchmark](tests/README.md#repeatable-dock-benchmark)
and passive measurements of the whole shell.

```sh
node --test tests/
```

## Agent badges

Nothing to set up for the agents Omarchy installs from its menu (Claude Code,
Codex, Grok, OpenCode, Pi, Copilot, Antigravity, Cursor, Qwen, Kimi and the
rest):

- **The bottom-left logo** identifies the agent running in a terminal.
  Spacedock checks a bounded part of the process tree for known terminals
  and editors and reads their [herdr](https://herdr.dev) sessions. The logo
  can stay visible while the agent is idle. If several windows share a PID,
  Spacedock leaves ambiguous badges off. Busy desktops rotate through
  terminals and sessions, keeping the last result for any skipped this
  time. Periodic agent checks pause when all displays sleep.
- **The top-right badge** shows the agent's state. In a herdr session,
  right-click the terminal icon to see its agents and select one to focus
  its pane. A folded workspace shows one badge for the whole group.
  When several states apply, waiting (!) takes priority over working
  (spinning arc), followed by done (✓).
- **T3 Code** gets a badge for its threads: a "!" when one asks a question
  or an approval, or failed; a spinning arc while they work, with their
  count past one; a check when one finished and you have not opened it in
  T3 Code yet. Right-click it for recent threads, with decisions that
  need your attention first; threads sharing a project group into a
  collapsible tree with project badges, and selecting one opens it directly
  in T3 Code. The badge includes threads outside the menu. The threads are
  read from T3 Code's database, read-only, whenever it changes. Project
  badges support emoji, monograms and non-interlaced PNG files up to
  256 × 256 pixels and 64 KiB. Other images use a monogram. The helper
  validates PNG data and strips metadata before passing it to Qt. A temporary
  read error keeps the previous result while the dock retries.

"Agent status" and "Agent icons" on the Icons settings page turn either off.

An agent run outside herdr shows its icon, and its state only when it
reports it. For Claude Code, add the reporter to its hooks in `~/.claude/settings.json` (merge
with the hooks you have):

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/priard.spacedock/hooks/agent-hook working", "async": true }] }],
    "PostToolUse": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/priard.spacedock/hooks/agent-hook working", "async": true }] }],
    "PermissionRequest": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/priard.spacedock/hooks/agent-hook waiting", "async": true }] }],
    "Notification": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/priard.spacedock/hooks/agent-hook waiting", "async": true }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/priard.spacedock/hooks/agent-hook done", "async": true }] }],
    "SessionEnd": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/priard.spacedock/hooks/agent-hook end", "async": true }] }]
  }
}
```

Any other agent can report the same way:
`omarchy-shell spacedock agent <session> <working|waiting|done|end> <pid,pid,...>`,
where the pids are the agent's process and its ancestors, nearest first. The
badge goes on the nearest one that owns a window. An agent whose first pid
dies is dropped within 20 seconds.

## Translations

Copy `i18n/en.json` to `i18n/<code>.json` (the code Omarchy uses in
`~/.config/omarchy/language`) and translate the values; keep `%1` holes.
`node --test tests/` checks the keys.

## Contributing

Contributions, bug reports and suggestions are welcome. Fork the repository,
create a dedicated branch per pull request from `new`, and open your pull
request against `new` (`main` is kept for releases). See
[CONTRIBUTING.md](CONTRIBUTING.md) for full details.

## Contributors

Thanks to everyone who has helped improve Spacedock:

- [@nimph977](https://github.com/nimph977)
- [@silvaivanilto](https://github.com/silvaivanilto)

## License

MIT, © 2026 Lukasz (priard).
