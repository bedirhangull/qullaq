<div align="center">
  <img src="Qullaq/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" height="128" alt="Qullaq">
  <h1>Qullaq</h1>
  <p><b>MacBook çentiğinde yaşayan, toplantıları yerelde dinleyen ve Linear görevlerine bağlayan mor kulak.</b></p>
  <p><i>A notch-native AI meeting note taker: local Whisper transcription, Claude analysis, Linear task context.</i></p>
</div>

---

Qullaq ("kulak"), [Granola](https://granola.ai) ve [Cluely](https://cluely.com) tarzı bir toplantı not
alıcısıdır; ama pencere yerine **MacBook çentiğinde** durur. Toplantıya girdiğini anlar, sesi
**Mac'inde Whisper ile** yazıya döker, toplantı bitince metni parçalar ve **Linear'daki görevlerinle
ilgili** kararları, gereksinimleri, açık soruları ve aksiyonları çıkarır. Böylece görevin üzerinde
daha çok hâkimiyetin olur.

## Ne yapar

- **Çentikte yaşar.** Kapalıyken donanım çentiğiyle birleşir; kayıt sırasında yanlarda mor bir nokta ve
  dalga formu görünür. Tıkla / üzerine gel → panel açılır.
- **Toplantıyı tanır ("meete girdim").** Takvimdeki toplantı başlarken ya da başka bir uygulama
  (Zoom, Meet, Teams…) mikrofonu açınca çentik "Sara ile toplantı — dinleyeyim mi?" diye sorar.
- **İki yönlü dinler.** *Toplantıyı dinle*: mikrofon (**Ben**) + sistem sesi (**Karşı taraf**,
  Core Audio process tap). *Ortamı dinle*: yalnızca mikrofon — yüz yüze toplantılar için.
- **Yerel Whisper.** [WhisperKit](https://github.com/argmaxinc/WhisperKit) ile Core ML üzerinde
  `large-v3 turbo` (varsayılan). Ses Mac'inden çıkmaz.
- **Claude ile bağlam.** Oturum bitince transkript parçalanır (map), her parça Linear görevlerinle
  eşleştirilir, sonra birleştirilir (reduce): görev başına özet, kararlar, gereksinimler, açık sorular,
  aksiyonlar ve alıntılar + yeni görev önerileri.
- **Linear'a geri yazar (sen onaylarsan).** Görev bağlamını tek tıkla issue'ya yorum olarak ekler;
  önerilen görevi issue olarak açar.

## Mimari

Kullanıcının çizdiği akışın kod karşılığı:

```
 ┌──────────────┬──────────────────────┬────────────────────────┐
 │ Calendar sync│  Claude login        │  Linear login (OAuth)  │   ← Ayarlar / bağlantılar
 │ EventKit     │  Claude Code CLI     │  OAuth PKCE (loopback) │
 │              │  veya API anahtarı   │  veya kişisel anahtar  │
 └──────┬───────┴──────────┬───────────┴───────────┬────────────┘
        │                  │                       │
        ▼                  │                       │
 "meete girdim" algılama   │                       │
 (takvim + mikrofon kullanımı) ──▶ çentik sorar    │
        │                                          │
        ▼                                          │
 input + output dinleme ──▶ SpeechChunker (VAD) ──▶ WhisperKit (yerel) ──▶ text
 (mikrofon=Ben, sistem sesi=Karşı taraf)                                   │
 [Ortamı dinle butonu: yalnızca mikrofon]                                  │
        │                                                                  ▼
        ▼                                                       canlı transkript (çentik)
   session bitti
        │
        ▼
 metni ilk başta parçala (TranscriptChunker)
        │
        ▼
 tasklerle related olduğunu çıkart (TaskContextExtractor, Claude map → reduce)
        │
        ▼
 görev başına bağlam ─▶ (onayla) Linear yorumu / yeni issue
```

| Klasör | İçerik |
| --- | --- |
| `Qullaq/App` | Giriş noktası, `AppDelegate`, servislerin sahibi `AppEnvironment` |
| `Qullaq/Notch` | Çentik paneli, geometri, fare izleme (Claude Island'dan uyarlandı) |
| `Qullaq/Theme` | Mor tema tokenları (`Q.purple`, `Q.gradient`, yaylar) |
| `Qullaq/Audio` | Mikrofon, sistem sesi (Core Audio tap), mikrofon kullanım izleyicisi |
| `Qullaq/Transcription` | VAD parçalayıcı, WhisperKit motoru, model yöneticisi, canlı transkript |
| `Qullaq/Meeting` | Modeller, `MeetingRecorder` (durum makinesi), toplantı izleyici |
| `Qullaq/Calendar` | EventKit servisi |
| `Qullaq/Integrations/Linear` | OAuth/kişisel anahtar, GraphQL istemcisi |
| `Qullaq/Integrations/Claude` | Claude Code CLI ve Claude API sağlayıcıları |
| `Qullaq/Intelligence` | Transkript parçalama, görev bağlamı çıkarımı, Linear yorum biçimi |
| `Qullaq/Storage` | Oturum deposu, Keychain, ayarlar |
| `Qullaq/UI` | Çentik ekranları (ana, canlı, işleniyor, oturum, geçmiş, ayarlar) |

## Kurulum (geliştirme)

Gereksinimler: Apple Silicon Mac, macOS 15+, Xcode 26, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/bedirhangull/qullaq.git && cd qullaq
cp Configs/Local.xcconfig.example Configs/Local.xcconfig   # DEVELOPMENT_TEAM'i doldur
make run        # xcodegen + Debug build + çalıştır
```

Diğer komutlar: `make open` (Xcode'da aç), `make test`, `make release` (build/dist altında DMG + zip),
`make logs`, `make reset-permissions`, `make icon`. Hepsi için `make help`.

> `Configs/Local.xcconfig` git'e girmez. Takım ayarlanmazsa uygulama ad-hoc imzalanır ve macOS her
> derlemeden sonra mikrofon / sistem sesi iznini yeniden sorar.

### İzinler

| İzin | Neden | Ne zaman |
| --- | --- | --- |
| Mikrofon | Senin sesin (**Ben**) | İlk dinlemede |
| Sistem sesi kaydı | Karşı taraf (**Karşı taraf**) — Core Audio process tap | İlk *Toplantıyı dinle*'de |
| Takvim | Toplantı başlığı, saat, katılımcılar | Ayarlar → Takvim |

İzinler karıştıysa: `make reset-permissions`.

### Claude girişi

İki yol (Ayarlar → Claude):

1. **Claude Code girişi (varsayılan).** Resmî `claude` CLI'ı çağrılır; mevcut Claude girişin kullanılır.
   Giriş yoksa *Giriş yap* butonu Terminal'de `claude auth login` açar. Çağrılar `--safe-mode`,
   MCP'siz ve araçsız yapılır; böylece istek küçük kalır.
2. **API anahtarı.** Anthropic Console anahtarı Keychain'e kaydedilir; istekler doğrudan
   `api.anthropic.com/v1/messages`'a gider (varsayılan model `claude-opus-5-5`, structured output).

### Linear girişi

- **OAuth (önerilen):** Linear → Settings → API → *OAuth applications* → yeni uygulama.
  - Callback URL: `http://localhost:53682/callback`
  - Kapsamlar: `read`, `comments:create`, `issues:create`
  - Client ID'yi Qullaq Ayarlar → Linear'a yapıştır (PKCE kullanılır; gerekirse client secret
    Keychain'e kaydedilir).
- **Kişisel API anahtarı:** Linear → Settings → API → *Personal API keys*. Hızlı deneme için.

Qullaq, toplantı katılımcılarının e-postalarıyla eşleşen Linear kullanıcılarının aktif görevlerini de
aday listesine ekler ("Sara ile meet" → Sara'nın görevleri). Ayarlardan kapatılabilir.

## Gizlilik

- Ses **hiçbir zaman** Mac'ten çıkmaz; Whisper yerelde çalışır, ses dosyası saklanmaz.
- Claude'a yalnızca **metin** (transkript, toplantı başlığı/katılımcılar, görev başlık ve özetleri) gider.
- Oturumlar `~/Library/Application Support/Qullaq/Sessions` altında JSON + Markdown olarak durur.
- Token ve anahtarlar macOS Keychain'de (`com.qullaq.app`).
- Linear'a hiçbir şey kendiliğinden yazılmaz; her yorum / issue senin tıklamanla gider.
- Toplantıyı kaydetmeden önce katılımcıların onayını almak senin sorumluluğundadır.

## CI/CD

`feature/* → staging → main`. CI her PR'da ve push'ta derler + test eder; `staging` yeşilse sürekli
güncellenen bir **prerelease**, `main` yeşilse sürümlü **release** yayınlanır.
Ayrıntılar, imzalama secrets'ları ve dal koruması: [docs/BRANCHING.md](docs/BRANCHING.md).

## Claude Code ile geliştirme

Repo, Claude Code için hazır: [`CLAUDE.md`](CLAUDE.md) ve `.claude/skills/` altında proje skill'leri
(`qullaq-build-run`, `qullaq-notch-ui`, `qullaq-audio-pipeline`, `qullaq-linear-context`,
`qullaq-release`).

## Lisans ve teşekkürler

Projenin kendi lisansı henüz seçilmedi (repo sahibinin kararı); o zamana kadar tüm hakları saklıdır.

- Çentik penceresi altyapısı [Claude Island](https://github.com/farouqaldori/claude-island)'dan
  (Apache-2.0) uyarlandı — ayrıntılar [NOTICE](NOTICE) ve
  [third_party/claude-island-LICENSE.md](third_party/claude-island-LICENSE.md).
- [Notchi](https://github.com/sk-ruban/notchi) tasarım ilhamı (kod kopyalanmadı).
- [WhisperKit](https://github.com/argmaxinc/WhisperKit) (MIT) — yerel konuşma tanıma.
