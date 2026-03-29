APP_NAME   = VoiceInput
SRC_DIR    = Sources/VoiceInput
BUILD_DIR  = .build
APP_BUNDLE = $(APP_NAME).app
BINARY     = $(BUILD_DIR)/$(APP_NAME)

SWIFTC     = swiftc
SWIFT_FLAGS = -O -target arm64-apple-macosx14.0 \
              -framework AppKit \
              -framework AVFoundation \
              -framework Speech \
              -framework Carbon \
              -framework QuartzCore

SOURCES    = $(wildcard $(SRC_DIR)/*.swift)

.PHONY: build run install clean

build: $(APP_BUNDLE)

$(BINARY): $(SOURCES)
	@mkdir -p $(BUILD_DIR)
	$(SWIFTC) $(SWIFT_FLAGS) -o $@ $^

$(APP_BUNDLE): $(BINARY) Resources/Info.plist Resources/VoiceInput.entitlements
	@rm -rf $(APP_BUNDLE)
	@mkdir -p $(APP_BUNDLE)/Contents/MacOS
	@mkdir -p $(APP_BUNDLE)/Contents/Resources
	@cp $(BINARY) $(APP_BUNDLE)/Contents/MacOS/
	@cp Resources/Info.plist $(APP_BUNDLE)/Contents/
	@codesign --force --sign "VoiceInput Dev" \
		--entitlements Resources/VoiceInput.entitlements \
		$(APP_BUNDLE)
	@echo "Built $(APP_BUNDLE)"

run: build
	open $(APP_BUNDLE)

install: build
	@cp -R $(APP_BUNDLE) /Applications/
	@echo "Installed to /Applications/$(APP_BUNDLE)"

clean:
	rm -rf $(BUILD_DIR) $(APP_BUNDLE)
