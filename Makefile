APP_NAME := FunctionToggle
BUILD_DIR := build
APP_BUNDLE := $(BUILD_DIR)/$(APP_NAME).app
CONTENTS_DIR := $(APP_BUNDLE)/Contents
EXECUTABLE := $(CONTENTS_DIR)/MacOS/$(APP_NAME)
KEY_TEST := $(BUILD_DIR)/FunctionKeyTest
RESOURCE_DIR := $(CONTENTS_DIR)/Resources
ICONSET_DIR := $(BUILD_DIR)/FunctionToggle.iconset
ICON := $(RESOURCE_DIR)/FunctionToggle.icns
SOURCE := Sources/FunctionToggle.swift Sources/LiveFunctionKeyMode.swift
ICON_SOURCE := Scripts/GenerateIcon.swift

.PHONY: all app clean run test-keys test-hid-mode

all: app

app: $(EXECUTABLE)

$(EXECUTABLE): $(SOURCE) $(ICON_SOURCE) Info.plist Makefile
	mkdir -p "$(CONTENTS_DIR)/MacOS" "$(RESOURCE_DIR)"
	cp Info.plist "$(CONTENTS_DIR)/Info.plist"
	swiftc -parse-as-library -swift-version 5 -O -framework AppKit -framework IOKit $(SOURCE) -o "$@"
	swift "$(ICON_SOURCE)" "$(ICONSET_DIR)"
	/usr/bin/iconutil --convert icns --output "$(ICON)" "$(ICONSET_DIR)"
	/usr/libexec/PlistBuddy -c 'Set :CFBundleIconFile FunctionToggle' "$(CONTENTS_DIR)/Info.plist"
	/usr/bin/codesign --force --deep --sign - "$(APP_BUNDLE)"

run: app
	open "$(APP_BUNDLE)"

$(KEY_TEST): Sources/FunctionKeyTest.swift
	mkdir -p "$(BUILD_DIR)"
	swiftc -swift-version 5 -O -framework CoreGraphics "$<" -o "$@"

test-keys: $(KEY_TEST)
	"$(KEY_TEST)"

test-hid-mode: app
	"$(EXECUTABLE)" --check-live-mode

clean:
	rm -rf "$(BUILD_DIR)"