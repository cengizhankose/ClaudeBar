BINARY = wezterm-focus
SOURCES = WeztermFocus.swift main.swift
INSTALL_DIR = $(HOME)/.local/bin

.PHONY: build install clean

build: $(BINARY)

$(BINARY): $(SOURCES)
	swiftc -O -o $(BINARY) $(SOURCES)

install: $(BINARY)
	mkdir -p $(INSTALL_DIR)
	cp $(BINARY) $(INSTALL_DIR)/$(BINARY)
	@echo "Installed to $(INSTALL_DIR)/$(BINARY)"

clean:
	rm -f $(BINARY)
