# Windward World — Build & Distribution
#
# Prerequisites:
#   - Godot 4.3 binary (set GODOT env var or place in PATH)
#   - Export templates installed (~/.local/share/godot/export_templates/4.3.stable/)
#
# Quick start:
#   make build          # Build Linux + Windows binaries
#   make build-linux    # Build Linux only
#   make build-windows  # Build Windows only
#   make import         # Import project (regenerate .godot cache)
#   make check          # Verify zero parse errors
#   make clean          # Remove build artifacts
#   make dist           # Copy binaries to launcher dist/ for upload

VERSION = 0.1.0
BUILD_DIR = build
LAUNCHER_ROOT = $(realpath $(CURDIR)/../launcher)
LAUNCHER_DIST = $(LAUNCHER_ROOT)/dist

# Godot binary — override with: make GODOT=/path/to/godot
GODOT ?= $(shell which godot 2>/dev/null || which godot4 2>/dev/null || echo "/tmp/godot/Godot_v4.3-stable_linux.x86_64")

.PHONY: all build build-linux build-windows import check clean dist version help

all: build

# --- Build ---

build: build-linux build-windows
	@echo ""
	@echo "Built windward-world v$(VERSION):"
	@ls -lh $(BUILD_DIR)/windward-world.x86_64 $(BUILD_DIR)/windward-world.exe 2>/dev/null
	@echo ""

build-linux: import
	@mkdir -p $(BUILD_DIR)
	$(GODOT) --headless --export-release "Linux" $(BUILD_DIR)/windward-world.x86_64 --path $(CURDIR)
	@echo "Linux: $$(du -h $(BUILD_DIR)/windward-world.x86_64 | cut -f1)"

build-windows: import
	@mkdir -p $(BUILD_DIR)
	$(GODOT) --headless --export-release "Windows Desktop" $(BUILD_DIR)/windward-world.exe --path $(CURDIR)
	@echo "Windows: $$(du -h $(BUILD_DIR)/windward-world.exe | cut -f1)"

# --- Import / Check ---

import:
	$(GODOT) --headless --import --path $(CURDIR) 2>&1 | grep -v "^$$" | tail -3

check:
	@echo "Checking for parse errors..."
	@ERRORS=$$($(GODOT) --headless --import --path $(CURDIR) 2>&1 | grep -ci "error" | grep -v "vulkan\|NVIDIA\|mesa\|Cannot create"); \
	if [ "$$ERRORS" -gt 0 ]; then \
		$(GODOT) --headless --import --path $(CURDIR) 2>&1 | grep -i "error" | grep -v "vulkan\|NVIDIA\|mesa\|Cannot create"; \
		echo "FAIL: $$ERRORS errors found"; \
		exit 1; \
	else \
		echo "OK: zero parse errors"; \
	fi

# --- Distribution (stage into launcher) ---

dist: build
	@mkdir -p $(LAUNCHER_DIST)
	cp $(BUILD_DIR)/windward-world.x86_64 $(LAUNCHER_DIST)/windward-world-linux
	cp $(BUILD_DIR)/windward-world.exe $(LAUNCHER_DIST)/windward-world-windows.exe
	@echo "Staged windward-world v$(VERSION) to $(LAUNCHER_DIST)/"

# --- Clean ---

clean:
	rm -rf $(BUILD_DIR)
	@echo "Cleaned build/"

# --- Info ---

version:
	@echo "windward-world v$(VERSION)"

help:
	@echo "Windward World Makefile"
	@echo ""
	@echo "  make build          Build Linux + Windows (default)"
	@echo "  make build-linux    Build Linux binary only"
	@echo "  make build-windows  Build Windows binary only"
	@echo "  make import         Import project (regenerate cache)"
	@echo "  make check          Verify zero parse errors"
	@echo "  make dist           Build + stage into launcher dist/"
	@echo "  make clean          Remove build/"
	@echo "  make version        Print version"
	@echo ""
	@echo "  GODOT=/path/to/godot make build   # Override Godot path"
