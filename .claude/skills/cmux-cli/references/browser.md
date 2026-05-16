# Browser automation

cmux ships with a built-in WKWebView browser pane that exposes a Playwright-shaped API through `cmux browser`. Every command runs against a **browser surface** — either an explicit `--surface <ref>` or the current surface if it is a browser.

## Dispatch shape

```
cmux browser [--surface <ref>] <action> [args]
```

`--surface` is also accepted positionally as the first token (`cmux browser surface:7 click …`). Prefer the named form for clarity.

## Core loop

```
open  →  snapshot --interactive  →  act with refs  →  wait  →  re-snapshot
```

DOM changes invalidate element refs returned by a previous snapshot. After any navigation, click that changes content, or `wait` that resolves on new state, **re-snapshot** before continuing.

## Open / navigate

```bash
cmux browser open https://example.com --json          # new browser surface
cmux browser open-split https://example.com           # split next to current pane
cmux browser new https://example.com                  # new surface in current pane

cmux browser --surface $B goto https://example.com/login --snapshot-after
cmux browser --surface $B navigate https://example.com/about
cmux browser --surface $B back
cmux browser --surface $B forward
cmux browser --surface $B reload --snapshot-after
cmux browser --surface $B url                         # current URL
cmux browser --surface $B get-url                     # alias
```

`--snapshot-after` runs a fresh `snapshot --interactive` once the action settles. Saves a round trip.

## Snapshot

The snapshot is the agent's "vision". Always use `--interactive` so the output includes stable element refs (`e1`, `e2`, …) you can pass to `click`, `fill`, etc.

```bash
cmux browser --surface $B snapshot --interactive
cmux browser --surface $B snapshot --interactive --compact      # condensed format
cmux browser --surface $B snapshot --interactive --cursor       # show focused element
cmux browser --surface $B snapshot --selector "main" --max-depth 3
```

| Flag | Meaning |
|---|---|
| `--interactive` / `-i` | Interactive nodes only + element refs |
| `--compact` | Condensed token-efficient format |
| `--cursor` | Highlight the currently focused element |
| `--max-depth N` | Cap tree depth |
| `--selector CSS` | Scope to a subtree |

Refs (`e3`, `e7`, …) survive small attribute changes better than CSS selectors but break on navigation or DOM rebuilds.

## Click / hover / focus / scroll

All accept either an element ref (positional) or `--selector CSS`. Add `--snapshot-after` to auto-refresh the tree.

```bash
cmux browser --surface $B click  e3
cmux browser --surface $B click  --selector "button[type=submit]"
cmux browser --surface $B dblclick "#row-42"
cmux browser --surface $B hover  ".menu"
cmux browser --surface $B focus  "input[name=email]"
cmux browser --surface $B check  "input[type=checkbox]"
cmux browser --surface $B uncheck "input[type=checkbox]"
cmux browser --surface $B scroll-into-view ".footer"
cmux browser --surface $B scroll --selector ".list" --dy 400
```

## Type / fill / press

```bash
cmux browser --surface $B type  --selector "input[name=email]" --text user@example.com
cmux browser --surface $B fill  --selector "textarea"          --text "long content"
cmux browser --surface $B fill  --selector "input[name=q]"     --text ""        # clear

cmux browser --surface $B press   --key Enter
cmux browser --surface $B press   --key "Control+Shift+P"
cmux browser --surface $B keydown --key Shift
cmux browser --surface $B keyup   --key Shift
```

`type` simulates real keypresses (fires `keydown`/`keypress`/`input`); `fill` sets value directly — faster but skips input handlers. Use `fill` for plain inputs, `type` when JS validation depends on key events.

## Wait

The single most important command. Always wait for the expected state instead of `sleep`-ing.

```bash
cmux browser --surface $B wait --selector ".result"   --timeout 10
cmux browser --surface $B wait --text "Welcome back"  --timeout 10
cmux browser --surface $B wait --url-contains "/dashboard"
cmux browser --surface $B wait --load-state complete
cmux browser --surface $B wait --load-state interactive
cmux browser --surface $B wait --function "() => document.readyState === 'complete'"
```

Timeouts: `--timeout S` (seconds) or `--timeout-ms MS`. Default times out after ~30 s.

## Find elements

When the snapshot is too big, use `find` to locate an element by semantic attribute:

```bash
cmux browser --surface $B find role     button --name Submit --exact
cmux browser --surface $B find text     "Click here" --exact
cmux browser --surface $B find label    "Email"
cmux browser --surface $B find placeholder "Enter your name"
cmux browser --surface $B find alt      "Company logo"
cmux browser --surface $B find title    "Tooltip text"
cmux browser --surface $B find testid   login-button
cmux browser --surface $B find first    ".item"
cmux browser --surface $B find last     ".item"
cmux browser --surface $B find nth      ".item" --index 2
```

`find` returns a ref usable as the positional arg in subsequent `click`/`fill`/etc.

## Extract data

```bash
cmux browser --surface $B get url
cmux browser --surface $B get title
cmux browser --surface $B get text  --selector ".user-name"
cmux browser --surface $B get html  --selector "#content"
cmux browser --surface $B get value --selector "input[name=email]"
cmux browser --surface $B get attr  --selector "img.logo" --attr src
cmux browser --surface $B get count --selector ".item"
cmux browser --surface $B get box   --selector ".panel"          # bounding box
cmux browser --surface $B get styles --selector ".btn" --property color
```

Predicate checks:

```bash
cmux browser --surface $B is visible --selector ".modal"
cmux browser --surface $B is enabled --selector "button.submit"
cmux browser --surface $B is checked --selector "input[type=checkbox]"
```

JS eval:

```bash
cmux browser --surface $B eval "document.title"
cmux browser --surface $B eval "return window.innerWidth"
cmux browser --surface $B eval --script ./scripts/probe.js
```

## Screenshots

```bash
cmux browser --surface $B screenshot --out /tmp/dashboard.png
cmux browser --surface $B screenshot --json              # base64 in JSON
```

Useful when you need to hand a real image to a vision model rather than text.

## Cookies, storage, persistent state

```bash
cmux browser --surface $B cookies get
cmux browser --surface $B cookies set name=session value=abc123 domain=example.com
cmux browser --surface $B cookies clear

cmux browser --surface $B storage local  get  myKey
cmux browser --surface $B storage local  set  myKey "myValue"
cmux browser --surface $B storage local  clear
cmux browser --surface $B storage session get sid

cmux browser --surface $B state save ~/.cache/cmux/example.state.json   # cookies + storage
cmux browser --surface $B state load ~/.cache/cmux/example.state.json   # restore (skip login)
```

`state save`/`load` is the right way to reuse a logged-in session across runs without rerunning the login flow.

## Tabs inside a browser surface

A browser surface can hold multiple in-page tabs:

```bash
cmux browser --surface $B tab new https://example.com
cmux browser --surface $B tab list
cmux browser --surface $B tab switch 2
cmux browser --surface $B tab close 1
```

## Console + JS errors

```bash
cmux browser --surface $B console list                # all messages since open
cmux browser --surface $B console clear
cmux browser --surface $B errors list                 # uncaught JS errors only
cmux browser --surface $B errors clear
```

Polling `errors list` after a click is a good way to catch broken handlers.

## Dialogs, frames, scripts, styles

```bash
cmux browser --surface $B dialog accept                 # auto-accept next dialog
cmux browser --surface $B dialog accept "prompt-text"
cmux browser --surface $B dialog dismiss

cmux browser --surface $B frame "iframe.embed"          # switch into iframe
cmux browser --surface $B frame main                    # return to top frame

cmux browser --surface $B addinitscript --script ./inject.js   # runs on every page load
cmux browser --surface $B addscript     --script ./oneoff.js   # runs once on current page
cmux browser --surface $B addstyle "body { background: #000 }"
```

`highlight` flashes an element for debugging:

```bash
cmux browser --surface $B highlight --selector ".target"
```

## Downloads

```bash
cmux browser --surface $B download wait --path ~/Downloads --timeout-ms 30000
```

Click whatever triggers the download just before this, then `wait` blocks until the file lands.

## WKWebView limits (will return `not_supported`)

cmux's browser pane is WKWebView, not Chromium. These Playwright concepts simply don't exist here:

- viewport.set (no programmatic resize)
- geolocation.set
- offline.set
- trace start/stop
- network.route / network.unroute / network.requests (no request interception)
- screencast start/stop
- low-level `input_mouse` / `input_keyboard` / `input_touch` — use high-level `click`/`type`/`press`

If you need any of those, run a real Playwright/Chromium in a terminal pane and drive it from there — but you lose the integrated snapshot/refs model.

## Login automation template

```bash
B=$(cmux browser open https://app.example.com/login --json | jq -r .surface_ref)

cmux browser --surface $B wait --selector "input[name=email]" --timeout 15
cmux browser --surface $B fill --selector "input[name=email]"    --text "$USER"
cmux browser --surface $B fill --selector "input[name=password]" --text "$PASS"
cmux browser --surface $B click --selector "button[type=submit]"

cmux browser --surface $B wait --url-contains "/dashboard" --timeout 15
cmux browser --surface $B state save ~/.cache/cmux/app.state.json
cmux browser --surface $B snapshot --interactive --compact
```

Next run, skip the login form entirely:

```bash
B=$(cmux browser open https://app.example.com --json | jq -r .surface_ref)
cmux browser --surface $B state load ~/.cache/cmux/app.state.json
cmux browser --surface $B reload --snapshot-after
```
