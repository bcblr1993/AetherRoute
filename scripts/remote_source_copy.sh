#!/bin/sh
# Shared local staging operation for remote validation; no SSH occurs here.
stage_remote_source_directory() {
  if [ "$3" = Config ]; then
    rsync -a --exclude '/Signing.json' --exclude '/sparkle_ed25519_priv.key' "$1/" "$2/"
  else
    rsync -a "$1/" "$2/"
  fi
}

stage_remote_interop_verifier() {
  interop_stage_source=${2:-$1}
  if [ ! -f "$interop_stage_source" ] || [ ! -x "$interop_stage_source" ]; then
    echo "Pinned protocol interoperability verifier is missing or not executable" >&2
    return 1
  fi
  rsync -a --checksum "$interop_stage_source" "$3"
}

# A linked checkout's gitfile cannot be used on the VM. Transfer just the
# checked-out commit and rebuild the index without touching local edits.
stage_remote_core() (
  set -eu
  mkdir -p "$2"
  rsync -a --exclude '/Engine/target/' --exclude '/Engine/.git' "$1/" "$2/"
  source_engine=$(cd "$1/Engine" && pwd -P)
  cd "$2/Engine"
  git init -q
  git fetch -q --depth=1 --no-tags --no-write-fetch-head "$source_engine" HEAD:refs/heads/engine-snapshot
  git symbolic-ref HEAD refs/heads/engine-snapshot
  git read-tree HEAD
  test "$(git rev-parse HEAD)" = "$(git -C "$source_engine" rev-parse HEAD)"
)
