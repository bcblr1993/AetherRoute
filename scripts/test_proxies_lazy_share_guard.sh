#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PROXIES="$ROOT/Sources/AetherRouteApp/ProxiesPageView.swift"

# 1. ProxiesView must NOT eagerly parse YAML or format all node share payloads on tab appear
if grep -Fq 'refreshSharePayloadsIfNeeded()' "$PROXIES"; then
  echo "FAIL: ProxiesView must not eagerly call refreshSharePayloadsIfNeeded() on appear/change" >&2
  exit 1
fi
if grep -Fq 'struct ProxyShareCacheKey' "$PROXIES"; then
  echo "FAIL: ProxiesView must not retain full profile YAML in ProxyShareCacheKey" >&2
  exit 1
fi
if awk '/enum ProxySharePayloadIndex/,/^}/' "$PROXIES" | grep -Fq 'components(separatedBy: .newlines)'; then
  echo "FAIL: ProxySharePayloadIndex must stream lines instead of allocating components(separatedBy: .newlines)" >&2
  exit 1
fi
grep -Fq 'static func payload(' "$PROXIES" || {
  echo "FAIL: ProxySharePayloadIndex must provide lazy single-node payload(forMember:...) lookup" >&2
  exit 1
}

echo "ProxiesPageView lazy share payload guard passed."
