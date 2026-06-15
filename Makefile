.PHONY: build run clean app open-app

# Build the debug binary
build:
	swift build

# Run the app in debug mode
run:
	swift run

# Build and create a release .app bundle
app:
	./make-app.sh

# Open the built app
open-app:
	open .build/Ligaturizer.app

# Clean build artifacts
clean:
	swift package clean
	rm -rf .build/Ligaturizer.app
