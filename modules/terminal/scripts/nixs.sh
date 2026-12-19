#!/usr/bin/env nix-shell
#! nix-shell -i bash -p bash
# shellcheck shell=bash

NIX_CONFIG_DIR=${NIX_CONFIG_DIR:-/home/pebble/home/nix-config}

# cd to your config dir without affecting shell outside this script.
if ! pushd -- "$NIX_CONFIG_DIR" &>/dev/null; then
    printf '[\033[91merror\033[0m] %s\n' "Cannot enter config directory: $NIX_CONFIG_DIR"
    exit 1
fi

# Check submodule state and warn the user of possible problems.
printf '[\033[94minfo\033[0m] %s\n' "Checking submodules..."
check_submodule() {
    local name="$1" status upstream local_commit remote base

    if ! status=$(git status --porcelain --untracked-files=all); then
        printf '[\033[93mwarn\033[0m] %s\n' "Could not determine whether submodule '$name' has local changes."
    elif [[ -n "$status" ]]; then
        printf '[\033[93mwarn\033[0m] %s\n' "Submodule '$name' has uncommitted or untracked files."
    else
        printf '[\033[94minfo\033[0m] %s\n' "Submodule '$name' has no uncommitted files."
    fi

    # https://stackoverflow.com/a/3278427
    if ! upstream=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null); then
        printf '[\033[93mwarn\033[0m] %s\n' "Submodule '$name' has no tracking branch; skipping its remote-state check."
        return 0
    fi

    if ! timeout --kill-after=2s 5s git fetch --quiet --no-recurse-submodules; then
        printf '[\033[93mwarn\033[0m] %s\n' "Fetch failed or timed out for submodule '$name'; skipping its remote-state check."
        return 0
    fi

    if ! local_commit=$(git rev-parse @) || ! remote=$(git rev-parse "$upstream") || ! base=$(git merge-base @ "$upstream"); then
        printf '[\033[93mwarn\033[0m] %s\n' "Could not determine the remote state of submodule '$name'."
        return 0
    fi

    if [ "$local_commit" = "$remote" ]; then
        printf '[\033[94minfo\033[0m] %s\n' "Submodule '$name' is up to date."
    elif [ "$local_commit" = "$base" ]; then
        printf '[\033[93mwarn\033[0m] %s\n' "Submodule '$name' is outdated."
    elif [ "$remote" = "$base" ]; then
        printf '[\033[93mwarn\033[0m] %s\n' "Submodule '$name' has not pushed its changes."
    else
        printf '[\033[93mwarn\033[0m] %s\n' "Submodule '$name' has diverged from origin."
    fi
}
export -f check_submodule
# shellcheck disable=SC2016
if ! timeout --kill-after=2s 30s \
    git submodule --quiet foreach 'check_submodule "$name"'; then
    printf '[\033[93mwarn\033[0m] %s\n' "Submodule checks failed or exceeded the time budget; continuing."
fi

# Autoformat the nix files.
printf '[\033[94minfo\033[0m] %s\n' "Formatting files..."
if ! treefmt; then
    printf '[\033[91merror\033[0m] %s\n' "Failed formatting files."
    exit 1
fi

printf '[\033[94minfo\033[0m] %s\n' "Staging files..."
if ! git submodule --quiet foreach --recursive 'git add --all'; then
    printf '[\033[91merror\033[0m] %s\n' "Failed staging submodule files."
    exit 1
fi
if ! git add --all; then
    printf '[\033[91merror\033[0m] %s\n' "Failed staging files."
    exit 1
fi

REBUILD_ARGS=(
    # Explicitly include local submodule changes.
    --flake "git+file://${PWD}?submodules=1#orange"
    --print-build-logs
    --show-trace
    --keep-going
    --diff
    # --verbose
)

printf '[\033[94minfo\033[0m] %s\n' "Rebuilding..."
# When rebuilding, keep current specialisation.
CURRENT_SYSTEM=$(readlink -f /run/current-system)
DEFAULT_SYSTEM=$(readlink -f /nix/var/nix/profiles/system)
REBUILD_STATUS=1
if [[ "$CURRENT_SYSTEM" == "$DEFAULT_SYSTEM" ]]; then
    sudo nixos-rebuild switch "${REBUILD_ARGS[@]}"
    REBUILD_STATUS=$?
else
    FOUND_SPECIALISATION=false
    shopt -s nullglob # If the glob ahead doesn't match anything it now expands to 0 arguments
    for SPECIALISATION in /nix/var/nix/profiles/system/specialisation/*; do
        if [[ "$(readlink -f "$SPECIALISATION")" == "$CURRENT_SYSTEM" ]]; then
            FOUND_SPECIALISATION=true
            printf '[\033[93mwarn\033[0m] %s\n' "Specialisation being used, config will be built twice."
            # Because switching with '--specialisation' will apply the wrong boot options, I have
            # to build twice. Once to activate the specialisation, the other to apply the boot
            # options.
            sudo nixos-rebuild boot "${REBUILD_ARGS[@]}"
            REBUILD_STATUS=$?
            if [ "$REBUILD_STATUS" -eq 0 ]; then
                sudo nixos-rebuild test "${REBUILD_ARGS[@]}" --specialisation "$(basename "$SPECIALISATION")"
                REBUILD_STATUS=$?
            fi
            break
        fi
    done
    if [[ "$FOUND_SPECIALISATION" != true ]]; then
        printf '[\033[91merror\033[0m] %s\n' "Current system does not match the default system or a known specialisation."
    fi
fi
if [ "$REBUILD_STATUS" -eq 0 ]; then
    printf '[\033[94minfo\033[0m] %s\n' "Finished successfully."
else
    printf '[\033[91merror\033[0m] %s\n' "Failed rebuild."
    exit 1
fi
