# dco-signoff — certify a reviewed pull request's commits with your DCO sign-off.
#
#   make                       this list
#   make signoff PR=<n> [REPO=<owner>/<repo>]   sign off PR <n> (default: this repository)
#   make test                  the offline tests, then shellcheck
#   make install               link dco-signoff into $(PREFIX)
#   make uninstall             remove that link

SHELL  := /bin/bash
PREFIX ?= $(HOME)/.local/bin
BIN    := $(PREFIX)/dco-signoff

.PHONY: help signoff test install uninstall
.DEFAULT_GOAL := help

help:
	@sed -n '3,7s/^#   //p' Makefile

signoff:
	@test -n "$(PR)" || { echo "usage: make signoff PR=<number> [REPO=<owner>/<repo>]"; exit 1; }
	@./dco-signoff $(PR) $(REPO)

test:
	bash test/test-dco-signoff.sh
	@if command -v shellcheck >/dev/null; then shellcheck -S warning -x dco-signoff test/*.sh && echo "shellcheck clean"; \
	 else echo "shellcheck not installed: sudo apt install shellcheck"; fi

install:
	@mkdir -p $(PREFIX)
	ln -sfn $(CURDIR)/dco-signoff $(BIN)

uninstall:
	rm -f $(BIN)
