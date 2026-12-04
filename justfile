# List the available recipes
default:
    @just --list

# Check every model, then every broken version
check: models bugs

# Each spec/MC<Name>.cfg must pass
models:
    #!/usr/bin/env bash
    set -euo pipefail
    shopt -s nullglob
    for cfg in spec/MC*.cfg; do
        name=$(basename "$cfg" .cfg)
        echo "=== $name: must pass"
        (cd spec && tlc -workers auto -metadir "../.tlc/$name" -config "$name.cfg" "$name.tla")
    done

# Each spec/Bug<Name>.cfg is broken on purpose and must be caught
bugs:
    #!/usr/bin/env bash
    set -uo pipefail
    shopt -s nullglob
    failed=0
    for cfg in spec/Bug*.cfg; do
        name=$(basename "$cfg" .cfg)
        out=$(cd spec && tlc -workers auto -metadir "../.tlc/$name" -config "$name.cfg" "$name.tla" 2>&1)
        if grep -qE "^Error: (Invariant|Action property|Temporal properties)" <<<"$out"; then
            echo "=== $name: caught: $(grep -m1 -E '^Error: ' <<<"$out")"
        else
            echo "=== $name: NOT CAUGHT"; echo "$out" | tail -5; failed=1
        fi
    done
    exit $failed

# Check one model and show its output, for example: just model MCGossip
model name:
    cd spec && tlc -workers auto -metadir "../.tlc/{{name}}" -config "{{name}}.cfg" "{{name}}.tla"

# Remove checker output
clean:
    rm -rf .tlc states
