# git-dco — certify a reviewed pull request's commits with your DCO sign-off (`git dco`).
#
#   make install     copy git-dco-signoff to $(PREFIX) and set alias.dco in your global git config
#   make check       verify script and alias, then `git-dco-signoff --check`: gh logged in;
#                    in a clone (REPO=<owner>/<repo> names one), its origin and commit signing
#   make uninstall   remove the script, alias.dco and the [dco] section
#   make test        the offline tests, then shellcheck
#   make signoff PR=<n> [REPO=<owner>/<repo>]   sign off PR <n> (default: this repository)
#   make deb         build dist/git-dco_<VERSION>_all.deb with nfpm (packaging/nfpm.yaml)
#
# There is no Ansible role: install copies the script and sets the alias itself.

SHELL  := /bin/bash
PREFIX ?= $(HOME)/.local/bin
BIN    := $(PREFIX)/git-dco-signoff
# The alias keeps $HOME for git's shell to expand, unless PREFIX is somewhere else.
ALIAS  := $(if $(filter $(HOME)/.local/bin,$(PREFIX)),$$HOME/.local/bin/git-dco-signoff,$(BIN))

.PHONY: help install check uninstall test signoff deb
.DEFAULT_GOAL := help

help:
	@sed -n '3,9s/^#   //p' Makefile

install:
	@# mkdir + install, not install -D: macOS's BSD install has no -D
	mkdir -p $(PREFIX)
	install -m 0755 git-dco-signoff $(BIN)
	git config --global alias.dco '!"$(ALIAS)"'
	@echo "installed: git dco (and git dco-signoff when $(PREFIX) is on PATH)"

check:
	@ok=1; \
	cmp -s git-dco-signoff $(BIN) && echo "ok   script installed and current" || { echo "FAIL $(BIN) missing or differs from src (make install)"; ok=0; }; \
	[[ "$$(git config --global --get alias.dco)" == *git-dco-signoff* ]] && echo "ok   alias.dco" || { echo "FAIL alias.dco not set"; ok=0; }; \
	[[ -x $(BIN) ]] && { $(BIN) --check $(REPO) 2>&1 || ok=0; }; \
	(( ok ))

uninstall:
	rm -f $(BIN)
	-git config --global --unset alias.dco
	-git config --global --remove-section dco

test:
	bash test/test-dco-signoff.sh
	@if command -v shellcheck >/dev/null; then shellcheck -S warning -x git-dco-signoff test/*.sh && echo "shellcheck clean"; \
	 else echo "shellcheck not installed: sudo apt install shellcheck"; fi

signoff:
	@test -n "$(PR)" || { echo "usage: make signoff PR=<number> [REPO=<owner>/<repo>]"; exit 1; }
	@./git-dco-signoff $(PR) $(REPO)

deb:
	@command -v nfpm >/dev/null || { echo "nfpm not installed: go install github.com/goreleaser/nfpm/v2/cmd/nfpm@latest"; exit 1; }
	mkdir -p dist
	VERSION=$$(cat VERSION) nfpm package --config packaging/nfpm.yaml --packager deb --target dist/
