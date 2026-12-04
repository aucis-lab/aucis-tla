# List the available recipes
default:
    @just --list

# Check every model, then every mutant
check: models mutants

# Each spec/<dir>/MC<Name>.cfg must pass
models:
    #!/usr/bin/env bash
    set -euo pipefail
    shopt -s nullglob
    for cfg in spec/*/MC*.cfg; do
        dir=$(dirname "$cfg"); name=$(basename "$cfg" .cfg)
        echo "=== $dir/$name: must pass"
        (cd "$dir" && tlc -workers auto -metadir "$PWD/../../.tlc/$name" -config "$name.cfg" "$name.tla")
    done

# Each spec/<dir>/Mutant<Name>.cfg is broken on purpose and must be caught
mutants:
    #!/usr/bin/env bash
    set -uo pipefail
    shopt -s nullglob
    failed=0
    for cfg in spec/*/Mutant*.cfg; do
        dir=$(dirname "$cfg"); name=$(basename "$cfg" .cfg)
        out=$(cd "$dir" && tlc -workers auto -metadir "$PWD/../../.tlc/$name" -config "$name.cfg" "$name.tla" 2>&1)
        if grep -qE "^Error: (Invariant|Action property|Temporal properties)" <<<"$out"; then
            echo "=== $name: caught: $(grep -m1 -E '^Error: ' <<<"$out")"
        else
            echo "=== $name: NOT CAUGHT"; echo "$out" | tail -5; failed=1
        fi
    done
    exit $failed

# Check one model or mutant and show its output, for example: just model membership MCMembership
model dir name:
    cd spec/{{dir}} && tlc -workers auto -metadir "$PWD/../../.tlc/{{name}}" -config "{{name}}.cfg" "{{name}}.tla"

# Remove checker output
clean:
    rm -rf .tlc states
