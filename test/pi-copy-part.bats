#!/usr/bin/env bats
#
# pi/extensions/copy-part/。中身は node --test の単体テスト (test/pi-copy-part.test.ts)。

load helpers

@test "the copy-part extension passes its unit tests" {
    require node
    # .ts をそのまま読める (type stripping) 版が要る。
    node -e 'process.exit(process.features.typescript ? 0 : 1)' 2> /dev/null ||
        skip "node cannot run TypeScript directly"
    run node --test "${REPO}/test/pi-copy-part.test.ts"
    echo "$output"
    [ "$status" -eq 0 ]
}
