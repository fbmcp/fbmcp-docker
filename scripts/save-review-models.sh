#!/usr/bin/env bash
# Save the two review model images to one file each, for a server without internet. Run it in the folder of the
# compose file, on a computer that has internet. On the server: docker load -i <file>.
#
# Usage: save-review-models.sh <amd64|arm64> [folder]
set -euo pipefail
case "${1:-}" in
  amd64|arm64) arch=$1 ;;
  *) echo "usage: $(basename "$0") <amd64|arm64> [folder]   (the processor of the server)" >&2; exit 2 ;;
esac
to=${2:-.}
mkdir -p "$to"
images=$(docker compose --profile reviews config --images reviews-sort reviews-reply | grep '/fbmcp-reviews-' | sort -u)
[ -n "$images" ] || { echo "no review model in this compose file" >&2; exit 1; }
for image in $images; do
  name=${image##*/}
  file="$to/$(printf '%s' "$name" | tr ':' '-')-linux-$arch.tar"
  docker pull --platform "linux/$arch" "$image"
  docker save --platform "linux/$arch" -o "$file" "$image"
  echo "$file"
done
