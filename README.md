<div align="center">

# Estetik3D

### Fotoğraftan kişiye özgü, dokulu 3D kafa ve milimetrik burun simülasyonu

Telefonla çekilmiş birkaç fotoğraftan (isteğe bağlı kısa video ile) **kişinin kendisine benzeyen, kendi ten dokusu
giydirilmiş bir 3D kafa** üretir. Burun 12 araçla **mm / derece** cinsinden düzenlenir, sonuç standart görünümlerde
**öncesi / sonrası** olarak karşılaştırılır.

![Python](https://img.shields.io/badge/Python-3.11%2B-3776AB?logo=python&logoColor=white)
![PyTorch](https://img.shields.io/badge/PyTorch-2.7%2B%20cu128-EE4C2C?logo=pytorch&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-backend-009688?logo=fastapi&logoColor=white)
![three.js](https://img.shields.io/badge/three.js-0.187-000000?logo=threedotjs&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-GPU-2496ED?logo=docker&logoColor=white)
![KVKK](https://img.shields.io/badge/KVKK-yerel%20%C3%A7al%C4%B1%C5%9F%C4%B1r-2ea44f)

Marmara Bölgesi Yapay Zekâ Hackathonu (5–6 Aralık 2026, Pro Sicht iş birliği) için geliştirildi.

</div>

> **Gizlilik ilk sırada.** Tüm modeller bu bilgisayarda çalışır, sunucu yalnız `127.0.0.1`'e bağlanır.
> Fotoğraflar, videolar ve üretilen modeller hiçbir dış sunucuya gönderilmez, repoya ya da Docker imajına girmez.

![Arayüz, ön görünüm](docs/gorseller/arayuz_on.jpg)

| Sağ profil | Öncesi / sonrası |
|---|---|
| ![Sağ profil](docs/gorseller/arayuz_profil.jpg) | ![Öncesi ve sonrası](docs/gorseller/oncesi_sonrasi.jpg) |
| **Ölçümler (mm / derece)** | **Değişen bölgenin haritası** |
| ![Ölçümler](docs/gorseller/olcumler.jpg) | ![Fark haritası](docs/gorseller/fark_haritasi.jpg) |

<sub>Görüntüler uygulamanın kendi ekranıdır: 6 telefon fotoğrafı ve kısa bir videodan üretilen gerçek bir model.
Yüz, sahibinin izniyle paylaşılmıştır; kaynak fotoğraflar ve model dosyası depoda yoktur.</sub>

---

## İçindekiler

1. [Ne yapar?](#1-ne-yapar)
2. [Hızlı başlangıç](#2-hızlı-başlangıç): [Docker](#21-docker-önerilen) · [Windows](#22-windows-powershell) · [macOS / Linux](#23-macos--linux) · [FLAME dosyaları](#24-flame-dosyaları-elle-indirilir)
3. [Kullanım](#3-kullanım)
4. [Mimari](#4-mimari)
5. [Klasör yapısı](#5-klasör-yapısı)
6. [HTTP API](#6-http-api)
7. [Özellik listesi (F1–F19)](#7-özellik-listesi-f1f19)
8. [Performans](#8-performans)
9. [Modeller ve lisanslar](#9-modeller-ve-lisanslar)
10. [Kişisel veriler (KVKK)](#10-kişisel-veriler-kvkk)
11. [Testler ve doğrulama](#11-testler-ve-doğrulama)
12. [Bilinen sınırlar](#12-bilinen-sınırlar)

Ayrıntılı teknik anlatım: **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** · Denenen / bırakılan yollar ve
ölçümler: [docs/notlar.md](docs/notlar.md)

---

## 1. Ne yapar?

```
 3 fotoğraf (ön, ±45°)          ┌──────────────────────────────┐        Tarayıcıda dokulu 3D kafa
 + isteğe bağlı ±90°, alt  ───▶ │  Kalite → FLAME fit → Burun  │ ───▶   12 burun aracı (mm / derece)
 + isteğe bağlı 5–10 sn video   │  → Doku → GLB  (yerel GPU)   │        öncesi / sonrası, pafta, ZIP
                                └──────────────────────────────┘
```

| | |
|---|---|
| **Kişiye özgü geometri** | FLAME 2023 Open yüz modeli, çok açılı yüz noktalarıyla oturtulur; burun ayrıca silüet ve yüz bölütlemesiyle ince ayarlanır. Ortalama burun kullanılmaz. |
| **Gerçek doku** | Kişinin kendi fotoğrafları UV haritasına izdüşürülür (z-buffer görünürlük, renk eşitleme, çok bantlı harmanlama). Çene altı fotoğrafı verilirse çene altı ve boyun da gerçek dokuyla kaplanır. |
| **Milimetrik araçlar** | 12 burun aracı; kaydırıcıdaki değer modelde birebir o kadar mm / derece değişimdir (göz bebekleri arası 63 mm kalibrasyonu). |
| **Karşılaştırma** | 6 sabit kamera, yan yana, perde, ölçüm çizgileri, mm fark haritası, fotoğraf üzerinde simülasyon, PNG / PDF pafta. |
| **Çok kişi** | Kişi 1 → 2 → 3 kuyruğu, GPU'da sırayla; her oturum `sessions/<kişi>/<zaman>/` altında saklanır. |

---

## 2. Hızlı başlangıç

### 2.1 Docker (önerilen)

**Gerekenler:** Docker Desktop (Windows'ta WSL2 arka ucu) veya Docker Engine + **NVIDIA Container Toolkit**,
güncel NVIDIA sürücüsü (RTX 50 serisi için ≥ 570).

```bash
git clone https://github.com/Kadirduyan/3DEstetik.git
cd 3DEstetik

# 1) FLAME dosyalarını ./assets/flame/ altına koyun (bkz. 2.4) — lisansı gereği imaja konmaz
# 2a) Hazır imajı Docker Hub'dan indirip başlat (derleme gerekmez)
docker compose pull
docker compose up

# 2b) ...ya da imajı kendiniz derleyin
docker compose up --build
```

Tarayıcıda **http://127.0.0.1:8000** adresini açın.

Hazır imaj: [`kadirdyn/estetik3d`](https://hub.docker.com/r/kadirdyn/estetik3d) (~14 GB, PyTorch + CUDA 12.8 dahil;
FLAME, VGGT ağırlıkları ve kişisel veri içermez).

İlk açılışta konteyner ([docker/entrypoint.sh](docker/entrypoint.sh)):
1. **LaMa** ve isteğe bağlı **VGGT-1B** (~5 GB) ağırlıklarını indirir; adlandırılmış volume'larda kalır,
   sonraki açılışlarda inmez (MediaPipe / BiSeNet zaten repoda),
2. FLAME dosyalarını denetler; varsa kendi UV açılımımızı üretir (`tools/make_uv.py`, ~2 sn),
3. ortam kontrolünü (`tools/check_env.py`) yazdırır ve sunucuyu başlatır.

| Ayar | Nerede | Açıklama |
|---|---|---|
| `DOWNLOAD_VGGT: "0"` | `docker-compose.yml` | VGGT-1B (ticari olmayan lisans, ~5 GB) indirilmez; akış onsuz çalışır |
| `./assets/flame` | volume | FLAME dosyaları (yalnız sizin makinenizde) |
| `./sessions` | volume | Üretilen modeller ana makinede kalır |
| `127.0.0.1:8000:8000` | port | Yalnız bu bilgisayardan erişilir (ağdaki cihazlar bağlanamaz) |
| `TORCH_INDEX_URL` | build arg | Farklı CUDA sürümü: `docker compose build --build-arg TORCH_INDEX_URL=https://download.pytorch.org/whl/cu126` |

GPU'nun konteynerde göründüğünü doğrulamak için:
```bash
docker compose exec estetik3d python -c "import torch; print(torch.cuda.is_available(), torch.cuda.get_device_name(0))"
```

> GPU yoksa `docker-compose.yml` içindeki `deploy:` bloğunu silin; akış CPU'da çalışır (çok daha yavaş).

> **`CERTIFICATE_VERIFY_FAILED` hatası mı?** Kurumsal proxy veya antivirüs HTTPS taraması (Avast, Kaspersky,
> Zscaler…) olan ağlarda, o ağın kök sertifikasını `docker/certs/*.crt` olarak koyun
> ([docker/certs/README.md](docker/certs/README.md)). Sertifika yalnız derlemede bağlanır, **imaja yazılmaz**.

Docker ile test edildi (RTX 5070 Laptop, VGGT'siz): 5 fotoğraftan dokulu model ~57 sn.

### 2.2 Windows (PowerShell)

Önkoşul: Python 3.11 veya [uv](https://github.com/astral-sh/uv), Git, NVIDIA sürücüsü.

```powershell
git clone https://github.com/Kadirduyan/3DEstetik.git
cd 3DEstetik
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\setup_env.ps1        # .venv + PyTorch cu128 + bağımlılıklar + VGGT kodu + model dosyaları
.\scripts\run.ps1              # http://127.0.0.1:8000
```

### 2.3 macOS / Linux

```bash
git clone https://github.com/Kadirduyan/3DEstetik.git
cd 3DEstetik
bash scripts/setup_mac.sh      # .venv (Python 3.12) + PyTorch + bağımlılıklar + modeller
bash scripts/run.sh            # http://127.0.0.1:8000   (farklı port: PORT=8001 bash scripts/run.sh)
```

Cihaz otomatik seçilir: NVIDIA → `cuda`, Apple Silicon → `mps`, yoksa `cpu`. Zorlamak için: `BURUN3D_DEVICE=cpu`.

### 2.4 FLAME dosyaları (elle indirilir)

FLAME lisansı dosyaların yeniden dağıtılmasına izin vermez; bu yüzden repoda ve Docker imajında **yoktur**.

1. [flame.is.tue.mpg.de](https://flame.is.tue.mpg.de) adresinde kayıt olun.
2. Şu dosyaları `assets/flame/` altına koyun (alt klasörlerde de bulunur):
   - `flame2023_Open.pkl` (FLAME 2023 Open paketi)
   - `FLAME_masks.pkl`
   - `mediapipe_landmark_embedding.npz`
3. UV açılımını üretin (Docker bunu kendisi yapar):
   ```bash
   .venv/bin/python tools/make_uv.py          # Windows: .venv\Scripts\python.exe tools\make_uv.py
   ```
4. Kurulumu doğrulayın: `python tools/check_env.py`

---

## 3. Kullanım

1. **Kişi seçin** (üst bar). `+` ile yeni kişi ekleyin, `×` ile kaldırın.
2. **Fotoğrafları yükleyin.** Hepsini (ve varsa videoyu) toplu yükleme alanına bırakın; açılar otomatik bulunur.
   İsterseniz açılara elle yerleştirin.

   | Alan | Zorunlu | İpucu |
   |---|---|---|
   | Ön 0°, Sağ 45°, Sol 45° | **Evet** | Gözlüksüz, alın açık, nötr ifade |
   | Sağ / Sol profil 90° | Hayır | Burun silüetini güçlendirir |
   | **Alt (çene altı)** | Hayır | Telefonu çenenin altına tutun, başınızı hafifçe kaldırın; çene altı + boyun dokusu |
   | Video 5–10 sn | Hayır | Baş yavaşça sağdan sola; en net kareler seçilir |

3. **3D modeli oluşturun.** Uygunsuz fotoğrafta anlaşılır Türkçe uyarı çıkar; "Yine de devam et" ile sürdürülebilir.
4. **Düzenleyin.** 12 kaydırıcı; araç seçilince kamera referans görünüme döner. Geri al (Ctrl+Z) / Sıfırla.
5. **Karşılaştırın.** Ön / ±45° / ±90° / Alt · Tek / Yan yana / Perde · Ölçümler · Fark haritası · Fotoğraf üzerinde.
6. **İndirin.** Teslim paketi (ZIP): düzenlenmemiş GLB, `changes.json`, düzenlenmiş GLB, pafta PDF / PNG.

Arayüzsüz üretim: `python tools/run_folder.py <fotoğraf_klasörü> --person kisi1`

![Fotoğraf yükleme ekranı](docs/gorseller/yukleme.jpg)

---

## 4. Mimari

### 4.1 Sistem

```mermaid
flowchart LR
    subgraph Browser["Tarayıcı — frontend/ (derlemesiz ES modülleri)"]
        UP["upload.js<br/>yükleme + açı atama"]
        VW["viewer.js<br/>three.js görüntüleyici"]
        TL["tools.js<br/>12 burun aracı"]
        PF["pafta.js · zip.js<br/>PNG/PDF · teslim paketi"]
        PS["photosim.js<br/>fotoğraf üzerinde"]
    end

    subgraph Server["FastAPI — backend/app (127.0.0.1)"]
        API["main.py<br/>REST uçları"]
        Q["jobs.py<br/>iş kuyruğu, GPU'da sırayla"]
        P["pipeline/run.py<br/>model üretim akışı"]
        M[("Isınmış modeller<br/>MediaPipe · BiSeNet · FLAME<br/>VGGT · LaMa")]
    end

    S[("sessions/kişi/zaman/<br/>model.glb · texture.jpg<br/>meta.json · changes.json")]

    UP -- "POST /api/assign, /api/jobs" --> API
    API --> Q --> P
    P <--> M
    P --> S
    VW -- "GET /api/jobs/id, /api/sessions/..." --> API
    API --> S
    TL --> VW
    PF --> VW
    PS --> VW
```

### 4.2 Model üretim akışı

```mermaid
flowchart TD
    A["Fotoğraflar + video"] --> B["1 · Kalite kontrol<br/>quality.py"]
    B -->|"açılar: ön, ±45, ±90, alt"| C["2 · Video kare seçimi<br/>video.py"]
    C --> D["3 · Bölütleme<br/>seg.py · face_parse.py"]
    D --> E["4 · FLAME kaba oturtma<br/>flame.py · fit.py · camera.py"]
    E --> F{"5 · VGGT<br/>RMS < 3,5 mm?"}
    F -- evet --> G["VGGT noktaları burun<br/>derinlik kaybına eklenir"]
    F -- hayır --> H["VGGT atlanır"]
    G --> I["6 · Burun ince ayarı<br/>nose_fit.py"]
    H --> I
    I --> J["7 · Kulak + saç<br/>ear_fit.py · hair.py"]
    J --> K["8 · Hizalama<br/>align.py"]
    K --> L["9 · Alt kamera bulma<br/>bottom_cam.py (alt foto varsa)"]
    L --> M["10 · GPU doku pişirme<br/>texture.py · raster.py"]
    M --> N["11 · Çıktı<br/>export.py · validate.py"]
    N --> O[("model.glb + meta.json")]
    O -.-> P["Fotoğraf üzerinde<br/>photosim.py · lama.py"]
```

| # | Aşama | Modül | Ne yapar |
|---|---|---|---|
| 1 | Kalite kontrol | `quality.py` | MediaPipe 478 nokta + dönüşüm matrisi → yaw / pitch; Laplacian bulanıklık, ışık, kadraj, ifade. Fotoğrafları açılara dağıtır; alttan çekimi yüz bölütleme oranlarıyla tanır |
| 2 | Video | `video.py` | Her 3. kare → keskinlik + yaw → en net, en farklı açılı 4–6 kare |
| 3 | Bölütleme | `seg.py`, `face_parse.py` | Selfie Multiclass (saç / ten / beden / arka plan) + BiSeNet (19 yüz bölgesi: burun, dudak, kulak…) |
| 4 | Kaba oturtma | `flame.py`, `fit.py`, `camera.py`, `profile_cam.py` | FLAME 2023 Open; çok açılı landmark kaybıyla şekil, ifade ve kamera pozları birlikte (fp32) |
| 5 | Güçlendirici | `vggt_stage.py` | VGGT-1B (bf16, ≤10 kare, 518 px) nokta bulutu; kalite kapısından geçerse burun derinliğine katkı, geçmezse atlanır |
| 6 | Burun ince ayarı | `nose_fit.py` | Yalnız FLAME burun maskesi köşeleri; landmark + profil silüeti + VGGT, Laplacian düzenlemeli |
| 7 | Kulak, saç | `ear_fit.py`, `hair.py` | Kulak düzeltmesi, saç rengi ve hacmi |
| 8 | Hizalama | `align.py` | Göz çizgisi yatay, orta çizgi dikey |
| 9 | Alt kamera | `bottom_cam.py` | Çene altı fotoğrafının kamerası: kafa silüeti + burun + dudak IoU skoru; kaba ızgara + iki ince arama |
| 10 | Doku | `texture.py`, `raster.py` | UV texel → 3D → her görüntüye izdüşüm, z-buffer, cos^k ağırlık, renk eşitleme, çok bantlı harmanlama (GPU) |
| 11 | Çıktı | `export.py`, `validate.py`, `render.py`, `pafta.py` | Dokulu GLB + `meta.json` (bölge ağırlıkları, ölçüm noktaları, ölçek), doğrulama görselleri |
| + | Fotoğraf üzerinde | `photosim.py`, `lama.py` | Düzenlenen burun kişinin kendi fotoğraf kamerasından çizilir; açılan arka plan LaMa ile doldurulur |

Her aşamanın ayrıntısı, kayıp fonksiyonları ve tasarım kararları: **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**.

### 4.3 Burun araçları

Araçlar `backend/app/nose/regions.py` içinde FLAME topolojisinde tanımlı bölgeler ve yumuşak geçiş ağırlıklarıdır;
tarayıcıda (`frontend/js/tools.js`) köşe tamponunda gerçek zamanlı uygulanır. Simetriktir (eğrilik düzeltme hariç),
yırtılma / katlanma testlerinden geçer.

| Temel (F6) | Aralık | Ek (F14) | Aralık |
|---|---|---|---|
| Sırt kemeri | −4 / +2 mm | Kök | ±3 mm |
| Uç çıkıklığı | ±4 mm | Uzunluk | ±5 mm |
| Uç kalkıklığı | ±15° | Delikler arası köprü | ±3 mm |
| Uç genişliği | −3 / +1 mm | Kanat açıklığı | ±2 mm |
| Kanat tabanı genişliği | −4 / +2 mm | Eğrilik düzeltme | %0–100 |
| Sırt genişliği | ±2 mm | Uç üstü çukurluğu | ±2 mm |

**Birimler:** FLAME metre birimindedir (1 mm = 0,001). Mutlak ölçek göz bebekleri arası ~63 mm varsayımıyla kalibre edilir.

### 4.4 Teknoloji yığını

| Katman | Seçim | Neden |
|---|---|---|
| Sunucu | FastAPI + uvicorn | Asenkron yükleme, tek süreçte ısınmış modeller |
| Hesaplama | PyTorch (CUDA / MPS / CPU) | FLAME fit fp32, VGGT bf16; RTX 50 (sm_120) için cu128 |
| Rasterizasyon | NumPy / OpenCV / PyTorch | pytorch3d / nvdiffrast yok: Windows + Blackwell derleme riski |
| Yüz analizi | MediaPipe, BiSeNet | Hafif, yerel, açık lisanslı |
| Arayüz | Derlemesiz ES modülleri + three.js | Node / derleme adımı yok, sunucu doğrudan sunar |
| Dağıtım | Docker + NVIDIA Container Toolkit | Tek komutla kurulum, ağırlıklar volume'da |

---

## 5. Klasör yapısı

```
3DEstetik/
├── backend/app/
│   ├── main.py                FastAPI uygulaması, REST uçları, statik arayüz
│   ├── jobs.py                iş kuyruğu (GPU'da sırayla, ilerleme bildirimi)
│   ├── config.py              yollar, cihaz seçimi (cuda / mps / cpu)
│   ├── pipeline/              model üretim aşamaları (bkz. 4.2)
│   │   ├── run.py             akışın orkestrasyonu
│   │   ├── quality.py         kalite kontrol + açı atama
│   │   ├── fit.py             FLAME oturtma
│   │   ├── nose_fit.py        burun ince ayarı
│   │   ├── vggt_stage.py      VGGT güçlendirici
│   │   ├── bottom_cam.py      çene altı kamerası
│   │   ├── texture.py         GPU doku pişirme
│   │   ├── export.py          GLB + meta.json
│   │   └── …                  seg, face_parse, hair, align, photosim, lama, pafta, validate
│   └── nose/                  burun bölgeleri, araç tabanları, profil ölçüm noktaları
├── frontend/
│   ├── index.html
│   ├── css/app.css
│   ├── js/                    main · viewer · tools · upload · pafta · photosim · zip · api
│   └── vendor/three/          three.js 0.187 (yalnız kullanılan dosyalar)
├── assets/
│   ├── mediapipe/             Face Landmarker, Selfie Multiclass, BiSeNet (repoda)
│   ├── flame/                 ⛔ repoda yok: elle indirilir (lisans)
│   ├── vggt/                  ⛔ repoda yok: indirilir (~5 GB, ticari değil)
│   └── lama/                  ⛔ repoda yok: indirilir
├── third_party/
│   ├── face_parsing/          FaceXlib BiSeNet kodu (MIT)
│   └── vggt/                  ⛔ kurulumda klonlanır
├── tools/                     model indirme, UV üretimi, testler, ölçüm ve görselleştirme betikleri
├── scripts/                   setup_env.ps1 · run.ps1 (Windows) · setup_mac.sh · run.sh
├── docker/entrypoint.sh       konteyner açılışı (model indirme → FLAME / UV → sunucu)
├── Dockerfile
├── docker-compose.yml
├── docs/
│   ├── ARCHITECTURE.md        teknik mimari
│   ├── gorseller/             README ekran görüntüleri
│   ├── notlar.md              denenen yollar, ölçümler, jüri notları
│   └── sunum/                 sunum ve konuşmacı notları
├── sessions/                  ⛔ repoda yok: üretilen modeller (KVKK)
├── requirements.txt
└── CLAUDE.md                  geliştirme kuralları
```

---

## 6. HTTP API

Tüm uçlar `http://127.0.0.1:8000` altındadır; arayüz `/` adresinden sunulur.

| Yöntem | Uç | Açıklama |
|---|---|---|
| `GET` | `/api/health` | Sunucu, cihaz ve model durumu |
| `POST` | `/api/check` | Fotoğrafları kalite kontrolünden geçirir (multipart: `front`, `right45`, `left45`, `right90`, `left90`, `bottom`) |
| `POST` | `/api/assign` | Toplu yüklenen fotoğrafların (`files`) açılarını otomatik bulur |
| `POST` | `/api/jobs` | Model üretim işi başlatır (`person`, `force`, açı alanları, `video`, `files`) |
| `GET` | `/api/jobs` · `/api/jobs/{id}` | Kuyruk / iş durumu, aşama ve süre |
| `GET` | `/api/jobs/{id}/files/{yol}` | İşin çıktı dosyaları (GLB, doku, meta) |
| `GET` | `/api/models` | Kayıtlı oturumlar |
| `GET` | `/api/sessions/{yol}` | Kayıtlı oturum dosyası |
| `POST` | `/api/sessions/{yol}/exports` | Arayüzden indirilen dosyanın kopyasını oturuma yazar |

```mermaid
sequenceDiagram
    participant T as Tarayıcı
    participant A as FastAPI
    participant K as İş kuyruğu
    participant P as pipeline/run.py
    T->>A: POST /api/assign (toplu fotoğraflar)
    A-->>T: açı atamaları + uyarılar
    T->>A: POST /api/jobs (kişi, fotoğraflar)
    A->>K: işi sıraya ekle
    K->>P: run_head()
    loop her aşama
        T->>A: GET /api/jobs/{id}
        A-->>T: aşama, ilerleme, geçen süre
    end
    P-->>K: model.glb + meta.json
    T->>A: GET /api/jobs/{id}/files/model.glb
    A-->>T: dokulu GLB
```

---

## 7. Özellik listesi (F1–F19)

| Kod | Gereksinim | Uygulamada |
|---|---|---|
| F1 | Üç fotoğraf yükleme | Toplu yükleme (açı otomatik) + elle yerleştirme alanları, örnek poz çizimleri; ±90°, **alt** ve video alanı |
| F2 | Anlaşılır uyarı | Yüz yok, bulanık, karanlık / parlak, kesik kadraj, açık ağız; eksik açı ("Yine de devam et") |
| F3 | Kişiye özgü 3D kafa | Çok açılı FLAME fit + burun ince ayarı |
| F4 | Fotoğraftan doku | UV izdüşüm, görünürlük, renk eşitleme, çok bantlı harmanlama |
| F5 | Döndürme / yakınlaştırma | three.js OrbitControls (fare + dokunma) |
| F6 | 6 temel araç | Sırt kemeri, uç çıkıklığı, uç kalkıklığı, uç genişliği, kanat tabanı, sırt genişliği |
| F7 | Referans görünüm | Araç seçilince kamera yumuşakça döner |
| F8, F9 | Yan yana, perde | Aynı kamera; sürüklenebilir perde |
| F10 | 6 standart görünüm | Ön, ±45°, ±90°, alt |
| F11 | Geri al, sıfırla | Ctrl+Z ve Sıfırla |
| F12 | Dışa aktarma | Düzenlenmemiş / düzenlenmiş GLB, `changes.json`, teslim paketi ZIP |
| F13 | Videodan model | Net kare seçimi; `video_used`, `video_frames_used` |
| F14 | 6 ek araç | Kök, uzunluk, köprü, kanat açıklığı, eğrilik (%), uç üstü çukurluğu |
| F15 | Ölçüm çizgileri | Nazofrontal ve nazolabial açı, uç çıkıklığı, uzunluk, genişlikler, orta çizgi sapması |
| F16 | mm fark haritası | Köşe farkı, mm ölçekli renk lejantı |
| F17 | Pafta | 6 görünüm, öncesi / sonrası, değerler: PNG / PDF |
| F18 | Süre göstergesi | Üst barda canlı sayaç |
| F19 | Mobil uyum | Telefon / tablet düzeni |

---

## 8. Performans

ASUS TUF A16 (Ryzen 9 8940HX, RTX 5070 Laptop 8 GB, sm_120), 3–5 fotoğraf:

| Ölçüm | Değer |
|---|---|
| Model üretim süresi (Kişi 1 / Kişi 2, VGGT'siz) | ~20 sn / ~19 sn |
| VGGT + video + alt fotoğrafla tam akış | 1–2 dk (güç moduna bağlı) |
| Tepe VRAM | ~5,5 GB (VGGT'li akışta ~7 GB) |
| Araç doğruluğu | Kemer −4 mm → en büyük köşe yer değiştirmesi 4,00 mm |

Aşama süreleri `tools/bench/timings.csv` dosyasına yazılır; ayrıntılı ölçümler [docs/notlar.md](docs/notlar.md).

---

## 9. Modeller ve lisanslar

| Bileşen | Kaynak | Lisans | Ticari kullanım |
|---|---|---|---|
| MediaPipe Face Landmarker, Selfie Multiclass | Google | Apache 2.0 | Evet |
| FLAME 2023 Open | MPI-IS | CC-BY-4.0 | Evet (atıf) |
| FLAME_masks.pkl, mediapipe_landmark_embedding.npz | MPI-IS (kayıtla, repoda yok) | FLAME site koşulları | **Ayrıca kontrol edilmeli** |
| UV açılımı (`flame_uv.npz`) | **Bize ait**: `tools/make_uv.py` (LSCM + xatlas) | Proje | Evet |
| FLAME doku uzayı / albedo | — | ticari değil | **Kullanılmıyor** |
| VGGT kodu | facebookresearch/vggt | repo lisansı | repo lisansına bağlı |
| VGGT-1B ağırlıkları (isteğe bağlı) | facebook/VGGT-1B | **non-commercial** | **Hayır**: yalnız araştırma / yarışma |
| BiSeNet kodu + ağırlığı | xinntao/facexlib | MIT (kod) | Kaynak model koşullarına bağlı |
| LaMa big-lama | advimman/lama | Apache 2.0 | Evet |
| three.js 0.187 | mrdoob/three.js | MIT | Evet |
| PyTorch, OpenCV, NumPy, SciPy, trimesh, pygltflib, FastAPI, Pillow, xatlas | — | BSD / Apache / MIT | Evet |

Ücretli veya kapalı bir 3D API kullanılmaz; her şey yerelde çalışır. Ticari kullanımda VGGT'yi kapatın
(`DOWNLOAD_VGGT: "0"`); akış onsuz da model üretir.

---

## 10. Kişisel veriler (KVKK)

- Sunucu yalnız `127.0.0.1`'de dinler; Docker portu da yalnız `127.0.0.1`'e açılır.
- Fotoğraf, video ve modeller hiçbir dış sunucuya gönderilmez; ZIP paketi tarayıcıda oluşturulur.
- `sessions/`, `data/`, `logs/`, `validation/`, `*.glb`, `*.mp4` hem `.gitignore` hem `.dockerignore` ile dışlanır:
  repoya ve imaja **girmez**.
- Tarayıcı yalnız kişi adlarını ve oturum yollarını (localStorage) saklar; fotoğraf saklamaz.
- Gönüllü verileri etkinlik sonunda silinir: `sessions/` ve `data/` klasörleri.

---

## 11. Testler ve doğrulama

| Komut | Ne doğrular |
|---|---|
| `python tools/check_env.py` | Kütüphaneler, cihaz, model dosyaları |
| `python tools/test_step2.py` | Kalite kontrol, video kare seçici, sunucu + iş kuyruğu |
| `python tools/test_step3.py` | Tüm akış (sentetik FLAME), 12 aracın mm / derece tabanları |
| `python tools/test_face_regions.py` | Göz, burun, kulak doku bölgeleri |
| `python tools/test_tools.py sessions/<kişi>/<oturum>` | Gerçek çıktıda araçlar: yırtılma, katlanma, mm doğruluğu |
| `python tools/test_tool_ranges.py` | Araç aralıklarında üçgen katlanmaması |
| `python tools/test_vggt.py` | VGGT çıkarımı ve kalite kapısı |
| `python tools/render_session.py sessions/<kişi>/<oturum>` | 6 görünüm kontrol görseli |
| `python tools/run_folder.py <klasör> --person <kişi>` | Arayüzsüz uçtan uca üretim |

(Windows'ta `python` yerine `.venv\Scripts\python.exe`, macOS'ta `.venv/bin/python`; Docker'da
`docker compose exec estetik3d python …`.)

---

## 12. Bilinen sınırlar

- **Mutlak ölçek** göz bebekleri arası ~63 mm varsayımına dayanır; gerçek değer farklıysa mm değerleri orantılı sapar.
- **Görünmeyen bölgeler** (kafa arkası, kulak arkası) kişinin kendi saç / ten dokusundan düşük güvenle tamamlanır;
  `meta.json`'a kaydedilir.
- **VGGT** bazı gerçek fotoğraf setlerinde kalite kapısından (RMS < 3,5 mm) geçemez ve atlanır; akış onsuz çalışır.
- **Çene altı** dokusu yalnız alt fotoğraf verildiğinde gerçek fotoğraftandır; yoksa ten ortalamasıyla doldurulur.
- **Burun uzunluğu** üst sınırı, burun ucu dudağa katlanmasın diye kişiye göre daraltılabilir.
- Bu bir **simülasyondur**; tıbbi tanı veya cerrahi sonuç garantisi vermez.
