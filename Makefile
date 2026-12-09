.PHONY: build test app install run release-dmg

build:
	swift build

test:
	swift test

app:
	./scripts/build-app.sh

install:
	./scripts/install-app.sh

run: install
	open /Applications/MacLock.app

release-dmg:
	./scripts/build-release-dmg.sh
