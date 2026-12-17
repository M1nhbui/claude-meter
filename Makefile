# Claude Meter. Run "make" to list the commands.

APP := ClaudeMeter.app
INSTALL_FOLDER := /Applications
PYTHON := /usr/bin/python3
# Extra options for the settings installer and uninstaller, such as
# --settings PATH.
SETTINGS_OPTIONS :=

.PHONY: help setup build test run install uninstall

help:
	@echo "make setup      Install the app, then ask before connecting Claude Code"
	@echo "make run        Build the app and open it"
	@echo "make install    Build it and put it in $(INSTALL_FOLDER)"
	@echo "make uninstall  Remove the app, then ask before changing settings"
	@echo "make build      Build only"
	@echo "make test       Run all tests"

setup: install
	$(PYTHON) -B installer/install.py --ask $(SETTINGS_OPTIONS)

build:
	./app/build_app.sh

test:
	$(PYTHON) -B -m unittest discover -s tests
	swift run --package-path app MeterChecks

run: build
	./app/quit_app.sh
	open "build/$(APP)"

install: build
	./app/quit_app.sh
	rm -rf "$(INSTALL_FOLDER)/$(APP)"
	ditto "build/$(APP)" "$(INSTALL_FOLDER)/$(APP)"
	open "$(INSTALL_FOLDER)/$(APP)"

uninstall:
	./app/quit_app.sh
	-test ! -x "$(INSTALL_FOLDER)/$(APP)/Contents/MacOS/ClaudeMeter" || \
		"$(INSTALL_FOLDER)/$(APP)/Contents/MacOS/ClaudeMeter" --remove-login-item
	rm -rf "$(INSTALL_FOLDER)/$(APP)"
	$(PYTHON) -B installer/uninstall.py --ask $(SETTINGS_OPTIONS)
