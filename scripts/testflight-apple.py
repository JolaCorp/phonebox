#!/usr/bin/env python3
"""Test, archive, verify, and upload PhoneBox iOS and macOS apps to App Store Connect TestFlight."""

from __future__ import annotations

import argparse
import hashlib
import os
import plistlib
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

TEAM_ID = "7H64C3G53A"
BUNDLE_ID = "io.binteca.phonebox"
AUTHORIZED_MODELS = ("Mac17,9", "Mac17,14")
SYSTEM_BIN_DIRS = ("/usr/bin", "/bin", "/usr/sbin", "/sbin")
VERSION_RE = re.compile(r"^\d+(\.\d+){0,2}$")
MACHO_MAGICS = {
    b"\xfe\xed\xfa\xce",
    b"\xce\xfa\xed\xfe",
    b"\xfe\xed\xfa\xcf",
    b"\xcf\xfa\xed\xfe",
    b"\xca\xfe\xba\xbe",
    b"\xbe\xba\xfe\xca",
}


def system_first_env(base_env: dict[str, str] | None = None) -> dict[str, str]:
    """Ensure Apple's /usr/bin tools (notably rsync) precede Homebrew overrides."""
    env = dict(os.environ if base_env is None else base_env)
    existing = [p for p in env.get("PATH", "").split(os.pathsep) if p]
    ordered: list[str] = []
    for entry in (*SYSTEM_BIN_DIRS, *existing):
        if entry not in ordered:
            ordered.append(entry)
    env["PATH"] = os.pathsep.join(ordered)
    return env


def run(cmd: list[str], *, cwd: Path | None = None, capture: bool = False, env: dict[str, str] | None = None) -> str:
    print("+", " ".join(cmd), flush=True)
    if capture:
        proc = subprocess.run(cmd, cwd=cwd, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if proc.stdout:
            print(proc.stdout, end="", flush=True)
        if proc.returncode != 0:
            raise subprocess.CalledProcessError(proc.returncode, cmd, proc.stdout)
        return proc.stdout
    subprocess.run(cmd, cwd=cwd, env=env, check=True)
    return ""


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def verify_host() -> str:
    hw_model = subprocess.check_output(["sysctl", "-n", "hw.model"], text=True).strip()
    if hw_model not in AUTHORIZED_MODELS:
        raise RuntimeError(f"Expected macOS Apple Silicon build host {AUTHORIZED_MODELS}, found {hw_model}")
    return hw_model


def git_revision(repo_root: Path) -> tuple[str, bool]:
    sha = subprocess.check_output(["git", "-C", str(repo_root), "rev-parse", "HEAD"], text=True).strip()
    dirty = bool(subprocess.check_output(["git", "-C", str(repo_root), "status", "--porcelain"], text=True).strip())
    return sha, dirty


def validate_version_arg(value: str | None, label: str) -> str | None:
    if value is None:
        return None
    if not VERSION_RE.match(value):
        raise ValueError(f"Invalid {label} {value!r}: expected digits separated by at most two dots (e.g. '1' or '0.1.0')")
    return value


def check_xctest_output(out: str, suite_label: str) -> tuple[int, int]:
    matches = re.findall(
        r"Executed (\d+) tests?, with (?:(\d+) tests? skipped and )?(\d+) failures?(?: \((\d+) unexpected\))?",
        out,
    )
    if not matches:
        raise RuntimeError(f"{suite_label} test output missing XCTest summary")
    total = max(int(m[0]) for m in matches)
    failures = sum(int(m[2]) for m in matches)
    unexpected = sum(int(m[3] or 0) for m in matches)
    if total <= 0 or failures != 0 or unexpected != 0:
        raise RuntimeError(
            f"{suite_label} tests failed ({total} tests, {failures} failures, {unexpected} unexpected)"
        )
    return total, failures


def is_macho_file(path: Path) -> bool:
    try:
        with path.open("rb") as f:
            magic = f.read(4)
        return magic in MACHO_MAGICS
    except OSError:
        return False


def verify_privacy_manifest(privacy_path: Path) -> None:
    if not privacy_path.is_file():
        raise RuntimeError(f"Missing PrivacyInfo.xcprivacy: {privacy_path}")
    with privacy_path.open("rb") as f:
        manifest = plistlib.load(f)
    api_types = manifest.get("NSPrivacyAccessedAPITypes") or []
    user_defaults_reasons: set[str] = set()
    for entry in api_types:
        if entry.get("NSPrivacyAccessedAPIType") == "NSPrivacyAccessedAPICategoryUserDefaults":
            user_defaults_reasons.update(entry.get("NSPrivacyAccessedAPITypeReasons") or [])
    if "CA92.1" not in user_defaults_reasons:
        raise RuntimeError(
            f"{privacy_path} missing NSPrivacyAccessedAPICategoryUserDefaults reason CA92.1"
        )


def verify_app_bundle(
    platform: str,
    archive_path: Path,
    repo_root: Path,
    *,
    expected_version: str | None = None,
    expected_build: str | None = None,
) -> dict[str, str]:
    app_path = archive_path / "Products" / "Applications" / "PhoneBox.app"
    if not app_path.is_dir():
        raise RuntimeError(f"Missing archived app bundle: {app_path}")

    dsym_path = archive_path / "dSYMs" / "PhoneBox.app.dSYM"
    if not dsym_path.is_dir():
        raise RuntimeError(f"Missing dSYM bundle in archive (required for uploadSymbols=true): {dsym_path}")

    run(["codesign", "--verify", "--deep", "--strict", "--verbose=2", str(app_path)])

    if platform == "ios":
        plist_path = app_path / "Info.plist"
        privacy_path = app_path / "PrivacyInfo.xcprivacy"
        binary_path = app_path / "PhoneBox"
        www_index = app_path / "www" / "index.html"
        panel_shim = app_path / "PanelShim.js"
        if not www_index.is_file():
            raise RuntimeError(f"Missing bundled PhoneBox web panel: {www_index}")
        if not panel_shim.is_file():
            raise RuntimeError(f"Missing PanelShim.js in iOS bundle: {panel_shim}")
        icon_src = repo_root / "ios" / "PhoneBox" / "PhoneBox" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"
        icon_meta = subprocess.check_output(["sips", "-g", "pixelWidth", "-g", "pixelHeight", "-g", "hasAlpha", str(icon_src)], text=True)
        if "pixelWidth: 1024" not in icon_meta or "pixelHeight: 1024" not in icon_meta or "hasAlpha: no" not in icon_meta:
            raise RuntimeError(f"iOS AppIcon-1024.png must be 1024x1024 with no alpha channel:\n{icon_meta}")
    else:
        plist_path = app_path / "Contents" / "Info.plist"
        privacy_path = app_path / "Contents" / "Resources" / "PrivacyInfo.xcprivacy"
        binary_path = app_path / "Contents" / "MacOS" / "PhoneBox"
        resources_dir = app_path / "Contents" / "Resources"
        if not (resources_dir / "AppIcon.icns").is_file():
            raise RuntimeError(f"Missing macOS AppIcon.icns in archive: {resources_dir / 'AppIcon.icns'}")
        embedded_agent_dir = resources_dir / "agent"
        if embedded_agent_dir.exists():
            raise RuntimeError(f"Sandboxed TestFlight macOS bundle must not contain Resources/agent: {embedded_agent_dir}")
        for res_file in resources_dir.rglob("*"):
            if res_file.is_file() and is_macho_file(res_file):
                raise RuntimeError(f"Sandboxed TestFlight macOS bundle contains unexpected Mach-O in Resources: {res_file}")

        ent_xml = subprocess.check_output(
            ["codesign", "-d", "--entitlements", "-", "--xml", str(app_path)],
            stderr=subprocess.DEVNULL,
        )
        ent = plistlib.loads(ent_xml)
        for key in (
            "com.apple.security.app-sandbox",
            "com.apple.security.network.client",
            "com.apple.security.files.user-selected.read-only",
            "com.apple.security.files.bookmarks.app-scope",
        ):
            if ent.get(key) is not True:
                raise RuntimeError(f"macOS archive missing {key}=true")
        if ent.get("com.apple.security.cs.disable-library-validation") is True:
            raise RuntimeError("macOS archive must not set com.apple.security.cs.disable-library-validation")

    verify_privacy_manifest(privacy_path)
    if not binary_path.is_file():
        raise RuntimeError(f"Missing executable in {app_path}: {binary_path}")

    archs = subprocess.check_output(["lipo", "-archs", str(binary_path)], text=True).strip().split()
    if "arm64" not in archs:
        raise RuntimeError(f"Expected arm64 architecture in {binary_path}, found {archs}")

    with plist_path.open("rb") as f:
        info = plistlib.load(f)
    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        raise RuntimeError(f"Unexpected CFBundleIdentifier: {info.get('CFBundleIdentifier')} != {BUNDLE_ID}")
    if info.get("ITSAppUsesNonExemptEncryption") is not False:
        raise RuntimeError("Info.plist missing ITSAppUsesNonExemptEncryption=false")

    version = str(info.get("CFBundleShortVersionString", ""))
    build = str(info.get("CFBundleVersion", ""))
    if not VERSION_RE.match(version):
        raise RuntimeError(f"Invalid CFBundleShortVersionString in archive: {version!r}")
    if not VERSION_RE.match(build):
        raise RuntimeError(f"Invalid CFBundleVersion in archive: {build!r}")
    if expected_version is not None and version != expected_version:
        raise RuntimeError(f"Archived CFBundleShortVersionString {version!r} != requested {expected_version!r}")
    if expected_build is not None and build != expected_build:
        raise RuntimeError(f"Archived CFBundleVersion {build!r} != requested {expected_build!r}")

    if platform == "ios":
        for key in ("NSCameraUsageDescription", "NSLocalNetworkUsageDescription"):
            if not str(info.get(key, "")).strip():
                raise RuntimeError(f"iOS Info.plist missing {key}")
    else:
        if not str(info.get("LSApplicationCategoryType", "")).strip():
            raise RuntimeError("macOS Info.plist missing LSApplicationCategoryType")
        ats = info.get("NSAppTransportSecurity") or {}
        if ats.get("NSAllowsLocalNetworking") is not True:
            raise RuntimeError("macOS Info.plist missing NSAppTransportSecurity.NSAllowsLocalNetworking=true")

    return {
        "platform": platform,
        "bundle_id": str(info["CFBundleIdentifier"]),
        "version": version,
        "build": build,
        "archs": ",".join(archs),
        "archive": str(archive_path),
        "binary": str(binary_path),
        "binary_sha256": sha256_file(binary_path),
    }


def verify_local_export(
    platform: str,
    archive_path: Path,
    build_root: Path,
    *,
    expected_version: str | None = None,
    expected_build: str | None = None,
) -> None:
    export_dir = build_root / "verify-export"
    export_plist = build_root / "ExportOptions-VerifyLocal.plist"
    if export_dir.exists():
        shutil.rmtree(export_dir)
    with export_plist.open("wb") as f:
        plistlib.dump(
            {
                "method": "app-store-connect",
                "destination": "export",
                "signingStyle": "automatic",
                "teamID": TEAM_ID,
                "manageAppVersionAndBuildNumber": False,
                "uploadSymbols": True,
            },
            f,
        )
    try:
        run(
            [
                "xcodebuild",
                "-exportArchive",
                "-archivePath",
                str(archive_path),
                "-exportPath",
                str(export_dir),
                "-exportOptionsPlist",
                str(export_plist),
                "-allowProvisioningUpdates",
            ],
            env=system_first_env(),
        )
        if platform == "ios":
            ipa = export_dir / "PhoneBox.ipa"
            if not ipa.is_file():
                raise RuntimeError(f"Missing exported iOS IPA: {ipa}")
            unpack = export_dir / "unpacked"
            with zipfile.ZipFile(ipa) as zf:
                zf.extractall(unpack)
            app = unpack / "Payload" / "PhoneBox.app"
            run(["codesign", "--verify", "--deep", "--strict", str(app)])
            if not (app / "embedded.mobileprovision").is_file():
                raise RuntimeError("Exported iOS IPA missing embedded.mobileprovision")
            with (app / "Info.plist").open("rb") as f:
                exported_info = plistlib.load(f)
            if exported_info.get("CFBundleIdentifier") != BUNDLE_ID:
                raise RuntimeError(f"Exported iOS CFBundleIdentifier mismatch: {exported_info.get('CFBundleIdentifier')!r}")
            if expected_version is not None and str(exported_info.get("CFBundleShortVersionString", "")) != expected_version:
                raise RuntimeError(
                    f"Exported iOS CFBundleShortVersionString {exported_info.get('CFBundleShortVersionString')!r} != {expected_version!r}"
                )
            if expected_build is not None and str(exported_info.get("CFBundleVersion", "")) != expected_build:
                raise RuntimeError(
                    f"Exported iOS CFBundleVersion {exported_info.get('CFBundleVersion')!r} != {expected_build!r}"
                )
            ent_xml = subprocess.check_output(
                ["codesign", "-d", "--entitlements", "-", "--xml", str(app)],
                stderr=subprocess.DEVNULL,
            )
            ent = plistlib.loads(ent_xml)
            if ent.get("application-identifier") != f"{TEAM_ID}.{BUNDLE_ID}":
                raise RuntimeError(f"Unexpected iOS exported application-identifier: {ent.get('application-identifier')}")
            if ent.get("beta-reports-active") is not True:
                raise RuntimeError("Exported iOS IPA missing beta-reports-active=true (TestFlight entitlement)")
            if ent.get("get-task-allow") is not False:
                raise RuntimeError(f"Exported iOS IPA must set get-task-allow=false, got {ent.get('get-task-allow')!r}")
        else:
            pkg = export_dir / "PhoneBox.pkg"
            if not pkg.is_file():
                raise RuntimeError(f"Missing exported macOS PKG: {pkg}")
            run(["pkgutil", "--check-signature", str(pkg)])
            unpack = export_dir / "unpacked"
            run(["pkgutil", "--expand-full", str(pkg), str(unpack)])
            apps = list(unpack.rglob("PhoneBox.app"))
            if len(apps) != 1:
                raise RuntimeError(f"Expected 1 PhoneBox.app inside PhoneBox.pkg, found {len(apps)}")
            app = apps[0]
            run(["codesign", "--verify", "--deep", "--strict", str(app)])
            if not (app / "Contents" / "embedded.provisionprofile").is_file():
                raise RuntimeError("Exported macOS app inside PhoneBox.pkg missing embedded.provisionprofile")
            with (app / "Contents" / "Info.plist").open("rb") as f:
                exported_info = plistlib.load(f)
            if exported_info.get("CFBundleIdentifier") != BUNDLE_ID:
                raise RuntimeError(f"Exported macOS CFBundleIdentifier mismatch: {exported_info.get('CFBundleIdentifier')!r}")
            if expected_version is not None and str(exported_info.get("CFBundleShortVersionString", "")) != expected_version:
                raise RuntimeError(
                    f"Exported macOS CFBundleShortVersionString {exported_info.get('CFBundleShortVersionString')!r} != {expected_version!r}"
                )
            if expected_build is not None and str(exported_info.get("CFBundleVersion", "")) != expected_build:
                raise RuntimeError(
                    f"Exported macOS CFBundleVersion {exported_info.get('CFBundleVersion')!r} != {expected_build!r}"
                )
            ent_xml = subprocess.check_output(
                ["codesign", "-d", "--entitlements", "-", "--xml", str(app)],
                stderr=subprocess.DEVNULL,
            )
            ent = plistlib.loads(ent_xml)
            if ent.get("com.apple.application-identifier") != f"{TEAM_ID}.{BUNDLE_ID}":
                raise RuntimeError(
                    f"Unexpected macOS exported application-identifier: {ent.get('com.apple.application-identifier')}"
                )
            for key in (
                "com.apple.security.app-sandbox",
                "com.apple.security.network.client",
                "com.apple.security.files.user-selected.read-only",
                "com.apple.security.files.bookmarks.app-scope",
            ):
                if ent.get(key) is not True:
                    raise RuntimeError(f"Exported macOS app missing {key}=true")
            if ent.get("com.apple.security.cs.disable-library-validation") is True:
                raise RuntimeError("Exported macOS app must not set com.apple.security.cs.disable-library-validation")
    finally:
        export_plist.unlink(missing_ok=True)
        if export_dir.exists():
            shutil.rmtree(export_dir)
        for log in build_root.rglob("Packaging.log"):
            log.unlink(missing_ok=True)


def export_upload(archive_path: Path, export_plist: Path, build_root: Path) -> None:
    if not export_plist.is_file():
        raise RuntimeError(f"Missing export options plist: {export_plist}")
    export_dir = build_root / "export-testflight"
    if export_dir.exists():
        shutil.rmtree(export_dir)
    try:
        run(
            [
                "xcodebuild",
                "-exportArchive",
                "-archivePath",
                str(archive_path),
                "-exportPath",
                str(export_dir),
                "-exportOptionsPlist",
                str(export_plist),
                "-allowProvisioningUpdates",
            ],
            env=system_first_env(),
        )
    finally:
        if export_dir.exists():
            shutil.rmtree(export_dir)
        for log in build_root.rglob("Packaging.log"):
            log.unlink(missing_ok=True)


def build_ios(
    repo_root: Path,
    *,
    skip_tests: bool,
    verify_export: bool,
    upload: bool,
    marketing_version: str | None,
    build_number: str | None,
) -> dict[str, str]:
    ios_dir = repo_root / "ios" / "PhoneBox"
    build_root = ios_dir / "build.noindex"
    build_root.mkdir(parents=True, exist_ok=True)

    stale_indexed = ios_dir / "build"
    if stale_indexed.exists():
        shutil.rmtree(stale_indexed)

    if not skip_tests:
        out = run(["swift", "test", "--package-path", str(ios_dir / "PhoneBoxKit")], capture=True)
        check_xctest_output(out, "PhoneBoxKit")

    run(["xcodegen", "generate"], cwd=ios_dir)

    archive_path = build_root / "PhoneBox.xcarchive"
    if archive_path.exists():
        shutil.rmtree(archive_path)

    archive_cmd = [
        "xcodebuild",
        "archive",
        "-project",
        str(ios_dir / "PhoneBox.xcodeproj"),
        "-scheme",
        "PhoneBox",
        "-configuration",
        "Release",
        "-destination",
        "generic/platform=iOS",
        "-derivedDataPath",
        str(build_root / "DerivedData"),
        "-archivePath",
        str(archive_path),
        f"DEVELOPMENT_TEAM={TEAM_ID}",
        "-allowProvisioningUpdates",
    ]
    if marketing_version is not None:
        archive_cmd.append(f"MARKETING_VERSION={marketing_version}")
    if build_number is not None:
        archive_cmd.append(f"CURRENT_PROJECT_VERSION={build_number}")
    run(archive_cmd)

    receipt = verify_app_bundle(
        "ios",
        archive_path,
        repo_root,
        expected_version=marketing_version,
        expected_build=build_number,
    )
    if verify_export:
        verify_local_export(
            "ios",
            archive_path,
            build_root,
            expected_version=receipt["version"],
            expected_build=receipt["build"],
        )
    if upload:
        export_upload(archive_path, ios_dir / "ExportOptions-TestFlight.plist", build_root)
    return receipt


def build_macos(
    repo_root: Path,
    *,
    skip_tests: bool,
    verify_export: bool,
    upload: bool,
    marketing_version: str | None,
    build_number: str | None,
) -> dict[str, str]:
    mac_dir = repo_root / "macos" / "PhoneBox"
    build_root = mac_dir / "build.noindex"
    build_root.mkdir(parents=True, exist_ok=True)

    stale_indexed = mac_dir / "build"
    if stale_indexed.exists():
        shutil.rmtree(stale_indexed)

    run(["xcodegen", "generate"], cwd=mac_dir)

    if not skip_tests:
        out = run(
            [
                "xcodebuild",
                "test",
                "-project",
                str(mac_dir / "PhoneBox.xcodeproj"),
                "-scheme",
                "PhoneBox",
                "-destination",
                "platform=macOS,arch=arm64",
                "-derivedDataPath",
                str(build_root / "DerivedDataTest"),
                f"DEVELOPMENT_TEAM={TEAM_ID}",
                "-allowProvisioningUpdates",
            ],
            capture=True,
        )
        check_xctest_output(out, "macOS PhoneBoxTests")

    archive_path = build_root / "PhoneBox.xcarchive"
    if archive_path.exists():
        shutil.rmtree(archive_path)

    archive_cmd = [
        "xcodebuild",
        "archive",
        "-project",
        str(mac_dir / "PhoneBox.xcodeproj"),
        "-scheme",
        "PhoneBox",
        "-configuration",
        "Release",
        "-destination",
        "generic/platform=macOS",
        "-derivedDataPath",
        str(build_root / "DerivedData"),
        "-archivePath",
        str(archive_path),
        f"DEVELOPMENT_TEAM={TEAM_ID}",
        "-allowProvisioningUpdates",
    ]
    if marketing_version is not None:
        archive_cmd.append(f"MARKETING_VERSION={marketing_version}")
    if build_number is not None:
        archive_cmd.append(f"CURRENT_PROJECT_VERSION={build_number}")
    run(archive_cmd)

    receipt = verify_app_bundle(
        "macos",
        archive_path,
        repo_root,
        expected_version=marketing_version,
        expected_build=build_number,
    )
    if verify_export:
        verify_local_export(
            "macos",
            archive_path,
            build_root,
            expected_version=receipt["version"],
            expected_build=receipt["build"],
        )
    if upload:
        export_upload(archive_path, mac_dir / "ExportOptions-TestFlight.plist", build_root)
    return receipt


def main() -> None:
    parser = argparse.ArgumentParser(description="Build, test, archive, and upload PhoneBox iOS & macOS to TestFlight.")
    parser.add_argument("--platform", choices=("ios", "macos", "both"), default="both")
    parser.add_argument("--build-number", help="Override CFBundleVersion / CURRENT_PROJECT_VERSION (e.g. 2).")
    parser.add_argument("--marketing-version", help="Override CFBundleShortVersionString / MARKETING_VERSION (e.g. 0.1.0).")
    parser.add_argument(
        "--verify-export",
        action="store_true",
        help="Run a local app-store-connect export (.ipa/.pkg), verify distribution signatures and entitlements, then clean up.",
    )
    parser.add_argument("--upload", action="store_true", help="Upload signed archives to App Store Connect TestFlight.")
    parser.add_argument(
        "--allow-dirty",
        action="store_true",
        help="Allow --upload from a dirty git working tree (discouraged; breaks commit-to-build provenance).",
    )
    parser.add_argument("--skip-tests", action="store_true", help="Skip unit tests.")
    args = parser.parse_args()

    marketing_version = validate_version_arg(args.marketing_version, "--marketing-version")
    build_number = validate_version_arg(args.build_number, "--build-number")

    hw_model = verify_host()
    repo_root = Path(__file__).resolve().parent.parent
    commit, dirty = git_revision(repo_root)
    rev_label = f"{commit}-dirty" if dirty else commit
    print(f"Host: {hw_model} | Team: {TEAM_ID} | Bundle: {BUNDLE_ID} | Commit: {rev_label}", flush=True)

    if args.upload and dirty and not args.allow_dirty:
        raise RuntimeError(
            "Refusing --upload from a dirty git working tree so the uploaded build maps to an exact commit SHA. "
            "Commit your changes first, or pass --allow-dirty to override."
        )

    receipts: list[dict[str, str]] = []
    if args.platform in ("ios", "both"):
        receipts.append(
            build_ios(
                repo_root,
                skip_tests=args.skip_tests,
                verify_export=args.verify_export,
                upload=args.upload,
                marketing_version=marketing_version,
                build_number=build_number,
            )
        )
    if args.platform in ("macos", "both"):
        receipts.append(
            build_macos(
                repo_root,
                skip_tests=args.skip_tests,
                verify_export=args.verify_export,
                upload=args.upload,
                marketing_version=marketing_version,
                build_number=build_number,
            )
        )

    print("\n=== PhoneBox Apple Archive Summary ===", flush=True)
    for r in receipts:
        print(
            f"[{r['platform']}] {r['bundle_id']} {r['version']} ({r['build']}) archs={r['archs']} "
            f"binary_sha256={r['binary_sha256']} archive={r['archive']}",
            flush=True,
        )


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
