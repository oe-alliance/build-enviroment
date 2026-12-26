#!/usr/bin/make -f

# Adjust according to the number CPU cores to use for parallel build.
# Default: Number of processors in /proc/cpuinfo, if present, or 1.
NR_CPU := $(shell [ -f /proc/cpuinfo ] && grep -c '^processor\s*:' /proc/cpuinfo || echo 1)
BB_NUMBER_THREADS ?= $(NR_CPU)
PARALLEL_MAKE ?= -j $(NR_CPU)

XSUM ?= md5sum
DISTRO_TYPE ?= release
DISTRO ?= openatv
ONLINECHECK_URL ?= "https://github.com/"
ONLINECHECK_TIMEOUT ?= 2
DISTRO_VERSIONS_REPO ?= https://github.com/oe-alliance/distro-versions.git
DISTRO_VERSIONS_DIR = $(TOPDIR)/conf/distro-versions

BUILD_DIR = $(CURDIR)/builds/$(DISTRO)/$(DISTRO_TYPE)/$(MACHINE)
TOPDIR = $(BUILD_DIR)
DL_DIR = $(CURDIR)/sources
SSTATE_DIR = $(CURDIR)/builds/$(DISTRO)/sstate-cache
CCACHE_DIR ?= $(CURDIR)/ccache
CCACHE_CONF ?= $(CURDIR)/ccache.conf
TMPDIR = $(TOPDIR)/tmp
DEPDIR = $(TOPDIR)/.deps
MACHINEBUILD := $(MACHINE)
export MACHINEBUILD

METAQT=meta-qt5.15
#ifeq ($(MACHINEBUILD),gbquad4k)
#METAQT=meta-qt5.15
#endif


BBLAYERS ?= \
	$(CURDIR)/meta-local \
	$(CURDIR)/meta-oe-alliance/meta-oe \
	$(CURDIR)/openembedded-core/meta \
	$(CURDIR)/meta-openembedded/meta-oe \
	$(CURDIR)/meta-openembedded/meta-multimedia \
	$(CURDIR)/meta-openembedded/meta-networking \
	$(CURDIR)/meta-openembedded/meta-filesystems \
	$(CURDIR)/meta-openembedded/meta-python \
	$(CURDIR)/meta-openembedded/meta-webserver \
	$(CURDIR)/$(METAQT) \
	$(CURDIR)/meta-oe-alliance/meta-brands/$(BRAND_LAYER) \
	$(addprefix $(CURDIR)/meta-oe-alliance/meta-brands/,$(BRAND_EXTRA_LAYERS)) \

CONFFILES = \
	$(TOPDIR)/env.source \
	$(TOPDIR)/conf/$(DISTRO).conf \
	$(TOPDIR)/conf/bblayers.conf \
	$(TOPDIR)/conf/local.conf \
	$(CCACHE_CONF) \
	$(TOPDIR)/conf/site.conf

CONFDEPS = \
	$(DEPDIR)/.env.source.$(BITBAKE_ENV_HASH) \
	$(DEPDIR)/.$(DISTRO).conf.$($(DISTRO)_CONF_HASH) \
	$(DEPDIR)/.bblayers.conf.$(BBLAYERS_CONF_HASH) \
	$(DEPDIR)/.local.conf.$(LOCAL_CONF_HASH)

GIT ?= git
GIT_REMOTE := $(shell $(GIT) remote)
GIT_USER_NAME := $(shell $(GIT) config user.name)
GIT_USER_EMAIL := $(shell $(GIT) config user.email)

hash = $(shell echo $(1) | $(XSUM) | awk '{print $$1}')

.DEFAULT_GOAL := all
all: init
	@echo
	@echo "Openembedded for the oe-alliance environment has been initialized"
	@echo "properly. Now you can start building your image, by doing either:"
	@echo
	@echo "MACHINE=mutant2400 DISTRO=openatv DISTRO_TYPE=release make image"
	@echo "	or"
	@echo "cd $(BUILD_DIR) ; source env.source ; bitbake oea-image"
	@echo
	@echo "To download all sources for image build:"
	@echo "MACHINE=mutant2400 DISTRO=openatv DISTRO_TYPE=release make download"
	@echo " or"
	@echo "cd $(BUILD_DIR) ; source env.source ; bitbake oea-image --runall=fetch"
	@echo
	@echo "To build image without feed:"
	@echo "MACHINE=mutant2400 DISTRO=openatv DISTRO_TYPE=release make enigma2-image"
	@echo " or"
	@echo "cd $(BUILD_DIR) ; source env.source ; bitbake oea-enigma2-image"
	@echo
	@echo "To build feeds:"
	@echo "MACHINE=mutant2400 DISTRO=openatv DISTRO_TYPE=release make feeds"
	@echo " or"
	@echo "cd $(BUILD_DIR) ; source env.source ; bitbake packagegroup-oea-feed-$(DISTRO)"
	@echo
	@echo "To build minimal images (no distro, no feed):"
	@echo "make shell-image    - bootable Linux with shell only"
	@echo "make server-image   - headless STB with networking"
	@echo "make base-image     - Enigma2 without distro skin"
	@echo

$(BBLAYERS):
	[ -d $@ ] || $(MAKE) $(MFLAGS) update

METADIR = $(CURDIR)/meta-oe-alliance/meta-brands

# Dynamic setupmbuild: resolve MACHINEBUILD -> MACHINE via conf annotations
_FOUND_CONF := $(shell grep -rl "^\# MACHINEBUILDS:.*\b$(MACHINEBUILD)\b" $(METADIR)/*/conf/machine/*.conf 2>/dev/null | head -1)
ifneq ($(_FOUND_CONF),)
  override MACHINE := $(basename $(notdir $(_FOUND_CONF)))
endif

# Resolve brand layer: extract meta-BRAND from the machine config path
BRAND_LAYER := $(shell conf=$$(ls $(METADIR)/*/conf/machine/$(MACHINE).conf 2>/dev/null | head -1); \
	if [ -n "$$conf" ]; then basename $$(dirname $$(dirname $$(dirname "$$conf"))); fi)

# Brand layers a machine shares its recipes with: "# BRANDLAYERS: meta-..." in its config
BRAND_EXTRA_LAYERS := $(shell conf=$$(ls $(METADIR)/*/conf/machine/$(MACHINE).conf 2>/dev/null | head -1); \
	if [ -n "$$conf" ]; then grep "^. BRANDLAYERS:" "$$conf" | cut -d: -f2; fi)

setupmbuild:
	@conf=$$(ls $(METADIR)/*/conf/machine/$(MACHINE).conf 2>/dev/null | head -1); \
	if [ -z "$$conf" ]; then \
		echo "ERROR: No machine config found for MACHINE=$(MACHINE) (MACHINEBUILD=$(MACHINEBUILD))"; \
		exit 1; \
	fi; \
	if grep -q "^# MACHINEBUILDS:" "$$conf" && [ "$(MACHINE)" = "$(MACHINEBUILD)" ]; then \
		echo "ERROR: $(MACHINE) is a platform, not a buildable machine. Use one of:"; \
		grep "^# MACHINEBUILDS:" "$$conf" | sed "s/^# MACHINEBUILDS: */  /"; \
		exit 1; \
	fi

initialize: init

init: setupmbuild $(BBLAYERS) $(CONFFILES)
	@$(MAKE) --no-print-directory update-versions

image: init
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && bitbake oea-image

enigma2-image: init
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && bitbake oea-enigma2-image

feeds: init
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && bitbake packagegroup-oea-feed-$(DISTRO)
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && bitbake package-index

shell-image: init
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && bitbake oea-shell-image

server-image: init
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && bitbake oea-server-image

base-image: init
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && bitbake oea-base-image

devel: init
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && bitbake $(DISTRO)-devel

clean:
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && echo -n -e "Performing a clean \e[95mPlease wait... " && bitbake -qqq -c clean oea-image && echo -n -e "\e[93mClean completed.\e[0m"

download: init
	@echo 'Downloading sources'
	@. $(TOPDIR)/env.source && cd $(TOPDIR) && bitbake $(DISTRO)-image --runall=fetch

update-versions:
	@BRANCH=$$(cd $(CURDIR) && git rev-parse --abbrev-ref HEAD 2>/dev/null || echo main); \
	if [ -d $(DISTRO_VERSIONS_DIR)/.git ]; then \
		cd $(DISTRO_VERSIONS_DIR) && git fetch --depth 1 -q origin $$BRANCH 2>/dev/null && \
		git checkout -q -f -B $$BRANCH FETCH_HEAD 2>/dev/null || true; \
	else \
		mkdir -p $(dir $(DISTRO_VERSIONS_DIR)) && \
		git clone --depth 1 -b $$BRANCH $(DISTRO_VERSIONS_REPO) $(DISTRO_VERSIONS_DIR) -q || \
		echo "Note: distro-versions repo not available, using fallback versions"; \
	fi

update:
	@echo 'Updating Git repositories...'
	@HASH=`$(XSUM) $(MAKEFILE_LIST)`; \
	if [ -n "$(GIT_REMOTE)" ]; then \
		$(GIT) pull --ff-only || $(GIT) pull --rebase; \
	fi; \
	if [ "$$HASH" != "`$(XSUM) $(MAKEFILE_LIST)`" ]; then \
		echo 'Makefile changed. Restarting...'; \
		$(MAKE) $(MFLAGS) --no-print-directory $(MAKECMDGOALS); \
	else \
		$(GIT) submodule sync && \
		$(GIT) submodule update --init && \
		cd meta-oe-alliance  && \
		if [ -n "$(GIT_REMOTE)" ]; then \
			$(GIT) submodule sync && \
			$(GIT) submodule update --init; \
		fi; \
		echo "The oe-alliance is now up-to-date." ; \
		cd .. ; \
	fi

.PHONY: all image enigma2-image shell-image server-image base-image feed devel init initialize update update-versions usage machinebuild list sstate-stats sstate-clean

BITBAKE_ENV_HASH := $(call hash, \
	'BITBAKE_ENV_VERSION = "0"' \
	'CURDIR = "$(CURDIR)"' \
	'MACHINEBUILD2 = "${MACHINEBUILD}"' \
	)

$(TOPDIR)/env.source: $(DEPDIR)/.env.source.$(BITBAKE_ENV_HASH)
	@echo 'Generating $@'
	@echo 'export BB_ENV_PASSTHROUGH_ADDITIONS="MACHINE DISTRO MACHINEBUILD BB_SRCREV_POLICY BB_NO_NETWORK"' > $@
	@echo 'export MACHINE=$(MACHINE)' >> $@
	@echo 'export DISTRO=$(DISTRO)' >> $@
	@echo 'export MACHINEBUILD=$(MACHINEBUILD)' >> $@
	@echo 'export PATH=$(CURDIR)/openembedded-core/scripts:$(CURDIR)/bitbake/bin:$${PATH}' >> $@
	@echo 'if [[ $$BB_NO_NETWORK -eq 1 ]]; then' >> $@
	@echo ' export BB_SRCREV_POLICY="cache"' >> $@
	@echo ' echo -e "\e[95mforced offline mode\e[0m"' >> $@
	@echo 'else' >> $@
	@echo ' echo -n -e "check internet connection: \e[93mWaiting ...\e[0m"' >> $@
	@echo ' wget -q --tries=10 --timeout=$(ONLINECHECK_TIMEOUT) --spider $(ONLINECHECK_URL)' >> $@
	@echo ' if [[ $$? -eq 0 ]]; then' >> $@
	@echo '  echo -e "\b\b\b\b\b\b\b\b\b\b\b\e[32mOnline      \e[0m"' >> $@
	@echo ' else' >> $@
	@echo '  echo -e "\b\b\b\b\b\b\b\b\b\b\b\e[31mOffline     \e[0m"' >> $@
	@echo '  export BB_SRCREV_POLICY="cache"' >> $@
	@echo ' fi' >> $@
	@echo 'fi' >> $@

$(DISTRO)_CONF_HASH := $(call hash, \
	'$(DISTRO)_CONF_VERSION = "1"' \
	'CURDIR = "$(CURDIR)"' \
	'BB_NUMBER_THREADS = "$(BB_NUMBER_THREADS)"' \
	'PARALLEL_MAKE = "$(PARALLEL_MAKE)"' \
	'DL_DIR = "$(DL_DIR)"' \
	'SSTATE_DIR = "$(SSTATE_DIR)"' \
	'BB_HASHSERVE_DB_DIR = "$(SSTATE_DIR)"' \
	'TMPDIR = "$(TMPDIR)"' \
	)

$(TOPDIR)/conf/$(DISTRO).conf: $(DEPDIR)/.$(DISTRO).conf.$($(DISTRO)_CONF_HASH)
	@echo 'Generating $@'
	@test -d $(@D) || mkdir -p $(@D)
	@echo 'DISTRO_TYPE ?= "$(DISTRO_TYPE)"' >> $@
	@echo 'TMPDIR = "$(TMPDIR)"' >> $@
	@echo 'BB_GENERATE_MIRROR_TARBALLS = "1"' >> $@
	@echo 'BBINCLUDELOGS = "yes"' >> $@
	@echo 'CONF_VERSION = "2"' >> $@
	@echo 'USER_CLASSES = "buildstats"' >> $@
	@echo '#PRSERV_HOST = "localhost:0"' >> $@


LOCAL_CONF_HASH := $(call hash, \
	'LOCAL_CONF_VERSION = "0"' \
	'CURDIR = "$(CURDIR)"' \
	'TOPDIR = "$(TOPDIR)"' \
	)

$(TOPDIR)/conf/local.conf: $(DEPDIR)/.local.conf.$(LOCAL_CONF_HASH)
	@echo 'Generating $@'
	@test -d $(@D) || mkdir -p $(@D)
	@echo 'TOPDIR = "$(TOPDIR)"' > $@
	@echo 'require $(TOPDIR)/conf/$(DISTRO).conf' >> $@

$(TOPDIR)/conf/site.conf: $(CURDIR)/site.conf
	@ln -sf ../../../../../site.conf $@

$(CCACHE_CONF):
	@echo 'sloppiness = include_file_ctime' > $@
	@echo 'hash_dir = false' >> $@
	@echo 'temporary_dir = /dev/shm/ccache-tmp' >> $@
	@echo 'compiler_check = content' >> $@
	@echo 'max_size = 50G' >> $@

$(CURDIR)/site.conf:
	@echo 'SCONF_VERSION = "1"' >> $@
	@echo 'BB_NUMBER_THREADS = "$(BB_NUMBER_THREADS)"' >> $@
	@echo 'PARALLEL_MAKE = "$(PARALLEL_MAKE)"' >> $@
	@echo 'BUILD_OPTIMIZATION = "-O2 -pipe"' >> $@
	@echo 'DL_DIR = "$(DL_DIR)"' >> $@
	@echo 'SSTATE_DIR = "$(SSTATE_DIR)"' >> $@
	@echo 'BB_HASHSERVE_DB_DIR = "$(SSTATE_DIR)"' >> $@
	@echo 'INHERIT += "rm_work"' >> $@
	@echo '# ccache: uncomment the six lines below, needs ccache installed on the host.' >> $@
	@echo '# The noexec keeps "bitbake -c cleanall" from wiping the shared cache.' >> $@
	@echo '#INHERIT += "ccache"' >> $@
	@echo '#CCACHE_DIR = "$(CCACHE_DIR)"' >> $@
	@echo '#do_cleanccache[noexec] = "1"' >> $@
	@echo '#export CCACHE_CONFIGPATH = "$(CCACHE_CONF)"' >> $@
	@echo '#ASSUME_PROVIDED += "ccache-native"' >> $@
	@echo '#HOSTTOOLS += "ccache"' >> $@
	@echo 'INHERIT:remove = "create-spdx"' >> $@
	@echo '#BB_GIT_SHALLOW_DEPTH = "1"' >> $@
	@echo 'BB_GIT_SHALLOW = "0"' >> $@

BBLAYERS_CONF_HASH := $(call hash, \
	'BBLAYERS_CONF_VERSION = "5"' \
	'CURDIR = "$(CURDIR)"' \
	'BBLAYERS = "$(BBLAYERS)"' \
	)

$(TOPDIR)/conf/bblayers.conf: $(DEPDIR)/.bblayers.conf.$(BBLAYERS_CONF_HASH)
	@echo 'Generating $@'
	@test -d $(@D) || mkdir -p $(@D)
	@echo 'LCONF_VERSION = "4"' > $@
	@echo 'BBFILES = ""' >> $@
	@echo 'BBLAYERS = "$(BBLAYERS)"' >> $@

$(CONFDEPS):
	@test -d $(@D) || mkdir -p $(@D)
	@$(RM) $(basename $@).*
	@touch $@



# Extract filter arguments: make list gbq arm -> FILTERS="gbq arm"
ifneq ($(filter list,$(MAKECMDGOALS)),)
  FILTERS := $(wordlist 2,$(words $(MAKECMDGOALS)),$(MAKECMDGOALS))
  ifneq ($(FILTERS),)
    $(foreach f,$(FILTERS),$(eval $(f):;@:))
  endif
endif

define LIST_SCRIPT
import os, re, sys, glob

confdir, filters = sys.argv[1], sys.argv[2:]

tunes = {}
for r, _, fs in os.walk(confdir):
	for f in fs:
		if f.endswith(('.conf', '.inc')):
			p = os.path.join(r, f)
			for l in open(p):
				m = re.match(r'^DEFAULTTUNE\s*=\s*"([^"]+)"', l)
				if m:
					tunes[p] = m.group(1)
					break

def get_incs(path):
	try:
		return [re.sub(r'^(include|require)\s+', '', l.strip()) for l in open(path) if re.match(r'^(include|require)\s', l)]
	except:
		return []

def to_arch(t):
	if not t: return 'unknown'
	if t.startswith('aarch64'): return 'aarch64'
	if t.startswith(('cortexa', 'arm')): return 'arm'
	if t.startswith('mips'): return 'mipsel'
	return 'unknown'

def get_arch(conf, br):
	if conf in tunes: return to_arch(tunes[conf])
	for i in get_incs(conf):
		p = os.path.join(br, i)
		if p in tunes: return to_arch(tunes[p])
		for i2 in get_incs(p):
			p2 = os.path.join(br, i2)
			if p2 in tunes: return to_arch(tunes[p2])
	return 'unknown'

def matches(machine, oem, arch, meta):
	for f in filters:
		if f in ('aarch64', 'arm', 'mips', 'mipsel'):
			af = 'mipsel' if f == 'mips' else f
			if arch != af: return False
		elif f.lower() not in f'{machine} {oem} {meta}'.lower():
			return False
	return True

n = 0
print(f"{'#':>4} {'MACHINE':<20} {'OEM':<20} {'META':<18} ARCH")
print(f"{'----':>4} {'--------------------':<20} {'--------------------':<20} {'------------------':<18} --------")

for conf in sorted(glob.glob(os.path.join(confdir, '*/conf/machine/*.conf'))):
	machine = os.path.basename(conf)[:-5]
	meta = 'meta-' + re.search(r'meta-brands/meta-([^/]+)/', conf).group(1)
	br = conf.rsplit('/conf/machine/', 1)[0]
	arch = get_arch(conf, br)
	builds = ''
	for l in open(conf):
		if l.startswith('# MACHINEBUILDS:'):
			builds = l.replace('# MACHINEBUILDS:', '').strip()
			break
	if builds:
		for oem in builds.split():
			if matches(oem, machine, arch, meta):
				n += 1; print(f'{n:4d} {oem:<20} {machine:<20} {meta:<18} {arch}'); sys.stdout.flush()
	elif matches(machine, machine, arch, meta):
		n += 1; print(f'{n:4d} {machine:<20} {machine:<20} {meta:<18} {arch}'); sys.stdout.flush()
endef

export LIST_SCRIPT

list:
	@python3 -c "$$LIST_SCRIPT" "$(METADIR)" $(FILTERS)

# sstate cache breakdown by package arch; with MACHINE set, restricted to
# that machine PACKAGE_ARCHS (env.source needs bash, hence the bash -c).
sstate-stats:
	@dir='$(SSTATE_DIR)'; machine='$(if $(MACHINEBUILD),$(MACHINE),)'; topdir='$(TOPDIR)'; distro='$(DISTRO)'; \
	[ -d "$$dir" ] || { echo "no sstate-cache: $$dir (DISTRO=$$distro?)"; exit 1; }; \
	want=''; \
	if [ -n "$$machine" ] && [ -f "$$topdir/env.source" ]; then \
	want=$$(bash -c "cd \"$$topdir\"; . env.source >/dev/null 2>&1; echo \$$(bitbake-getvar -q --value PACKAGE_ARCHS 2>/dev/null) \$$(bitbake-getvar -q --value BUILD_ARCH 2>/dev/null)"); \
	fi; \
	echo "sstate-cache: $$dir  ($$distro)"; \
	echo; \
	find -L "$$dir" -name 'sstate:*' ! -name '*.siginfo' -printf '%s\t%f\n' 2>/dev/null | LC_ALL=C awk -F'\t' -v want="$$want" '\
	function hum(b,  u,i) { split("B KiB MiB GiB TiB", u, " "); i = 1; while (b >= 1024 && i < 5) { b /= 1024; i++ } return sprintf("%.1f %s", b, u[i]) } \
	BEGIN { n = split(want, w, " "); for (i = 1; i <= n; i++) keep[w[i]] = 1 } \
	{ split($$2, f, ":"); a = f[3]; sub(/(-oe)?-linux[a-z0-9._-]*$$/, "", a); if (a == "") next; \
	  if (length(want) == 0 || keep[a]) { c[a]++; s[a] += $$1; C++; S += $$1; if (length(a) > L) L = length(a) } } \
	END { printf "%7s  %13s  %s\n", "COUNT", "SIZE", "ARCH"; fflush(); \
	      for (a in c) printf "%d\t%7d  %13s  %s\n", c[a], c[a], hum(s[a]), a | "sort -rn | cut -f2-"; \
	      close("sort -rn | cut -f2-"); \
	      while (length(sep) < 24 + L) sep = sep "-"; \
	      printf "%s\n%7d  %13s  %s\n", sep, C, hum(S), "TOTAL" }'

# Drop sstate objects that no build directory of this DISTRO still references.
# Dry run unless FORCE is set.
sstate-clean:
	@dir='$(SSTATE_DIR)'; \
	[ -d "$$dir" ] || { echo "no sstate-cache: $$dir (DISTRO=$(DISTRO)?)"; exit 1; }; \
	echo "sstate-cache: $$dir  ($(DISTRO))"; \
	echo; \
	args=''; n=0; stamps=''; \
	for s in $(CURDIR)/builds/$(DISTRO)/*/*/tmp/stamps; do \
	  [ -d "$$s" ] || continue; \
	  args="$$args --stamps-dir=$$s"; stamps="$$stamps $$s"; n=$$((n + 1)); \
	done; \
	[ $$n -gt 0 ] || { echo "no build directory found below builds/$(DISTRO) - refusing, this would wipe the cache"; exit 1; }; \
	echo "$$n build directories checked - what they still reference is kept, the rest is dropped:"; \
	echo; \
	mark=$$(mktemp); \
	find -L $$stamps -mindepth 3 -maxdepth 3 -type f \( -name '*.do_*.sigdata.*' -o -name '*.do_*_setscene.*' \) -printf '%f\n' 2>/dev/null \
	  | sed -e 's/.*\.sigdata\.//' -e 's/.*_setscene\.//' | grep -oE '^[0-9a-f]{64}' | sort -u > $$mark; \
	find -L "$$dir" -type f -name 'sstate:*' -printf '%s\t%f\n' 2>/dev/null | LC_ALL=C awk -F'\t' -v markfile="$$mark" '\
	function hum(b,  u,i) { split("B KiB MiB GiB TiB", u, " "); i = 1; while (b >= 1024 && i < 5) { b /= 1024; i++ } return sprintf("%.1f %s", b, u[i]) } \
	BEGIN { while ((getline h < markfile) > 0) mark[h] = 1 } \
	{ split($$2, f, ":"); a = f[3]; sub(/(-oe)?-linux[a-z0-9._-]*$$/, "", a); if (a == "") a = "(swspec)"; \
	  t[a]++; T++; if (length(a) > L) L = length(a); \
	  if (!match($$2, /:14:[0-9a-f]+_/)) next; \
	  if (substr($$2, RSTART + 4, RLENGTH - 5) in mark) next; \
	  c[a]++; s[a] += $$1; C++; S += $$1 } \
	END { if (C == 0) { print "  nothing to drop"; exit } \
	      printf "%7s  %13s  %-*s  %7s\n", "DROPPED", "SIZE", L, "ARCH", "KEPT"; fflush(); \
	      for (a in c) printf "%d\t%7d  %13s  %-*s  %7d\n", c[a], c[a], hum(s[a]), L, a, t[a] - c[a] | "sort -rn | cut -f2-"; \
	      close("sort -rn | cut -f2-"); \
	      while (length(sep) < 33 + L) sep = sep "-"; \
	      printf "%s\n%7d  %13s  %-*s  %7d\n", sep, C, hum(S), L, "TOTAL", T - C }'; \
	rm -f $$mark; \
	echo; \
	if [ -n "$(FORCE)" ]; then \
	  log=$$(mktemp); \
	  $(CURDIR)/openembedded-core/scripts/sstate-cache-management.py --cache-dir="$$dir" $$args -j $(NR_CPU) -y -v > $$log 2>&1; rc=$$?; \
	  sed 's/ files will be removed!$$/ files removed/' $$log; rm -f $$log; \
	  [ $$rc -eq 0 ] || exit $$rc; \
	else \
	  $(CURDIR)/openembedded-core/scripts/sstate-cache-management.py --cache-dir="$$dir" $$args -j $(NR_CPU) -n -y; \
	  echo "dry run - repeat as 'FORCE=1 DISTRO=$(DISTRO) $(MAKE) sstate-clean' to actually remove"; \
	fi
