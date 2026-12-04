PYTHON ?= python3
MKDOCS ?= mkdocs
ROOT := $(abspath ..)

.PHONY: install build serve clean

install:
	$(PYTHON) -m pip install -r requirements-docs.txt

build:
	cd $(ROOT) && $(MKDOCS) build --strict

serve:
	cd $(ROOT) && $(MKDOCS) serve

clean:
	rm -rf $(ROOT)/site
