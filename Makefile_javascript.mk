# Copyright 2026 Cloudfra
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# The name this file was included as, captured before the include below pushes
# another makefile onto MAKEFILE_LIST. The double-read guard uses it.
JAVASCRIPT_MK := $(lastword $(MAKEFILE_LIST))

include Makefile_core.mk

# JavaScript tests, benchmarks and the headless browsers they can run in.
#
# Node.js and npm are expected to be installed, like the Go toolchain is;
# everything else is fetched into the toolchain cache (see TOOLCHAIN_CACHE in
# Makefile_core.mk) under a directory keyed by host and Playwright version,
# like every other pinned tool. Nothing is installed beside the sources: no
# package.json or node_modules in the project tree, so a template sync of
# this file can never leave a stale lockfile behind.
#
# Makefile_build.mk includes this file, so a project does not need to. A
# project that included it its own way before the template did can leave the
# include line in place: the guards below keep the second read quiet and keep
# these rules from becoming the default goal, but the line is still worth
# deleting.
#
# Everything here is inert while JAVASCRIPT_DIR is empty, which is the
# template default: no JavaScript targets run, and `make test` stays exactly
# the Go and Terraform suites it is without this file. A project turns it on
# by setting, in its own Makefile (which sync-template.sh preserves):
#
#   JAVASCRIPT_DIR     the directory holding the JavaScript. The layout the
#                      targets expect is */test/*.test.js for tests that run
#                      on Node alone, */browser/*.browser.js for tests that
#                      drive a real browser, and bench.js, browserbench.js
#                      and browse.js at its top; all five names are
#                      variables below.
#   JAVASCRIPT_SERVER  a binary to build and start for the browser targets,
#                      relative to the repository root. Leave it empty when
#                      the pages come from somewhere else.
#
# Scripts read the server path from the JAVASCRIPT_SERVER environment
# variable, and anything a project wants to pass of its own goes in
# JAVASCRIPT_EXTRA_ENV, so nothing project-specific belongs in this file.
#
# Setting JAVASCRIPT_DIR also makes test-js a prerequisite of test, so it runs
# as part of `make test`. test-browser is deliberately not: it downloads
# browsers, which `make test` shouldn't need.
#
# This file is template-managed: a template sync replaces it wholesale, so
# project settings belong in the Makefile, not here. PLAYWRIGHT_VERSION is a
# pin like the toolchain pins, bumped by scripts/template-go/update-project.sh
# along with the rest; `make tools-js` (the JavaScript equivalent of
# `make tools`) installs what a bumped pin names.

# A project that includes this file itself -- as the projects that had their
# own copies before the template did still do -- now gets it read twice: once
# from its Makefile and once from Makefile_build.mk. Make would warn about
# every recipe in here being defined twice, so the second read defines nothing.
ifeq ($(words $(filter $(JAVASCRIPT_MK),$(MAKEFILE_LIST))),1)

# What is run within JAVASCRIPT_DIR. Node globs the patterns it is given, so
# these are relative to JAVASCRIPT_DIR, not the repository root.
#
# JAVASCRIPT_DIR and JAVASCRIPT_SERVER are not assigned here at all, and
# everything else is assigned with ?=: a project sets these in its own
# Makefile, which includes this one, so a plain assignment here would
# overwrite whatever the project just set above it.
JAVASCRIPT_TEST ?= */test/*.test.js
JAVASCRIPT_BROWSER_TEST ?= */browser/*.browser.js
JAVASCRIPT_BENCH ?= bench.js
JAVASCRIPT_BROWSER_BENCH ?= browserbench.js
JAVASCRIPT_BROWSE ?= browse.js

# Arguments passed to the benchmark scripts; a project's own knobs go here.
JAVASCRIPT_BENCH_ARGS ?=
# Anything else the scripts read from the environment, as VAR=value pairs.
JAVASCRIPT_EXTRA_ENV ?=

NODE ?= node
NPM ?= npm

# https://github.com/microsoft/playwright/releases
# Assigned with ?= like every other knob here, so a project can hold its own
# Playwright release; update-project.sh rewrites the value of a ?= pin without
# changing the operator.
PLAYWRIGHT_VERSION ?= 1.64.1

# The browsers to install and test in: chromium, firefox and/or webkit.
# Chromium and Firefox run on a plain Linux install. WebKit needs system
# libraries that only root can add ("playwright install-deps webkit"), so
# it's left out unless asked for: make test-browser HEADLESS_BROWSERS=webkit
HEADLESS_BROWSERS ?= chromium firefox
# The one a benchmark or a look at a page uses.
BROWSER ?= $(firstword $(HEADLESS_BROWSERS))

# Playwright and its browsers go in the toolchain cache, in a directory keyed
# by host and version like every other pinned tool (see tool_dir in
# Makefile_core.mk), so a runner installs a Playwright release once and
# `make clean-cache` empties it along with the rest. These paths stay absolute:
# TOOLCHAIN_CACHE can point outside the repository, and CI does point there.
PLAYWRIGHT_DIR = $(call tool_dir,playwright,$(PLAYWRIGHT_VERSION))
NODE_TOOLCHAIN_DIR = $(PLAYWRIGHT_DIR)/node
BROWSERS_DIR = $(PLAYWRIGHT_DIR)/browsers

PLAYWRIGHT = $(NODE_TOOLCHAIN_DIR)/node_modules/playwright/package.json
BROWSER_TOOLCHAIN = $(foreach browser,$(HEADLESS_BROWSERS),$(BROWSERS_DIR)/$(browser).installed)
JAVASCRIPT_TOOLCHAIN = $(PLAYWRIGHT) $(BROWSER_TOOLCHAIN)

# Lets a script require('playwright') from the toolchain and find the
# browsers there, and tells it which server to start.
JAVASCRIPT_ENV = NODE_PATH="$(NODE_TOOLCHAIN_DIR)/node_modules" PLAYWRIGHT_BROWSERS_PATH="$(BROWSERS_DIR)" $(JAVASCRIPT_EXTRA_ENV) $(if $(JAVASCRIPT_SERVER),JAVASCRIPT_SERVER="$(REPOSITORY_ROOT)/$(JAVASCRIPT_SERVER)",)

ifeq ($(strip $(JAVASCRIPT_DIR)),)

# Not configured. The targets are still defined so that `make test-js` says
# what to set rather than "No rule to make target".
javascript-not-configured:
	@echo "No JavaScript configured: set JAVASCRIPT_DIR in the Makefile,"
	@echo "and JAVASCRIPT_SERVER for the browser targets, to enable them."

test-js benchmark-js test-browser benchmark-browser browse tools-js browsers javascript-server: javascript-not-configured

else

# Adding the prerequisite rather than appending to TEST_TARGETS: this file is
# read before Makefile_build.mk defines that list, and a project that includes
# it itself (as the projects that had this file before the template did) puts
# it first. Prerequisites of `test` accumulate in either order.
test: test-js

# npm installs into a scratch directory that is renamed into place, so a job
# sharing the cache never sees a partial node_modules (the pattern the tool
# installs in Makefile_core.mk and Makefile_toolchain.mk use). Playwright
# locks the browsers directory while it installs, so the browser rules need no
# such guard.
$(PLAYWRIGHT):
	tmp="$(NODE_TOOLCHAIN_DIR).$$$$.d" && rm -rf "$$tmp" && mkdir -p "$$tmp" && \
	$(NPM) install --prefix "$$tmp" --no-save --no-audit --no-fund playwright@$(PLAYWRIGHT_VERSION) && \
	{ [ -d "$(NODE_TOOLCHAIN_DIR)" ] || mv "$$tmp" "$(NODE_TOOLCHAIN_DIR)"; }; \
	status=$$?; rm -rf "$$tmp"; exit $$status
	touch "$@"

# Headless Chromium is its own, smaller download.
$(BROWSERS_DIR)/%.installed: $(PLAYWRIGHT)
	mkdir -p "$(dir $@)"
	PLAYWRIGHT_BROWSERS_PATH="$(BROWSERS_DIR)" "$(NODE_TOOLCHAIN_DIR)/node_modules/.bin/playwright$(EXE)" install $(patsubst chromium,chromium-headless-shell,$*)
	touch "$@"

tools-js: $(JAVASCRIPT_TOOLCHAIN)
browsers: $(BROWSER_TOOLCHAIN)

test-js:
	cd "$(REPOSITORY_ROOT)/$(JAVASCRIPT_DIR)" && $(NODE) --test "$(JAVASCRIPT_TEST)"

benchmark-js:
	cd "$(REPOSITORY_ROOT)/$(JAVASCRIPT_DIR)" && $(JAVASCRIPT_EXTRA_ENV) $(NODE) "$(JAVASCRIPT_BENCH)" $(JAVASCRIPT_BENCH_ARGS)

# The server the browser looks at, built again each time: its rule has no
# sources to tell it the embedded templates changed, and go build does
# nothing when they haven't.
ifneq ($(strip $(JAVASCRIPT_SERVER)),)
javascript-server:
	rm -f "$(REPOSITORY_ROOT)/$(JAVASCRIPT_SERVER)"
	$(MAKE) $(JAVASCRIPT_SERVER)
else
javascript-server:
endif

# The pages in each of HEADLESS_BROWSERS, served by JAVASCRIPT_SERVER. It
# isn't one of the TEST_TARGETS: it downloads browsers, which `make test`
# shouldn't need.
test-browser: $(JAVASCRIPT_TOOLCHAIN) javascript-server
	cd "$(REPOSITORY_ROOT)/$(JAVASCRIPT_DIR)" && for browser in $(HEADLESS_BROWSERS); do \
		echo "== $$browser"; \
		$(JAVASCRIPT_ENV) BROWSER=$$browser $(NODE) --test --test-concurrency=1 "$(JAVASCRIPT_BROWSER_TEST)" || exit 1; \
	done

# Page timings in BROWSER:
#   make benchmark-browser [BROWSER=firefox] [JAVASCRIPT_BENCH_ARGS=...]
benchmark-browser: $(JAVASCRIPT_TOOLCHAIN) javascript-server
	cd "$(REPOSITORY_ROOT)/$(JAVASCRIPT_DIR)" && $(JAVASCRIPT_ENV) BROWSER=$(BROWSER) $(NODE) "$(JAVASCRIPT_BROWSER_BENCH)" $(JAVASCRIPT_BENCH_ARGS)

# A look at a page in BROWSER: what it logged, what failed to load, how
# long it took and a screenshot. TARGET is a URL, or a directory to serve
# with JAVASCRIPT_SERVER and open.
#   make browse TARGET=~/Pictures [SCREENSHOT=build/page.png] [BROWSER=firefox]
browse: $(JAVASCRIPT_TOOLCHAIN) javascript-server
	$(JAVASCRIPT_ENV) BROWSER=$(BROWSER) $(NODE) "$(REPOSITORY_ROOT)/$(JAVASCRIPT_DIR)/$(JAVASCRIPT_BROWSE)" "$(TARGET)" "$(or $(SCREENSHOT),$(BUILD_DIR)/browse.png)"

endif

# The other half of the guard above: read from a project Makefile, this file is
# read before Makefile_build.mk appears in the makefile list at all, so these
# rules are the first ones make sees and a bare `make` would build the
# JavaScript toolchain instead of the project. Clearing the default goal here
# hands it to the first target of whatever is read next, which is what a bare
# `make` built before this file was included from either place.
ifeq ($(filter Makefile_build.mk,$(MAKEFILE_LIST)),)
.DEFAULT_GOAL :=
endif

endif

.PHONY: tools-js browsers javascript-server test-js benchmark-js test-browser benchmark-browser browse javascript-not-configured
