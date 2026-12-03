---
name: qullaq-release
description: Ship Qullaq through the staging → main flow — CI, the rolling staging prerelease, versioned releases, version bumps, signing and notarization secrets. Use when cutting a release, when a GitHub Actions run fails, or when changing .github/workflows or scripts/ci-build.sh.
---

# Releasing Qullaq

Flow: `feature/*` → PR → `staging` → PR → `main` (details: `docs/BRANCHING.md`).

| Workflow | Trigger | Does |
| --- | --- | --- |
| `.github/workflows/ci.yml` | PR to `main`/`staging`, push to them | `scripts/ci-build.sh test` on `macos-26`, latest stable Xcode |
| `.github/workflows/release.yml` | `workflow_run` of CI succeeded on a push to `staging`/`main`; manual dispatch | `scripts/ci-build.sh release` → DMG + zip; `staging` → rolling prerelease tag `staging`; `main` → `v<MARKETING_VERSION>-build.<run>` |

`workflow_run` workflows are read from the default branch (`main`): workflow edits only take effect
for releases once they reach `main`.

## Cut a version

1. On `staging`: bump `MARKETING_VERSION` in `Configs/Base.xcconfig` (semver). `CURRENT_PROJECT_VERSION`
   is overridden in CI by the run number — leave it.
2. Push, let the staging prerelease build, smoke-test the DMG from the `staging` release
   (install, launch, mic + system audio permission prompts, one short session end-to-end).
3. `gh pr create --base main --head staging --title "Release X.Y.Z"`; merge when CI is green
   (the owner merges).
4. Watch: `gh run list --workflow Release --limit 3`, `gh run view <id> --log-failed`.
5. `gh release view v<X.Y.Z>-build.<n>` to confirm assets.

## Local release build

```bash
make release                                                 # ad-hoc, build/dist/Qullaq.{zip,dmg}
SIGN_IDENTITY="Developer ID Application: …" make release     # signed
```

## Signing / notarization (optional)

Without secrets the app is ad-hoc signed; users open it via right-click → Open the first time.
Secrets (`gh secret set …`): `MACOS_CERT_P12_BASE64` (Developer ID Application .p12, base64),
`MACOS_CERT_PASSWORD`, `APPLE_TEAM_ID`, `NOTARY_APPLE_ID`, `NOTARY_PASSWORD` (app-specific password).
The release job imports the cert into a temp keychain, signs with hardened runtime +
`Qullaq/Resources/Qullaq.entitlements`, notarizes zip and DMG with `notarytool --wait`, staples, and
deletes the keychain.

## When CI fails

- `gh run view <id> --log-failed` first.
- Package resolution errors: cache key is `project.yml` + `Package.resolved`; clear with
  `gh cache delete --all`, then `gh run rerun <id>`.
- Xcode version drift: CI uses `maxim-lobanov/setup-xcode@v1` `latest-stable` on `macos-26`;
  pin an exact `xcode-version` if a new Xcode breaks the build.
- Reproduce locally with `scripts/ci-build.sh test` after moving `Configs/Local.xcconfig` aside.
- Never "fix" CI by committing `Configs/Local.xcconfig` or a signing identity.
