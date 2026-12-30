.PHONY: setup format app-analyze app-test android-debug backend-lint backend-test check db-reset

setup:
	cd app && flutter pub get

format:
	cd app && dart format lib test

app-analyze:
	cd app && flutter analyze --no-fatal-infos

app-test:
	cd app && flutter test

android-debug:
	cd app && flutter build apk --debug --target-platform android-arm64 --dart-define=DEMO_MODE=true

backend-lint:
	deno lint
	deno task check

backend-test:
	deno test --allow-read --allow-env supabase/functions

check: app-analyze app-test backend-lint backend-test

db-reset:
	supabase db reset
