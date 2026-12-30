.PHONY: app test dmg release

app dmg release:
	@./scripts/package.sh $@

test:
	swift test
