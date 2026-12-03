# Dallar ve sürüm akışı / Branching & releases

```
feature/<kısa-ad> ──PR──▶ staging ──PR──▶ main
                           │               │
                           ▼               ▼
                 "staging" prerelease   v<sürüm>-build.<n> release
```

| Dal | Ne için | Ne yayınlanır |
| --- | --- | --- |
| `feature/*`, `fix/*` | Günlük iş. `staging`'den açılır. | Yayın yok; PR'da CI test eder ve DMG'yi **artifact** olarak ekler (30 gün). |
| `staging` | Birleşmiş, denenecek sürüm. | `staging` etiketli, sürekli üzerine yazılan GitHub **prerelease** (DMG + zip + SHA256SUMS). |
| `main` | Kullanıcıya giden sürüm. Yalnızca `staging → main` PR'ı ile güncellenir. | `v<MARKETING_VERSION>-build.<CI run>` etiketli, *latest* işaretli GitHub **release**. |

## Pipeline

```
push / PR ─▶ CI: Build & test ─▶ CI: Package DMG ─────────────▶ artifact qullaq-dist
                (Debug + XCTest)   (Release build, imza,          (Qullaq.dmg, Qullaq.zip,
                                    dmgbuild ile DMG, DMG'yi       SHA256SUMS.txt, VERSION,
                                    bağlayıp içindeki .app'i       BUILD_NUMBER, SIGNING)
                                    doğrula, checksum)                   │
                                                                         ▼ (yalnızca staging/main push'ları)
                                                 Release: artifact'ı indir, checksum'ı doğrula,
                                                 notları yaz, GitHub release'e DMG'yi ekle
```

- DMG bir kez, CI'da üretilir; Release workflow'u yeniden derlemez, CI'ın doğruladığı dosyayı yayınlar.
- DMG düzeni `scripts/dmg/settings.py` + `scripts/dmg/make-background.swift`: arka plan, ikon yerleri,
  Applications kısayolu, cilt ikonu. Yerelde: `make release` (ya da sadece yeniden paketlemek için `make dmg`).
- Son sürümün kalıcı indirme linki: `releases/latest/download/Qullaq.dmg`.

## Akış

1. `git switch staging && git pull && git switch -c feature/linear-yorum`
2. Değişiklik → `make test` → push → **`staging`'e** PR. CI (`.github/workflows/ci.yml`) derler ve testleri koşar.
3. PR birleşince `staging` üzerinde CI tekrar koşar; yeşilse `Release` workflow'u
   `staging` prerelease'ini yeniden oluşturur.
4. Sürüm zamanı: `Configs/Base.xcconfig` içinde `MARKETING_VERSION`'ı artır (staging'de),
   sonra `staging → main` PR'ı aç. Birleşince CI + Release `main` için sürüm yayınlar.

`Release` workflow'u `workflow_run` ile tetiklenir: yalnızca CI'ı geçen push'lar yayınlanır.
GitHub `workflow_run` tetikleyicisini **varsayılan daldaki** (main) workflow dosyasından okur;
bu yüzden `.github/workflows/` değişikliklerinin `main`'e ulaşması gerekir. Elle yayın için:
Actions → Release → *Run workflow* → `staging` veya `main` (istersen bir CI run id'si; boşsa o dalın
son yeşil CI push'u). Aynı etiket zaten varsa `main` yayını hiçbir şey yapmadan biter.

## İmzalama ve noterleme (opsiyonel)

Secrets yoksa uygulama **ad-hoc** imzalanır: indiren kişi ilk açılışta Sistem Ayarları → Gizlilik ve
Güvenlik → **Yine de Aç** demeli (release notları bunu yazar). Secrets PR build'lerine verilmez.
Developer ID imzası + noter için repo secrets:

| Secret | İçerik |
| --- | --- |
| `MACOS_CERT_P12_BASE64` | "Developer ID Application" sertifikası + anahtarı, `.p12`, `base64 -i cert.p12` |
| `MACOS_CERT_PASSWORD` | `.p12` parolası |
| `APPLE_TEAM_ID` | Takım ID'si (ör. `security find-certificate -c "Developer ID" -p \| openssl x509 -noout -subject` → `OU=`) |
| `NOTARY_APPLE_ID` | Noterleme yapan Apple ID e-postası |
| `NOTARY_PASSWORD` | O Apple ID için app-specific password |

```bash
gh secret set MACOS_CERT_P12_BASE64 < <(base64 -i DeveloperID.p12)
gh secret set MACOS_CERT_PASSWORD
gh secret set APPLE_TEAM_ID
gh secret set NOTARY_APPLE_ID
gh secret set NOTARY_PASSWORD
```

## Önerilen dal koruması

Bunları repo sahibi çalıştırır (bu dokümandaki komutlar kendiliğinden çalışmaz).
`Build & test` CI job'ının adıdır; ilk CI koşusundan sonra seçilebilir hâle gelir.

```bash
REPO=bedirhangull/qullaq

# staging: PR zorunlu, CI yeşil olmalı, force-push yok
gh api -X PUT "repos/$REPO/branches/staging/protection" --input - <<'JSON'
{
  "required_status_checks": { "strict": true, "contexts": ["Build & test"] },
  "enforce_admins": false,
  "required_pull_request_reviews": { "required_approving_review_count": 0 },
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false
}
JSON

# main: aynı kurallar + 1 onay
gh api -X PUT "repos/$REPO/branches/main/protection" --input - <<'JSON'
{
  "required_status_checks": { "strict": true, "contexts": ["Build & test"] },
  "enforce_admins": false,
  "required_pull_request_reviews": { "required_approving_review_count": 1 },
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false
}
JSON

# Varsayılan dal: main (workflow_run bunu kullanır). PR'ların staging'e açılması için
# katkıcılara bu dokümanı göster ya da staging'i varsayılan yapma — Release tetikleyicisi bozulur.
gh repo edit "$REPO" --default-branch main --delete-branch-on-merge
```
