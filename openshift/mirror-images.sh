#!/usr/bin/env bash
# Copy the pinned ledger and gateway images into a registry you control,
# preserving the multi-arch index.
#
#   ./openshift/mirror-images.sh quay.io/your-org
#   REGISTRY=registry.internal.example.com/audit ./openshift/mirror-images.sh
#
# Use this when policy forbids ghcr.io, for an air-gapped cluster, or to move
# the images to an organization namespace. It copies the published manifest
# lists platform by platform, so linux/amd64 and linux/arm64 both survive.
#
# The destination repository must already exist: most registries do not create
# repositories on push. Create them, `podman login` to the target, then run
# this.
set -euo pipefail

LEDGER_SRC=${LEDGER_SRC:-ghcr.io/jkershawrh/are-immutable-ledger:0.3.1}
GATEWAY_SRC=${GATEWAY_SRC:-ghcr.io/jkershawrh/are-ledger-gateway:0.3.1}

info() { printf '  %s\n' "$*"; }
die() { printf '  error: %s\n' "$*" >&2; exit 1; }

# Last path component of an image reference, without tag or digest.
ref_name() { local r=${1##*/}; printf '%s\n' "${r%%[:@]*}"; }
# Its tag, defaulting to latest when the reference carries none.
ref_tag() {
    local r=${1##*/}
    case $r in
        *@*) printf '%s\n' "${r##*@}" ;;
        *:*) printf '%s\n' "${r##*:}" ;;
        *)   printf 'latest\n' ;;
    esac
}

DRY_RUN=0
if [ "${1:-}" = "--dry-run" ]; then
    DRY_RUN=1
    shift
fi

REGISTRY=${1:-${REGISTRY:-}}
[ -n "$REGISTRY" ] || die "usage: $0 [--dry-run] <registry[/namespace]>   e.g. quay.io/your-org"
REGISTRY=${REGISTRY%/}

command -v podman >/dev/null 2>&1 || die "podman not found — install podman, or copy the images with skopeo"

# Copy one multi-arch image: assemble the index locally from every platform of
# the source, then push the whole index. `podman manifest add --all` is what
# keeps this from silently becoming a single-architecture image.
mirror() {
    src=$1
    name=$(ref_name "$src")
    tag=$(ref_tag "$src")
    dest="$REGISTRY/$name:$tag"

    case $src in
        *@*) die "$src is pinned by digest — mirror by tag instead, then record the new digest" ;;
    esac

    [ "$dest" != "$src" ] || die "source and destination are both $src"

    info "copying $src -> $dest"
    if [ "$DRY_RUN" = 1 ]; then
        info "  would add all platforms and push docker://$dest"
        return
    fi
    podman manifest rm "$name:mirror" >/dev/null 2>&1 || true
    podman manifest create "$name:mirror" >/dev/null
    podman manifest add --all "$name:mirror" "docker://$src" >/dev/null \
        || die "cannot read $src — is that tag published, and is the registry reachable?"

    want=$(podman manifest inspect "$name:mirror" 2>/dev/null \
        | grep -o '"architecture": *"[^"]*"' | cut -d'"' -f4 \
        | grep -v '^unknown$' | sort -u)
    [ -n "$want" ] || die "cannot read the platform list of $src"

    podman manifest push --all "$name:mirror" "docker://$dest" >/dev/null \
        || die "push to $dest failed — does the repository exist, and are you logged in? (podman login ${REGISTRY%%/*})"
    podman manifest rm "$name:mirror" >/dev/null 2>&1 || true

    got=$(podman manifest inspect "docker://$dest" 2>/dev/null \
        | grep -o '"architecture": *"[^"]*"' | cut -d'"' -f4 \
        | grep -v '^unknown$' | sort -u)
    [ -n "$got" ] || die "$dest has no readable platforms — inspect it by hand"
    missing=$(comm -23 <(printf '%s\n' "$want") <(printf '%s\n' "$got"))
    [ -z "$missing" ] \
        || die "$dest is missing platforms that $src has: $(echo $missing)"

    info "  $dest: $(printf '%s ' $got)"
}

info "target registry: $REGISTRY"
mirror "$LEDGER_SRC"
mirror "$GATEWAY_SRC"

if [ "$DRY_RUN" = 1 ]; then
    verb="Would copy"
else
    verb="Mirrored"
fi

cat <<EOF

  $verb. Point this deployment at the copies:

    export LEDGER_IMAGE=$REGISTRY/$(ref_name "$LEDGER_SRC"):$(ref_tag "$LEDGER_SRC")
    export GATEWAY_IMAGE=$REGISTRY/$(ref_name "$GATEWAY_SRC"):$(ref_tag "$GATEWAY_SRC")
    ./openshift/deploy.sh

  The cluster must be able to pull from $REGISTRY, and the images must still be
  reachable under their original digests — compare with the list in README.md.
EOF
