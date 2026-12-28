# Concept

Spacedock is a dock for people who keep each workspace for one kind of work:
mail and chat on 3, music on 9, code on 2. A regular dock lists apps and
leaves the workspaces to the bar; Spacedock puts the two together, so the dock
answers "what runs where" and "where does this app belong".

## Model

- **An app has one home.** It is pinned either to a workspace's section or to
  the shelf, never to both and never twice. Dragging moves the pin, so there is
  nothing to keep in sync.
- **A pin leads home.** With no window on its workspace, a pin goes to the
  app's window on another one rather than starting a second copy. The shelf
  is the place for apps that should open wherever the user is.
- **Sections show reality too.** A section lists its pinned apps first, then
  whatever runs on that workspace unpinned. Windows of a shelf app show in the
  section of the workspace they are on.
- **The shelf is for apps you use everywhere** (a browser, the file manager):
  clicking one opens it on the workspace in front, whether or not it already
  runs. A minimized window comes back first. The shelf launches and the
  sections show what runs, so shelf icons carry no dots, attention cues or
  agent badges.
- **A workspace is a set.** Double-clicking the number of a workspace where
  nothing runs goes there and starts its pinned apps, which sets up "mail".
  A single click only goes there, unless set to start them too.
- **The number is a position.** Dragging it moves the whole set. Hyprland
  renumbers the workspaces, so windows keep their arrangement and the same
  window stays focused. Spacedock moves the pins and saved Omarchy layouts
  to the corresponding numbers.
- **The workspace in front is the one that matters.** Other sections fold into
  a stack, so the dock stays short however many apps are pinned, and open out
  when the pointer rests on them.

## Variants

Two switches give the three layouts considered during design:

| Variant | `shelf` | `collapse` |
| --- | --- | --- |
| A: shelf, folded sections (default) | true | true |
| B: sections only, folded | false | true |
| C: sections only, all open | false | false |

## Look

The apps button, slot sizes and hover scale follow Omarchy's own dock, and all
colours come from the Omarchy theme (`qs.Commons`), so the dock follows theme
switches. The section in front carries the theme's accent.

## Decisions

- Launching on another workspace switches there first and starts the app with
  Omarchy's app library, so it opens where the user now looks. Exec rules were
  not used: single-instance apps open their window from an existing process,
  which the rule does not match.
- A pin never asks whether an app is limited to one window. Few launchers
  declare it (Spotify does not), and starting a running single-window app
  raises its window and pulls the user to that workspace.
- The number uses a double click, not a modifier. The dock takes no keyboard
  focus, and Wayland reports modifiers only to the focused surface.
- Pins are desktop ids. A pinned app that is not installed is hidden, not
  removed from the file.
- The section list and each section's icons follow keyed models, so delegates
  (and their animations) survive windows opening and closing.
