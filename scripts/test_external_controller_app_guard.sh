#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
COORD="$ROOT/Sources/AetherRouteApp/ExternalControllerCoordinator.swift"

# 1. queryDNS must not call blocking Darwin.getaddrinfo inside Task.detached (cooperative pool starvation)
if awk '/func queryDNS\(/,/^    }/' "$COORD" | grep -Fq 'Task.detached'; then
  echo "FAIL: ExternalControllerCoordinator.queryDNS must not run blocking getaddrinfo in Task.detached" >&2
  exit 1
fi
awk '/func queryDNS\(/,/^    }/' "$COORD" | grep -Fq 'dnsQueryQueue' || {
  echo "FAIL: ExternalControllerCoordinator.queryDNS must dispatch getaddrinfo onto dedicated dnsQueryQueue" >&2
  exit 1
}

# 2. measureGroupDelay must validate url and forward url/timeoutMs
awk '/func measureGroupDelay\(/,/^    }/' "$COORD" | grep -Fq 'Invalid delay test URL' || {
  echo "FAIL: ExternalControllerCoordinator.measureGroupDelay must validate delay test URL" >&2
  exit 1
}
awk '/func measureGroupDelay\(/,/^    }/' "$COORD" | grep -Fq 'timeoutMilliseconds:' || {
  echo "FAIL: ExternalControllerCoordinator.measureGroupDelay must forward timeoutMilliseconds" >&2
  exit 1
}

# 3. Fallback version should match 3.9.2
grep -Fq '?? "3.9.2"' "$COORD" || {
  echo "FAIL: ExternalControllerCoordinator fallback version must be 3.9.2" >&2
  exit 1
}

echo "ExternalControllerCoordinator guard passed."
