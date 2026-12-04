# List the available recipes
default:
    @just --list

# Check every model: each spec/MC<Name>.cfg checks spec/MC<Name>.tla
check:
    #!/usr/bin/env bash
    set -euo pipefail
    shopt -s nullglob
    cfgs=(spec/MC*.cfg)
    if [ ${#cfgs[@]} -eq 0 ]; then echo "No models yet."; exit 0; fi
    for cfg in "${cfgs[@]}"; do
        name=$(basename "$cfg" .cfg)
        echo "=== $name"
        (cd spec && tlc -workers auto -metadir "../.tlc/$name" -config "$name.cfg" "$name.tla")
    done

# Check one model, for example: just model MCTerm
model name:
    cd spec && tlc -workers auto -metadir "../.tlc/{{name}}" -config "{{name}}.cfg" "{{name}}.tla"

# Remove checker output
clean:
    rm -rf .tlc states
