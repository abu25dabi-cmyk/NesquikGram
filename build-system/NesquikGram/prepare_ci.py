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


def adapt_older_sdk(root):
    # iOS 27 introduced the phone-number SIM plan API. The older SDK cannot
    # type-check the implementation; retain an explicit unavailable diagnostic.
    sim_plan = root / "submodules/DebugSettingsUI/Sources/SimPlanStatusCheck.swift"
    text = sim_plan.read_text()
    if "CTCellularPlanStatusAuthorization" not in text or "func presentSimPlanStatusCheck(context:" not in text:
        raise RuntimeError("Unexpected SIM plan diagnostic source")
    sim_plan.write_text("""import Foundation
import UIKit
import Display
import ComponentFlow
import AccountContext
import AlertComponent

func presentSimPlanStatusCheck(context: AccountContext, present: @escaping (ViewController) -> Void) {
    present(AlertScreen(context: context, content: [
        AnyComponentWithIdentity(id: "title", component: AnyComponent(AlertTitleComponent(title: "SIM Plan Check"))),
        AnyComponentWithIdentity(id: "text", component: AnyComponent(AlertTextComponent(content: .plain("SIM Plan Check is unavailable in this build's iOS SDK."))))
    ], actions: [.init(title: "OK", type: .default)]))
}
""")

    # The iOS 26 SDK does not have ScreenCaptureKit. Swift already uses
    # canImport(ScreenCaptureKit) and compiles the older fallback; remove
    # only the unconditional device linker entry on SDKs without it.
    calls_build = root / "submodules/TelegramCallsUI/BUILD"
    text = calls_build.read_text()
    marker = '"-Wl,-weak_framework,ScreenCaptureKit"'
    if text.count(marker) != 1:
        raise RuntimeError("Unexpected ScreenCaptureKit link flags")
    calls_build.write_text(text.replace(marker, "", 1))

    # Swift 6.3.3 crashed in CopyPropagation in this initializer under Xcode
    # 26.6 (CI run 18). Disable optimization only for the affected function.
    share = root / "submodules/TelegramUI/Components/ShareScreen/Sources/ShareScreen.swift"
    text = share.read_text()
    marker = "    public init(context: AccountContext, subject: Subject, externalShare: Bool = true,"
    if text.count(marker) != 1:
        raise RuntimeError("Unexpected ShareScreen initializer")
    share.write_text(text.replace(marker, "    @_optimize(none)\n" + marker, 1))


def intel_tools(root):
    # These are host executables. Keep the upstream release versions and
    # arm64 device target, use the x86_64 assets with GitHub release digests.
    module = root / "MODULE.bazel"
    text = module.read_text()
    for old, new, count in [
        ("lean-4.34.1-darwin_aarch64", "lean-4.34.1-darwin", 2),
        ("65f22a4f047738ec742667b3247e836a86ebf06eabc12655c3dee00637e37866",
         "c2fee70250444e46c1106a27bddfef948d1e563eef431eaac05bb946b2f73d3a", 1),
        ("wasi-sdk-33.0-arm64-macos", "wasi-sdk-33.0-x86_64-macos", 2),
        ("85c997a2665ead91673b5bb88b7d0df3fc8900df3bfa244f720d478187bbdc78",
         "18f3f201ba9734e6a4455b0b6410690395a55e9ffa9f6f5066f66083a94b93b3", 1),
    ]:
        if text.count(old) != count:
            raise RuntimeError(f"Unexpected toolchain declaration: {old}")
        text = text.replace(old, new)
    module.write_text(text)


def prepare(root):
    if os.environ.get("GITHUB_ACTIONS") != "true" or platform.system() != "Darwin":
        raise RuntimeError("Only supported in the ephemeral macOS checkout")
    sdk = subprocess.check_output(["xcrun", "--sdk", "iphoneos", "--show-sdk-version"], text=True).strip()
    if platform.machine() == "x86_64":
        intel_tools(root)
    if os.getenv("MODE") == "ipa" and subprocess.run(["xcrun", "metal", "-v"]).returncode:
        for attempt in range(3):
            subprocess.run(["xcodebuild", "-downloadComponent", "MetalToolchain"], timeout=480)
            if subprocess.run(["xcrun", "metal", "-v"]).returncode == 0:
                break
        else:
            raise RuntimeError("The Xcode Metal component is unavailable")
    options = ["build --keep_going"]
    if tuple(map(int, sdk.split(".")[:2])) < (27, 1):
        adapt_reserved_regions(root)
    if tuple(map(int, sdk.split(".")[:2])) < (27, 0):
        adapt_older_sdk(root)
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
