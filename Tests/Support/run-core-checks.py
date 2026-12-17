#!/usr/bin/env python3
"""Run the same synchronous core test methods using CLT's swiftc, without XCTest."""
from pathlib import Path
import os
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
test_files = sorted((root / "Tests/ScreenShiftCoreTests").glob("*.swift"))
calls = []
for path in test_files:
    source = path.read_text()
    case = re.search(r"final class (\w+): XCTestCase", source)
    if not case:
        raise SystemExit(f"Unsupported test class in {path.name}")
    methods = re.findall(r"func (test\w+)\(\)\s*(throws)?\s*\{", source)
    # Fail closed when a new async/parameterized method needs runner support.
    if len(methods) != len(re.findall(r"func test\w+\(", source)):
        raise SystemExit(f"Unsupported test signature in {path.name}")
    for method, throws in methods:
        calls.append(
            f'runCheck("{case[1]}.{method}") {{ '
            f'let test = {case[1]}(); test.setUp(); defer {{ test.tearDown() }}; '
            f'{"try " if throws else ""}test.{method}() }}'
        )
if not calls:
    raise SystemExit("No core checks discovered")

cache = root / ".build/core-check-module-cache"
cache.mkdir(parents=True, exist_ok=True)
environment = dict(os.environ, CLANG_MODULE_CACHE_PATH=str(cache))
with tempfile.TemporaryDirectory(prefix="screenshift-core-checks-") as temporary:
    scratch = Path(temporary)
    main = scratch / "main.swift"
    main.write_text(
        "import Foundation\n" + "\n".join(calls)
        + f'\nprint("Core checks: {len(calls)} methods, \\(checkFailures) failures")\n'
        + "exit(checkFailures == 0 ? 0 : 1)\n"
    )
    sources = sorted((root / "Sources/ScreenShiftCore").glob("*.swift"))
    sources += test_files + [root / "Tests/Support/CoreCheckAssertions.swift", main]
    binary = scratch / "core-checks"
    subprocess.run(
        ["swiftc", "-D", "SCREENSHIFT_STANDALONE_TESTS", "-module-name", "ScreenShiftCoreChecks",
         "-o", str(binary)] + [str(path) for path in sources],
        env=environment, check=True
    )
    raise SystemExit(subprocess.run([str(binary)], env=environment).returncode)
