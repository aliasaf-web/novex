# Novex - development helpers.
#
#   make test        run the test suite
#   make lint        shell syntax and shellcheck
#   make dry-run     show what the installer would do
#   make try         install into /tmp/novex-try without packages
#   make wallpaper   regenerate the wallpaper
#   make deb         build dist/novex_<version>_all.deb

PREFIX ?= /tmp/novex-try

.PHONY: test lint dry-run try deb wallpaper clean

test:
	./tests/run-tests.sh

lint:
	@for script in install.sh uninstall.sh bootstrap.sh bin/novex-* tests/run-tests.sh; do \
		sh -n "$$script" || exit 1; \
	done
	@if command -v shellcheck >/dev/null 2>&1; then \
		shellcheck -S warning install.sh uninstall.sh bootstrap.sh bin/novex-* tests/run-tests.sh; \
	else \
		echo "shellcheck not installed, skipping"; \
	fi

dry-run:
	./install.sh --dry-run

try:
	./install.sh --prefix $(PREFIX) --no-packages --no-verify
	$(PREFIX)/.local/share/novex/uninstall.sh --prefix $(PREFIX) --purge

deb:
	./packaging/build-deb.sh

wallpaper:
	python3 assets/generate-wallpaper.py assets/wallpaper.png

clean:
	rm -rf /tmp/novex-try dist
