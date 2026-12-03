#!/usr/bin/env bash
# Shared build entry point for CI, releases and local `make` targets.
#
#   scripts/ci-build.sh test      generate project, build + run unit tests (Debug)
#   scripts/ci-build.sh release   build Release, package build/dist/{Qullaq.dmg,Qullaq.zip,SHA256SUMS.txt}
#   scripts/ci-build.sh dmg       re-package build/dist/Qullaq.app into a DMG (no rebuild)
#   scripts/ci-build.sh verify    check build/dist/Qullaq.dmg mounts and holds a valid app
#
# The DMG is laid out with dmgbuild (scripts/dmg/settings.py): background, icon positions,
# Applications link and volume icon, written straight into the image without driving Finder,
# so it is the same on CI and locally. dmgbuild is installed into build/venv on first use;
# without Python/network it falls back to a plain hdiutil image.
#
# Env (all optional):
#   BUILD_NUMBER        CURRENT_PROJECT_VERSION override (CI passes the run number)
#   SIGN_IDENTITY       e.g. "Developer ID Application: Name (TEAMID)"; ad-hoc when empty
#   NOTARY_APPLE_ID, NOTARY_PASSWORD, APPLE_TEAM_ID   notarize + staple when all set
set -euo pipefail

MODE="${1:-test}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BUILD_DIR="$ROOT/build"
DERIVED="$BUILD_DIR/DerivedData"
PACKAGES="$BUILD_DIR/SourcePackages"
DIST="$BUILD_DIR/dist"
DMG_WORK="$BUILD_DIR/dmg"
VENV="$BUILD_DIR/venv"
DMGBUILD_VERSION="2.0.0"

log() { printf '\033[1;35m▶ %s\033[0m\n' "$*"; }

pretty() {
    if command -v xcbeautify >/dev/null 2>&1; then
        xcbeautify --quieter
    else
        cat
    fi
}

ensure_project() {
    if ! command -v xcodegen >/dev/null 2>&1; then
        log "Installing XcodeGen"
        brew install xcodegen
    fi
    log "Generating Qullaq.xcodeproj"
    xcodegen generate --quiet
}

marketing_version() {
    sed -n 's/^MARKETING_VERSION *= *//p' Configs/Base.xcconfig | head -1 | tr -d '[:space:]'
}

# CI has no signing identity: sign ad-hoc so the arm64 binary still launches.
COMMON_FLAGS=(
    -project Qullaq.xcodeproj
    -scheme Qullaq
    -destination "platform=macOS"
    -derivedDataPath "$DERIVED"
    -clonedSourcePackagesDirPath "$PACKAGES"
    -skipPackagePluginValidation
    -skipMacroValidation
    CODE_SIGN_IDENTITY=-
    CODE_SIGN_STYLE=Manual
    CODE_SIGNING_REQUIRED=NO
    DEVELOPMENT_TEAM=
)
if [[ -n "${BUILD_NUMBER:-}" ]]; then
    COMMON_FLAGS+=("CURRENT_PROJECT_VERSION=$BUILD_NUMBER")
fi

run_tests() {
    ensure_project
    log "Build + test (Debug)"
    xcodebuild "${COMMON_FLAGS[@]}" -configuration Debug build test | pretty
}

sign_app() {
    local app="$1"
    if [[ -z "${SIGN_IDENTITY:-}" ]]; then
        log "No SIGN_IDENTITY: keeping ad-hoc signature"
        return
    fi
    log "Signing with $SIGN_IDENTITY"
    codesign --force --deep --options runtime --timestamp \
        --entitlements Qullaq/Resources/Qullaq.entitlements \
        --sign "$SIGN_IDENTITY" "$app"
    codesign --verify --deep --strict --verbose=2 "$app"
}

notarize() {
    local file="$1"
    if [[ -z "${NOTARY_APPLE_ID:-}" || -z "${NOTARY_PASSWORD:-}" || -z "${APPLE_TEAM_ID:-}" || -z "${SIGN_IDENTITY:-}" ]]; then
        log "Notarization skipped (secrets not set)"
        return
    fi
    log "Notarizing $(basename "$file")"
    xcrun notarytool submit "$file" \
        --apple-id "$NOTARY_APPLE_ID" --password "$NOTARY_PASSWORD" --team-id "$APPLE_TEAM_ID" \
        --wait
}

build_release() {
    ensure_project
    log "Build Release $(marketing_version) (build ${BUILD_NUMBER:-local})"
    xcodebuild "${COMMON_FLAGS[@]}" -configuration Release build | pretty

    local app="$DERIVED/Build/Products/Release/Qullaq.app"
    [[ -d "$app" ]] || { echo "Qullaq.app not found at $app" >&2; exit 1; }

    rm -rf "$DIST"
    mkdir -p "$DIST"
    cp -R "$app" "$DIST/Qullaq.app"
    # Extended attributes (Finder info, provenance) on a bundle break strict signature checks.
    xattr -cr "$DIST/Qullaq.app"
    sign_app "$DIST/Qullaq.app"

    log "Packaging zip"
    ditto -c -k --keepParent "$DIST/Qullaq.app" "$DIST/Qullaq.zip"
    notarize "$DIST/Qullaq.zip"
    if [[ -n "${NOTARY_APPLE_ID:-}" && -n "${SIGN_IDENTITY:-}" ]]; then
        xcrun stapler staple "$DIST/Qullaq.app" || true
        rm -f "$DIST/Qullaq.zip"
        ditto -c -k --keepParent "$DIST/Qullaq.app" "$DIST/Qullaq.zip"
    fi

    package_dmg
    if [[ -n "${SIGN_IDENTITY:-}" ]]; then
        codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DIST/Qullaq.dmg"
        notarize "$DIST/Qullaq.dmg"
        [[ -n "${NOTARY_APPLE_ID:-}" ]] && xcrun stapler staple "$DIST/Qullaq.dmg" || true
    fi
    verify_dmg

    write_metadata
    log "Artifacts in $DIST"
    ls -lh "$DIST"
}

# Installs dmgbuild into build/venv once; prints its path, or nothing when unavailable.
dmgbuild_bin() {
    if [[ ! -x "$VENV/bin/dmgbuild" ]]; then
        command -v python3 >/dev/null 2>&1 || return 0
        log "Installing dmgbuild $DMGBUILD_VERSION into build/venv" >&2
        python3 -m venv "$VENV" >&2 && "$VENV/bin/pip" install --quiet --disable-pip-version-check \
            "dmgbuild==$DMGBUILD_VERSION" >&2 || { rm -rf "$VENV"; return 0; }
    fi
    echo "$VENV/bin/dmgbuild"
}

package_dmg() {
    local app="$DIST/Qullaq.app" dmg="$DIST/Qullaq.dmg"
    [[ -d "$app" ]] || { echo "No app at $app; run '$0 release' first" >&2; exit 1; }
    rm -f "$dmg"
    rm -rf "$DMG_WORK"
    mkdir -p "$DMG_WORK"

    log "Preparing DMG background and volume icon"
    swift "$ROOT/scripts/dmg/make-background.swift" "$DMG_WORK" >/dev/null
    local iconset="$DMG_WORK/Qullaq.iconset"
    mkdir -p "$iconset"
    cp "$ROOT"/Qullaq/Assets.xcassets/AppIcon.appiconset/icon_*.png "$iconset/"
    iconutil -c icns "$iconset" -o "$DMG_WORK/Qullaq.icns"

    local dmgbuild
    dmgbuild="$(dmgbuild_bin)"
    if [[ -n "$dmgbuild" ]]; then
        log "Packaging dmg (dmgbuild)"
        "$dmgbuild" -s "$ROOT/scripts/dmg/settings.py" \
            -D app="$app" \
            -D background="$DMG_WORK/background.png" \
            -D volume_icon="$DMG_WORK/Qullaq.icns" \
            "Qullaq" "$dmg"
    else
        log "Packaging dmg (plain hdiutil; dmgbuild unavailable)"
        local stage="$DMG_WORK/stage"
        mkdir -p "$stage"
        cp -R "$app" "$stage/"
        ln -s /Applications "$stage/Applications"
        hdiutil create -volname "Qullaq" -srcfolder "$stage" -ov -format ULFO "$dmg" >/dev/null
    fi
}

# Mounts the image read-only and checks it holds a launchable, correctly signed app.
verify_dmg() {
    local dmg="$DIST/Qullaq.dmg" mount
    log "Verifying $(basename "$dmg")"
    hdiutil verify "$dmg" >/dev/null
    mount="$(mktemp -d "$BUILD_DIR/verify.XXXXXX")"
    hdiutil attach "$dmg" -readonly -nobrowse -noautoopen -mountpoint "$mount" >/dev/null
    local status=0
    [[ -d "$mount/Qullaq.app" ]] || { echo "Qullaq.app missing from DMG" >&2; status=1; }
    [[ -L "$mount/Applications" ]] || { echo "Applications link missing from DMG" >&2; status=1; }
    if [[ $status -eq 0 ]]; then
        codesign --verify --deep --strict "$mount/Qullaq.app" || status=1
        local exe="$mount/Qullaq.app/Contents/MacOS/Qullaq"
        lipo -archs "$exe" | grep -q arm64 || { echo "DMG app is not arm64" >&2; status=1; }
        /usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$mount/Qullaq.app/Contents/Info.plist"
    fi
    hdiutil detach "$mount" -quiet || hdiutil detach "$mount" -force -quiet || true
    rmdir "$mount" 2>/dev/null || true
    return $status
}

# VERSION / BUILD_NUMBER / SIGNING describe the artifacts for the Release workflow;
# SHA256SUMS.txt ships with them.
write_metadata() {
    marketing_version >"$DIST/VERSION"
    echo "${BUILD_NUMBER:-local}" >"$DIST/BUILD_NUMBER"
    local signed=false notarized=false
    [[ -n "${SIGN_IDENTITY:-}" ]] && signed=true
    [[ -n "${SIGN_IDENTITY:-}" && -n "${NOTARY_APPLE_ID:-}" && -n "${NOTARY_PASSWORD:-}" && -n "${APPLE_TEAM_ID:-}" ]] && notarized=true
    printf 'signed=%s\nnotarized=%s\n' "$signed" "$notarized" >"$DIST/SIGNING"
    (cd "$DIST" && shasum -a 256 Qullaq.dmg Qullaq.zip >SHA256SUMS.txt)

    if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
        {
            echo "### Qullaq $(cat "$DIST/VERSION") (build $(cat "$DIST/BUILD_NUMBER"))"
            echo
            echo "| File | Size | SHA-256 |"
            echo "| --- | --- | --- |"
            for file in Qullaq.dmg Qullaq.zip; do
                echo "| \`$file\` | $(du -h "$DIST/$file" | cut -f1) | \`$(shasum -a 256 "$DIST/$file" | cut -d' ' -f1)\` |"
            done
            echo
            echo "Signed: $signed · Notarized: $notarized"
        } >>"$GITHUB_STEP_SUMMARY"
    fi
}

case "$MODE" in
    test) run_tests ;;
    release) build_release ;;
    dmg) package_dmg && verify_dmg && write_metadata ;;
    verify) verify_dmg ;;
    version) marketing_version ;;
    *) echo "usage: $0 test|release|dmg|verify|version" >&2; exit 2 ;;
esac
