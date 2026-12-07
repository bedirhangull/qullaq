#!/usr/bin/env bash
# Shared build entry point for CI, releases and local `make` targets.
#
#   scripts/ci-build.sh test      generate project, build + run unit tests (Debug)
#   scripts/ci-build.sh release   build Release, package build/dist/Qullaq.zip + Qullaq.dmg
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
    sign_app "$DIST/Qullaq.app"

    log "Packaging zip"
    ditto -c -k --keepParent "$DIST/Qullaq.app" "$DIST/Qullaq.zip"
    notarize "$DIST/Qullaq.zip"
    if [[ -n "${NOTARY_APPLE_ID:-}" && -n "${SIGN_IDENTITY:-}" ]]; then
        xcrun stapler staple "$DIST/Qullaq.app" || true
        rm -f "$DIST/Qullaq.zip"
        ditto -c -k --keepParent "$DIST/Qullaq.app" "$DIST/Qullaq.zip"
    fi

    log "Packaging dmg"
    local stage="$BUILD_DIR/dmg-stage"
    rm -rf "$stage"
    mkdir -p "$stage"
    cp -R "$DIST/Qullaq.app" "$stage/"
    ln -s /Applications "$stage/Applications"
    hdiutil create -volname "qullaq" -srcfolder "$stage" -ov -format UDZO "$DIST/Qullaq.dmg" >/dev/null
    rm -rf "$stage"
    if [[ -n "${SIGN_IDENTITY:-}" ]]; then
        codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DIST/Qullaq.dmg"
        notarize "$DIST/Qullaq.dmg"
        [[ -n "${NOTARY_APPLE_ID:-}" ]] && xcrun stapler staple "$DIST/Qullaq.dmg" || true
    fi

    marketing_version >"$DIST/VERSION"
    log "Artifacts in $DIST"
    ls -lh "$DIST"
}

case "$MODE" in
    test) run_tests ;;
    release) build_release ;;
    version) marketing_version ;;
    *) echo "usage: $0 test|release|version" >&2; exit 2 ;;
esac
