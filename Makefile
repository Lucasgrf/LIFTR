.PHONY: setup app-analyze app-test db-reset backend-test backend-lint

setup:
	cd app && flutter pub get

app-analyze:
	cd app && flutter analyze

app-test:
	cd app && flutter test

db-reset:
	supabase db reset

backend-test:
	deno test --allow-read --allow-env supabase/functions

backend-lint:
	deno lint
	deno task check
