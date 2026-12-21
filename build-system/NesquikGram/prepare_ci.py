"""Small, checked compatibility changes in the disposable GitHub runner only."""
import os
from pathlib import Path
import platform
import re
import subprocess


def adapt_reserved_regions(root):
    # With the older SDK use Telegram's pre-iOS-27.1 fallback in both places.
    # This leaves the native implementation intact on the pinned Xcode 27.1.
    for filename in ("ReservedArea.swift", "WindowContent.swift"):
        path = root / "submodules/Display/Source" / filename
        source = path.read_text()
        updated, count = re.subn(
            r"#if targetEnvironment\(macCatalyst\)(?=\n\s*// Catalyst: UIView\.reservedRegions\(kind:\))",
            "#if targetEnvironment(macCatalyst) || os(iOS)",
            source,
        )
        if count != 1:
            raise RuntimeError(f"Unexpected reserved-region guard in {path}")
        path.write_text(updated)


def prepare(root):
    if os.environ.get("GITHUB_ACTIONS") != "true" or platform.system() != "Darwin":
        raise RuntimeError("Only supported in the ephemeral macOS checkout")
    sdk = subprocess.check_output(["xcrun", "--sdk", "iphoneos", "--show-sdk-version"], text=True).strip()
    options = ["build --keep_going"]
    if tuple(map(int, sdk.split(".")[:2])) < (27, 1):
        adapt_reserved_regions(root)
    if os.getenv("NG_DISK_CACHE"):
        # Distinct from --repository_cache. This stores only the outputs of
        # Bazel actions, keyed by their complete commands and input digests.
        cache = Path(os.environ["NG_DISK_CACHE"])
        cache.mkdir(exist_ok=True, parents=True)
        options.append(f"build --disk_cache={cache}")
    with (root / ".bazelrc").open("a") as out:
        out.write("\n" + "\n".join(options) + "\n")
    print("Configured simulator-independent device build for iOS SDK", sdk)


if __name__ == "__main__":
    prepare(Path.cwd())
