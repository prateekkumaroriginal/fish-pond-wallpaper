# Fish Pond Wallpaper

A GNOME Shell extension that makes a live koi pond your desktop wallpaper. It's the
[spring garden pond](https://notes.prateekkumar.site/fable-pond-1) from my notes, running as the
desktop itself: five fish and a shoal of fry, water lilies, drifting petals and a dragonfly.

- Hover over the desktop to stir the water and click to drop food; hold the button to keep
  sprinkling. Rest the pointer on the water and the nearest fish come over to look.
- Drag a lily pad to move it, or click one to rock it. Click a fish three times quickly to scare it
  away. Dragging across open water leaves a wake without dropping food.
- A middle click drops a pebble.
- The pond's taskbar takes the dock's place: a pill floating at the bottom of the screen with
  your pinned and running apps and the fish button. Click an app to start it or bring it
  forward, click it again to minimize it, middle-click for a new window, right-click for its menu.
  Drag an app sideways to move it: pinned apps among the pinned, running ones among the rest.
  A button lights up under the pointer. An open app has a dot under it; for the app in front the
  dot is drawn out into a line and light comes up from the foot of its button.
  Right-click an app for its menu, which looks like a small Pond window: the app's open windows,
  **New Window** and whatever else the app offers, pin or unpin, and **Quit**.
  While the taskbar is on, the Ubuntu dock is switched off and the overview's own dash is hidden.
- The taskbar stays in view over bare desktop and in the overview. Where a window reaches into its
  place it slides away; rest the pointer on the bottom edge of the screen to bring it back. It
  also comes up while the Alt+Tab or Super+Tab switcher is showing.
- The launch leap: when Super and a number starts a pinned app, that app's icon says the keys were
  taken. Its button hops on the taskbar, or, while the taskbar is hidden, the icon alone leaps
  out of the bottom of the screen and falls back in with a splash.
- The fish button opens the Pond window: appetite and pellets eaten, a time-of-day slider, **Follow
  my clock**, **Timelapse**, **Rain**, **Sound** and **Feed koi**. It shows above whatever apps are
  open.
- Desktop icons keep working. The pond sits underneath them and the extension forwards the pointer,
  so you get both. A drag across the water is the pond's, so the selection rectangle that the
  desktop icons draw for it can be switched off in the settings. Icons the drag crosses are still
  selected.
- The desktop's right-click menus, on bare desktop and on an icon, take the pond's look too. The
  settings can switch that off.
- **Pond icons**, off until you switch them on in the settings, change app icons across the system
  the way an icon pack does on a phone: on the taskbar, on the desktop and in the app grid, apps
  become pale mint shapes with their detail cut out, and so do Home and Trash. Apps without a
  hand-drawn icon keep their own picture, turned into the pond's greens. Folders and files keep
  their usual icons, so Files looks as it always did.
- The pond pauses while the desktop can't be seen: a maximized or fullscreen window, the Activities
  overview, or the lock screen.
- It runs at 30 fps on battery and 60 fps on mains power, unless the settings say otherwise.
- A **Fish Pond Wallpaper** toggle in Quick Settings turns it on and off. It starts at login. The toggle's menu
  has **Follow the time of day**, **Rain** and **Sound**, the same settings as the Pond window, kept
  across restarts. It also has **Pond taskbar instead of the dock**: switch that off and the taskbar
  goes and the dock comes back.

## Settings

The settings window opens from **Pond settings** in the Quick Settings toggle's menu, with a
right-click on the taskbar's fish button, from the Extensions app, or with
`gnome-extensions prefs koi-pond@prateekkumaroriginal.github.io`. Changes show straight away.

- **Pond**: the pond on or off; the light (one time of day, your clock, or a timelapse) and the
  time of day to hold; rain; sound and its volume; whether the desktop icons' selection
  rectangle shows while you drag across the desktop; and the pond's icons for the whole system.
- **Menus**: how solid the menus are, from 20% to 100%, shown as you change it on a sample menu over
  a piece of the pond; and whether the desktop's right-click menus take the pond's look.
- **Power**: whether the pond runs on battery and when plugged in, each with its own frame rate
  (60, 30 or 15), and whether it runs in each of the system's power modes (Power Saver, Balanced,
  Performance). The pond runs only while the power source and the power mode both allow it. The rest
  of the time it is stopped and the normal wallpaper shows; the Quick Settings toggle says why.
- **Taskbar**: the pond's taskbar on or off, and when it hides: under windows, always (until the
  pointer rests on the bottom edge), or never (windows then keep clear of it); whether its apps
  can be dragged into another order; whether it shows while switching windows; and the launch
  leap, an app's icon showing when a shortcut starts it.

Built for GNOME 46 on Wayland (Ubuntu 24.04).

## Install

```sh
make install
```

Then log out and back in. GNOME on Wayland only picks up a new extension at login. If it isn't
enabled after that, run `gnome-extensions enable koi-pond@prateekkumaroriginal.github.io`.

## How it works

- `extension/renderer/renderer.js` is a small GJS app: a borderless GTK 4 window with a WebKitGTK
  view showing `pond.html`. The page renders the water with WebGL2.
- `extension/extension.js` starts the renderer through `Meta.WaylandClient`, which lets it pick out
  the renderer's window and make it a desktop window. That puts it below every app window and below
  the desktop icons. It also shows the window on every workspace and keeps it out of the dock,
  Alt+Tab and the overview. The window goes fullscreen to cover the panel and dock areas; as a
  desktop window that doesn't hide the top bar or dock.
- The desktop icons window takes the real clicks, so the extension polls the pointer, checks that
  it's over bare desktop, and sends it to the renderer on stdin as JSON lines. Pause state goes the
  same way.
- `extension/taskbar.js` draws the taskbar with the shell's own widgets, styled in
  `extension/stylesheet.css` after the taskbar on the pond's web page. It watches for windows that
  reach into its place, for the pointer resting on the bottom edge of the screen and for the
  shell's window switcher. The shell's shortcuts for the pinned apps (Super and 1 to 9) run through
  it while it is on, doing what the shell does and showing the app's icon as well; the launch
  leap it shows with the bar out of view is `extension/leap.js`.
- The Pond window is part of the page, but no real mouse event ever reaches it, so
  `scripts/bridge.js` stands in: it finds what is under the forwarded pointer, marks it hovered,
  clicks buttons and drags the slider. The page tells the extension where the window is, and the
  extension shows a clone of that piece of the wallpaper above the apps, with rounded corners, and
  forwards the pointer over it too. The pond keeps drawing while the window is open.
- The renderer reads UPower's `OnBattery` itself and caps the frame rate. It also reads and writes
  the extension's settings for the sky, the rain and the sound. The page reaches it through a
  WebKit script message.
- The desktop icons window still gets every drag, so its selection rectangle is taken out of its
  picture by a shader for as long as a drag that began on the desktop lasts, when the settings say
  to hide it.
- The menu of an app on the taskbar is the extension's own (`extension/appmenu.js`). The desktop's
  right-click menus belong to the desktop icons app, Desktop Icons NG, which draws them with GTK 3
  and marks them with a style class of their own. `extension/desktop-menu.css` restyles just those
  menus. For GTK to read it, the extension adds two lines to `~/.config/gtk-3.0/gtk.css` that import
  it, and restarts the desktop icons app, which reads that file only as it starts. The lines come
  out again when the setting or the extension is switched off. GTK also draws a grey frame around
  each menu that a stylesheet cannot reach, so the shell cuts those menus to their rounded shape
  with a shader and gives them a shadow (`extension/deskmenu.js`). The stylesheet gives the menus
  only the faintest background the settings allow, and the same shader lays the rest under them, so
  the opacity changes without the desktop icons app being restarted.
- The pond's icons are an icon theme, `KoiPond`, which `extension/icons.js` sets up in
  `~/.local/share/icons` and switches the desktop to. It inherits the icon theme that was in use,
  which comes back when the setting or the extension is switched off; the folder is removed then.
  The hand-drawn icons are in `extension/pond-icons`, written by `scripts/build-icons.py`
  (`make pond-icons`): add a glyph and the names it goes by there. For every other installed app
  `extension/tint-icons.js`, run as a program of its own, makes a tinted copy of the app's picture.
  An icon theme only stands in for icons asked for by name. Where an app points at a picture file,
  the taskbar, which the extension draws itself, still shows the pond's version. Where a launcher
  on the desktop does, the extension gives it the pond's version as its custom icon
  (`metadata::custom-icon`), which the desktop icons app shows, and takes that off again when the
  icons are switched off. Such an app keeps its own picture in the app grid.
- `extension/prefs.js` is the settings window. `extension/power.js` reads the power source from
  UPower and the power mode from power-profiles-daemon for both the window and the extension, which
  stops the renderer while the settings don't allow the pond to run.
- WebKit's bubblewrap sandbox can't start on Ubuntu 24.04 without an AppArmor profile, so the
  renderer runs without it. The page is a single local file with no network requests, and
  navigation away from it is blocked.

## macOS

`macos/` holds a port of the pond to macOS 13 and later: a menu bar app, **Fish Pond Wallpaper**, that puts the
same page (`extension/renderer/pond.html`) on the desktop of every display, above the desktop picture
and below the Finder's desktop icons.

- The water works as it does on GNOME: hover to stir it and bring the fish over, click to drop food
  (hold to keep sprinkling), drag lily pads, middle-click for a pebble, three quick clicks to scare a
  fish. A press that starts on an app window never reaches the pond.
- The fish in the menu bar stands in for both the Quick Settings toggle and the Pond window: the pond
  on or off, how hungry the fish are and how many pellets they've eaten, **Feed Koi**, a time-of-day
  slider, **Follow My Clock**, **Timelapse**, **Rain**, **Sound** and its volume.
- **Pond Settings…** has the rest: every display or just the main one, opening at login, and the
  power settings: whether it runs on battery, when plugged in and in Low Power Mode, and the frame
  rate on battery and on mains (60, 30 or 15; 30 and 60 by default).
- It pauses while its display is asleep or locked, or while another user is switched in, and, unless
  **Pause while windows hide the pond** is switched off in the settings, while a full-screen app or
  one window covering the whole display, menu bar and Dock included, hides it.
- The pond's taskbar takes the Dock's place: a pill at the bottom of the main display with your
  pinned and running apps (pinned ones start as the Dock's) and the fish button, which opens the
  pond's menu (a right click opens the settings). Click an app to open it or bring it forward,
  click it again to hide it, middle-click for a new window, right-click for its menu: its windows,
  **New Window**, **Hide**, pin or unpin, and **Quit**. Drag an app sideways to move it. An open app
  has a dot under it, drawn out into a line, with light from the foot of its button, for the app in
  front. Where a window reaches into its place it slides away; rest the pointer on the bottom edge
  of the screen to bring it back; it also comes up while the ⌘Tab switcher is showing. Control and 1 to 9 open the pinned apps, and the app's icon hops
  on the bar, or leaps out of the foot of the screen while the bar is hidden.
- While the taskbar is on, the Dock moves to the left edge, hides, and waits and slides so slowly
  that it stays away; a delay alone isn't enough, since a firm push against the edge skips it. Switching the taskbar off, from the menu or the settings, or quitting the app puts the
  Dock's own settings back. Window lists and New Window use the Accessibility API, which macOS asks
  you to allow once (Privacy & Security › Accessibility).
- The desktop's menus and the pond icons are GNOME's own and aren't part of the port.

On macOS 14 and later, a click on the desktop also slides every window away. To keep them in place,
set **System Settings › Desktop & Dock › Click wallpaper to reveal desktop** to **Only in Stage
Manager**.

```sh
make mac           # builds dist/Fish Pond Wallpaper.app (needs the Xcode command line tools)
make mac-test      # opens the page in a small window and reports once the water has drawn
make mac-install   # copies it to /Applications and starts it
```

macOS keeps apps off the lock screen, so the pond reaches it as a screen saver: **Fish Pond Wallpaper.saver**
shows the moving pond full screen while the Mac is idle, and over the lock screen if the password is
asked for after the screen saver starts. Any key or mouse movement ends a screen saver, so it can't be
fed; its light follows the clock. Build and install it, then pick **Fish Pond Wallpaper** in System Settings ›
Screen Saver:

```sh
make saver-install   # builds dist/Fish Pond Wallpaper.saver and copies it to ~/Library/Screen Savers
```

How it works: `macos/Sources/PondWindow.swift` shows the page in a `WKWebView`, in a borderless window
at the desktop window level that takes no mouse events. `Pointer.swift` polls the pointer, checks
the window list to see that it is over bare desktop, and forwards it through the same bridge
(`scripts/bridge.js`) the GNOME renderer uses. Polling needs none of the privacy permissions an event
tap would. `Pond.swift` keeps a pond on each display and pauses them, `Power.swift` reads the power
source and Low Power Mode, and `Settings.swift` keeps the extension's settings, under the same names,
in the app's user defaults. Set `KOI_POND_DEBUG=1` to log each pond's state every few seconds.

## Updating the pond

The wallpaper and screen saver both use the checked-in page. This branch adds fish lighting,
fin motion, tail wakes, stone textures and reflected branches directly to that page. Normal builds
keep these changes. Regenerating the page from the external notes repo replaces them, so merge
these renderer changes back in when updating from upstream.

`pond.html` is built from the pond's sources in the `fable-pond` folder of the
[notes repo](https://github.com/prateekkumaroriginal/notes). The build takes the pond's own parts
(simulation, shaders, rendering, sound, pointer handling, frame loop, windows) and adds
`scripts/bridge.js`, through which the renderer drives the page. The same step cuts the fish button's glyph, and the Quick Settings icon made from it (`scripts/outline.py`), out of the
page's icon sheet into `extension/icons`.

```sh
make page NOTES=../notes
```

## Wallpaper lab scenes (macOS)

`macos/reef.html`, `wood.html`, `tunnel.html`, `volcano.html`, `planet.html`, `rain.html`, `lake.html`,
`dragon.html` and `pipe.html` are scenes from the
[wallpaper lab](https://notes.prateekkumar.site/interactive-wallpapers), built from `wallpaper-lab` in the
notes repo plus `scripts/lab-host.js`, which runs one lab scene full screen and answers the app's bridge.
They follow the light settings and have sound.

- **Coral Reef**: plants bend and fish part around the pointer. Pressing raises corals on the reef, brings a
  young jellyfish in open water, or picks an animal up to carry it.
- **Lantern Wood**: the pointer carries a paper lantern through an old forest.
- **Wind Tunnel**: lines of smoke show how air flows around a model.
- **Volcano**: an eruption above a bay with a small town.
- **Pocket Planet**: a tiny planet to turn, with towns, trains, ships and weather.
- **Rain Window**: a cat on a warm windowsill above a wet street. The pointer wipes the fogged glass, and the
  cat, candle, mug, plant, lights and window answer a click.
- **Mountain Lake**: deer graze and drink, big cats come to hunt, and snow slides off the slopes.
- **Smoke Dragon**: a dragon made of smoke follows the pointer over a temple courtyard.
- **Pipe Dreams**: pipe smoke in a sailor's study turns into ships, whales and castles.

```sh
make lab NOTES=../notes
```

## Debugging

Set `KOI_POND_DEBUG=1` in the shell's environment and the renderer logs the page's console and pond
state to the journal: `journalctl --user -f | grep 'Fish Pond Wallpaper'`.

## Testing without logging out

`scripts/headless-shell.sh /tmp/koi-test` starts a separate headless GNOME Shell with the extension
installed, and the script's header shows how to drive it and take screenshots over D-Bus.
