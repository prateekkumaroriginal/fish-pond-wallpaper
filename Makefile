UUID := koi-pond@prateekkumaroriginal.github.io
ZIP := dist/$(UUID).shell-extension.zip
NOTES ?= ../notes

.PHONY: validate page pond-icons pack install mac mac-test mac-install saver saver-install

validate:
	node --check extension/extension.js
	node --check extension/taskbar.js
	node --check extension/power.js
	node --check extension/appmenu.js
	node --check extension/deskmenu.js
	node --check extension/icons.js
	node --check extension/tint-icons.js
	node --check extension/leap.js
	node --check extension/prefs.js
	node --check extension/renderer/renderer.js
	glib-compile-schemas --strict --dry-run extension/schemas

# Rebuild the wallpaper page and the fish button's glyph from the pond sources in the notes repo.
page:
	python3 scripts/build-page.py $(NOTES)/fable-pond extension/renderer/pond.html extension/icons

# Draw the pond's hand-drawn icons, the main part of its icon theme.
pond-icons:
	python3 scripts/build-icons.py extension/pond-icons

pack: validate
	mkdir -p dist
	gnome-extensions pack --force --out-dir=dist --extra-source=icons --extra-source=renderer --extra-source=taskbar.js --extra-source=power.js --extra-source=appmenu.js --extra-source=deskmenu.js --extra-source=desktop-menu.css --extra-source=icons.js --extra-source=tint-icons.js --extra-source=leap.js --extra-source=pond-icons extension
	unzip -t $(ZIP)

install: pack
	gnome-extensions install --force $(ZIP)

# macOS: build Fish Pond Wallpaper.app into dist/, check that the water draws, or copy the app to /Applications.
mac:
	./macos/build.sh

mac-test: mac
	@open -n -W --stdout dist/self-test.log --stderr dist/self-test.log "dist/Fish Pond Wallpaper.app" --args --self-test; \
	cat dist/self-test.log; grep -q '"ready":"true"' dist/self-test.log

mac-install: mac
	rm -rf "/Applications/Fish Pond Wallpaper.app"
	cp -R "dist/Fish Pond Wallpaper.app" /Applications/
	open "/Applications/Fish Pond Wallpaper.app"

# macOS screen saver: build Fish Pond Wallpaper.saver into dist/, or install it for this user.
saver:
	./macos/build-saver.sh

saver-install: saver
	mkdir -p "$(HOME)/Library/Screen Savers"
	cp -R "dist/Fish Pond Wallpaper.saver" "$(HOME)/Library/Screen Savers/"
