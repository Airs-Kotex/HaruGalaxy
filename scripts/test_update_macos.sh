#!/bin/sh
set -eu
test_output="$(mktemp -d "${TMPDIR:-/tmp}/haru-update-test.XXXXXX")"
trap 'rm -rf "$test_output"' EXIT HUP INT TERM
export HARU_UPDATE_TEST_CACHE="$test_output/cache"
clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-deprecated-declarations \
  -framework Foundation Sources/Platform/MWAppUpdate.m Sources/Core/MWUpdatePolicy.c \
  Tests/update_network_test.m -o "$test_output/update-network-test"
"$test_output/update-network-test"
clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-deprecated-declarations \
  -framework Foundation Sources/Platform/MWTrollStoreHandoff.m Sources/Core/MWRuntimeTypes.c \
  Tests/update_handoff_test.m -o "$test_output/update-handoff-test"
"$test_output/update-handoff-test"
