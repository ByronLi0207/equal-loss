.PHONY: all reproduce test check
.NOTPARALLEL:

all: reproduce test check

reproduce:
	node scripts/reproduce.mjs

test:
	mkdir -p .work/tmp
	TMPDIR="$(CURDIR)/.work/tmp" LC_ALL=C TZ=UTC Rscript --vanilla scripts/test.R
	node tests/data.mjs
	node tests/demo.cjs

check:
	node scripts/verify-demo.mjs
