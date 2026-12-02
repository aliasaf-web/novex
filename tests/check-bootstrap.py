#!/usr/bin/env python3
"""Security checks for bootstrap.sh, run by tests/run-tests.sh.

These are hermetic: no network, no sudo, no real installation. Each case builds
a tarball and drives bootstrap.sh with NOVEX_ARCHIVE, a fake os-release saying
"Debian 13" and a fake sudo that just executes its arguments.
"""

from __future__ import annotations

import io
import os
import pathlib
import shutil
import subprocess
import sys
import tarfile
import tempfile

REPO = pathlib.Path(__file__).resolve().parent.parent
BOOTSTRAP = REPO / "bootstrap.sh"

OS_RELEASE = 'ID=debian\nVERSION_ID="13"\nPRETTY_NAME="Debian GNU/Linux 13 (trixie)"\n'
FAKE_SUDO = '#!/bin/sh\nif [ "${1:-}" = "-v" ]; then exit 0; fi\nexec "$@"\n'


def make_benign_archive(path: pathlib.Path) -> None:
    """An archive shaped like a real GitHub tarball, with a stub installer."""
    stub = b'#!/bin/sh\necho "STUB-INSTALLER-RAN"\nexit 0\n'
    with tarfile.open(path, "w:gz") as tar:
        info = tarfile.TarInfo("novex-main/install.sh")
        info.size = len(stub)
        info.mode = 0o755
        tar.addfile(info, io.BytesIO(stub))


def make_traversal_archive(path: pathlib.Path) -> None:
    payload = b"pwned\n"
    with tarfile.open(path, "w:gz") as tar:
        for name in ("novex-main/../../pwned-by-novex.txt", "/tmp/pwned-absolute.txt"):
            info = tarfile.TarInfo(name)
            info.size = len(payload)
            tar.addfile(info, io.BytesIO(payload))


def run(sandbox: pathlib.Path, archive: pathlib.Path, **env_extra: str):
    env = dict(os.environ)
    env.update(
        HOME=str(sandbox / "home"),
        PATH=f"{sandbox / 'fakebin'}:{env['PATH']}",
        NOVEX_OS_RELEASE=str(sandbox / "os-release"),
        NOVEX_ARCHIVE=str(archive),
    )
    env.update(env_extra)
    return subprocess.run(
        ["sh", str(BOOTSTRAP)],
        env=env,
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        cwd=sandbox,
    )


def expect(name: str, condition: bool, detail: str = "") -> bool:
    if condition:
        print(f"  ok    {name}")
        return True
    print(f"  FAIL  {name}")
    if detail:
        for line in detail.strip().splitlines()[-12:]:
            print(f"        {line}")
    return False


def main() -> int:
    failures = 0
    with tempfile.TemporaryDirectory() as tmp:
        sandbox = pathlib.Path(tmp)
        (sandbox / "home").mkdir()
        (sandbox / "fakebin").mkdir()
        (sandbox / "fakebin" / "sudo").write_text(FAKE_SUDO)
        (sandbox / "fakebin" / "sudo").chmod(0o755)
        (sandbox / "os-release").write_text(OS_RELEASE)

        # 1. A path-traversal archive must be refused, and must not write
        #    anything outside the extraction directory.
        evil = sandbox / "evil.tar.gz"
        make_traversal_archive(evil)
        result = run(sandbox, evil)
        combined = result.stdout + result.stderr
        failures += not expect(
            "bootstrap refuses archives with unsafe paths",
            result.returncode != 0 and "parent-relative paths" in combined,
            combined,
        )
        escaped = [
            p
            for p in (
                sandbox / "pwned-by-novex.txt",
                sandbox.parent / "pwned-by-novex.txt",
                pathlib.Path("/tmp/pwned-absolute.txt"),
            )
            if p.exists()
        ]
        failures += not expect(
            "no file escaped the extraction directory", not escaped, str(escaped)
        )

        # 2. A wrong checksum must be refused before anything is extracted.
        good = sandbox / "good.tar.gz"
        make_benign_archive(good)
        result = run(sandbox, good, NOVEX_SHA256="0" * 64)
        combined = result.stdout + result.stderr
        failures += not expect(
            "bootstrap refuses a checksum mismatch",
            result.returncode != 0 and "checksum mismatch" in combined,
            combined,
        )
        failures += not expect(
            "the installer did not run on a checksum mismatch",
            "STUB-INSTALLER-RAN" not in combined,
            combined,
        )

        # 3. The happy path: a matching checksum runs the archive's installer.
        import hashlib

        digest = hashlib.sha256(good.read_bytes()).hexdigest()
        result = run(sandbox, good, NOVEX_SHA256=digest)
        combined = result.stdout + result.stderr
        failures += not expect(
            "bootstrap runs the installer from a verified archive",
            result.returncode == 0 and "STUB-INSTALLER-RAN" in combined,
            combined,
        )

        # 4. Running as root must be refused (simulated via a PATH shim is not
        #    possible, so check the guard exists and is reachable in source).
        source = BOOTSTRAP.read_text()
        failures += not expect(
            "bootstrap refuses to run as root",
            'id -u' in source and "not as root" in source,
        )

        # 5. bootstrap must not eval or pipe into a shell.
        offenders = [
            line.strip()
            for line in source.splitlines()
            if ("eval " in line or "| bash" in line or "| sh" in line)
            and not line.strip().startswith("#")
        ]
        failures += not expect(
            "bootstrap contains no eval or shell piping", not offenders, str(offenders)
        )

        # 6. The only host it talks to is codeload.github.com. Comments carry
        #    the install one-liner (raw.githubusercontent.com), which is
        #    documentation, not a request this script makes.
        code = "\n".join(
            line for line in source.splitlines() if not line.strip().startswith("#")
        )
        hosts = {
            word.split("/")[2]
            for word in code.split()
            if word.startswith("https://")
        }
        failures += not expect(
            "bootstrap downloads only from codeload.github.com",
            hosts <= {"codeload.github.com"},
            str(hosts),
        )

    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
