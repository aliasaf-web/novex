# Novex desktop - development tasks.
#
#   make test        run the validation suite
#   make check       same, verbose, and with shellcheck when available
#   make install     install for the current user
#   make uninstall   remove the installation
#   make wallpaper   regenerate the default wallpaper
#   make clean       remove generated caches

SHELL := /bin/sh
PYTHON ?= python3

.PHONY: all test check install uninstall wallpaper clean help

all: test

help:
	@sed -n 's/^#   //p' Makefile

test:
	./tests/run-tests.sh

check:
	./tests/run-tests.sh -v

install:
	./install.sh

uninstall:
	./uninstall.sh

wallpaper:
	$(PYTHON) assets/generate-wallpaper.py

clean:
	rm -rf __pycache__ assets/__pycache__ .pytest_cache
