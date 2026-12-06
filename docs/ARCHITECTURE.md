# Estetik3D: Teknik Mimari

Bu belge, [README](../README.md)'deki özetin teknik ayrıntısıdır: her aşama ne girdi alır, ne üretir, neden böyle
tasarlandı. Ölçümler ve denenip bırakılan yollar için: [notlar.md](notlar.md).

---

## 1. Tasarım ilkeleri

| İlke | Sonucu |
|---|---|
| **Güvenilirlik > süs** | Her güçlendirici (VGGT, video, profil, alt fotoğraf, kulak düzeltmesi) kalite kapısından geçmezse atlanır; akış yalnız 3 temel fotoğrafla da model üretir. |
| **Kişiye özgü, ölçülebilir** | Geometri FLAME parametrik modeline fotoğraf kanıtıyla oturtulur; araçlar FLAME'in metrik uzayında mm / derece çalışır. |
| **Yerel ve gizli (KVKK)** | Hiçbir dış API yok; sunucu `127.0.0.1`; veriler repoya / imaja girmez. |
| **Taşınabilir** | Derleme gerektiren CUDA eklentisi yok (pytorch3d / nvdiffrast yerine NumPy / OpenCV / PyTorch rasterizasyon); aynı kod CUDA, MPS ve CPU'da çalışır. |
| **Lisans temiz** | FLAME doku uzayı (ticari değil) kullanılmaz: kendi UV açılımımız var. Ticari olmayan VGGT ağırlıkları isteğe bağlıdır. |

---

## 2. Bileşenler

```mermaid
flowchart TB
    subgraph FE["frontend/"]
        main["main.js: durum, kişi sekmeleri, kuyruk, modal"]
        upload["upload.js: toplu yükleme, açı alanları, uyarılar"]
        viewer["viewer.js: three.js sahne, 6 kamera, yan yana, perde, fark haritası"]
        tools["tools.js: 12 araç, köşe tamponu deformasyonu, geri al"]
        pafta["pafta.js: 6 görünüm PNG / PDF"]
        photosim["photosim.js: fotoğraf üzerinde simülasyon"]
        zip["zip.js: tarayıcıda ZIP teslim paketi"]
        api["api.js: REST istemcisi"]
    end
    subgraph BE["backend/app/"]
        mainpy["main.py: FastAPI, model ısıtma, statik dosyalar"]
        jobs["jobs.py: tek işçili kuyruk, ilerleme"]
        cfg["config.py: yollar, best_device()"]
        run["pipeline/run.py: Pipeline sınıfı, run_head()"]
        nose["nose/: regions.py, profile.py"]
    end
    main --> upload & viewer & api
    viewer --> tools & pafta & photosim
    api -->|HTTP| mainpy --> jobs --> run
    run --> nose
```

### 2.1 Sunucu yaşam döngüsü
1. `main.py` açılışında `Pipeline` nesnesi kurulur ve modeller **ısıtılır** (MediaPipe, BiSeNet, FLAME, isteğe bağlı
   VGGT ve LaMa). Böylece ilk iş soğuk başlangıç beklemez.
2. `jobs.py` tek bir işçi iş parçacığıyla işleri **sırayla** çalıştırır: 8 GB VRAM'de iki model aynı anda üretilmez.
3. Her aşama ilerlemesini ve süresini işe yazar; arayüz `GET /api/jobs/{id}` ile okur.
4. Aşamalar arasında `torch.cuda.empty_cache()` çağrılır; hedef tepe VRAM < 7 GB.

### 2.2 Oturum çıktısı
```
sessions/<kişi>/<YYYYMMDD_HHMMSS>/
├── photos/           yüklenen fotoğraflar (yalnız bu makinede)
├── model.glb         dokulu, düzenlenmemiş kafa
├── texture.jpg       2048² UV dokusu
├── verts_flame.npy   oturtulmuş FLAME köşeleri (araç testleri ve yeniden render için)
├── meta.json         birimler, eksenler, kameralar, ölçek, araç ağırlıkları, ölçüm noktaları, aşama süreleri
├── changes.json      arayüzdeki araç değerleri (her düzenlemede güncellenir)
├── pafta.png / .pdf  6 görünüm öncesi / sonrası
├── validation/       doğrulama üçlüleri (fotoğraf / render / bindirme) + metrics.json
└── exports/          arayüzden indirilen dosyaların kopyası (indirme yapılınca)
```

---

## 3. Akış ayrıntıları

### 3.1 Kalite kontrol ve açı atama (`quality.py`)
- **MediaPipe Face Landmarker:** 478 nokta + yüz dönüşüm matrisi → yaw / pitch / roll.
- **Kontroller:** Laplacian varyansıyla bulanıklık, ortalama / histogramla ışık, yüz kutusunun kadraja oranı,
  ağız açıklığıyla ifade. Her uyarı teknik olmayan Türkçe cümledir; kullanıcı "Yine de devam et" diyebilir.
- **Açı atama:** yaw'a göre `front`, `right45`, `left45`, `right90`, `left90`. Profil fotoğraflarında yüz noktaları
  güvenilmez olduğundan Selfie Multiclass bölütlemesinin yüz / saç kütle merkezi kayması (`dx`) da kullanılır.
- **Alt (çene altı) çekim:** yüz noktaları çoğu zaman bulunamaz. `seg_view_features` üç oran hesaplar
  (`dx`, yüz / saç, beden / yüz); yüz ortadaysa, saç azsa ve boyun-beden belirginse çekim `bottom` olarak işaretlenir.
  Yüz bulunduğunda pitch ≥ 30° ve önden bakış da `bottom` sayılır; pitch ≤ −25° (üstten çekim) kullanılmaz.
- `bottom` bir **ek görünümdür** (`EXTRA_VIEWS`): geometri oturtmaya girmez, yalnız dokuya katkı verir.

### 3.2 Video (`video.py`)
Her 3. kare taranır → keskinlik + yaw. Açı aralığı kovalara bölünür, her kovadan en net kare seçilir (±90° ve ara
açılar öncelikli, 4–6 kare). `meta.json`: `"video_used": true, "video_frames_used": N`.

### 3.3 Bölütleme (`seg.py`, `face_parse.py`)
- **Selfie Multiclass** (256×256): arka plan, saç, beden-ten, yüz-ten, giysi → silüet ve saç maskesi.
- **BiSeNet** (FaceXlib, 19 sınıf): `10` burun, `11–13` ağız / dudaklar, `7–8` kulaklar, `4–5` gözler, `17` saç.
  Burun silüeti, dudak ve kulak dokusunun hangi fotoğraftan alınacağı bu maskelerle belirlenir.

### 3.4 FLAME kaba oturtma (`flame.py`, `fit.py`, `camera.py`, `profile_cam.py`)
- **Model:** FLAME 2023 Open (5023 köşe), metre biriminde.
- **Eşleştirme:** `mediapipe_landmark_embedding.npz`, MediaPipe noktalarını FLAME üçgen + barisentrik
  koordinatlarına bağlar.
- **Optimizasyon (fp32, vektörel, tüm görünümler birlikte):** şekil (β), ifade (ψ), çene pozu ve her görünüm için
  kamera (R, t, odak). Kayıp: çok açılı landmark yeniden izdüşüm hatası + β / ψ düzenlemesi.
  EXIF'teki odak uzaklığı varsa başlangıç değeri olarak kullanılır.
- **Profil kamerası:** ±90° fotoğraflarda landmark az olduğundan kamera, silüet bandı eşleştirmesiyle bulunur.
- **Ölçek:** göz bebekleri arası 63 mm'ye kalibre edilir.

### 3.5 VGGT güçlendirici (`vggt_stage.py`)
- VGGT-1B, ≤10 kare, 518 px, **bf16** (yalnız burada; FLAME tarafında bf16 ~0,4 mm hata yaptığı için fp32).
- Çıktı: kare başına derinlik / nokta haritası → FLAME uzayına benzerlik dönüşümüyle hizalanır.
- **Kalite kapısı:** FLAME yüzeyine RMS uzaklık < 3,5 mm ise burun ince ayarına derinlik kaybı olarak eklenir;
  değilse atlanır ve `meta.json`'a nedeni yazılır.
- Kod `third_party/vggt` altından yalnız `sys.path` ile yüklenir; VGGT'nin `requirements.txt`'si PyTorch'u eski
  sürüme düşürdüğü için **kurulmaz**.

### 3.6 Burun ince ayarı (`nose_fit.py`)
- Değişken: yalnız `FLAME_masks.pkl` burun maskesindeki köşelerin serbest kayması.
- Kayıplar: burun landmarkları (tüm görünümler) + ±45° / ±90° burun silüeti (Selfie + BiSeNet maskesine
  uzaklık dönüşümü) + VGGT noktaları (varsa).
- Düzenleme: Laplacian düzgünlüğü + maske sınırında yumuşak geçiş; yırtılma ve katlanma olmaz.

### 3.7 Kulak, saç, hizalama (`ear_fit.py`, `hair.py`, `align.py`)
- Kulak: tutarlı ölçüm varsa küçük düzeltme; her kulak dokusu tek fotoğraftan alınır (dikiş olmasın diye).
- Saç: saç sınıfından renk ve kişinin kendi saç deseniyle kafa üstü / arkası dolgusu, hafif hacim.
- Hizalama: göz çizgisi yatay, yüz orta çizgisi dikey; böylece "Ön" kamerası gerçekten önden bakar.

### 3.8 Alt kamera bulma (`bottom_cam.py`)
Çene altı fotoğrafında yüz noktası olmadığı için kamera, model render'ı ile fotoğraf maskelerinin örtüşmesiyle bulunur:

```
skor = 0,40 · IoU(kafa silüeti, kişi maskesi [yüz satırlarının altı kesilmiş])
     + 0,35 · IoU(burun, BiSeNet sınıf 10)
     + 0,25 · IoU(dudaklar, BiSeNet sınıf 11–13)
```
- Her aday için en iyi 2D kayma FFT çapraz korelasyonla bulunur (±48 px), 384 px'te render edilir.
- Arama: pitch 35–80° (7,5° adım) × yaw ±20° × ölçek {0,9 · 1,05 · 1,2} kaba ızgara → iki ince arama
  (~320 değerlendirme, ~20 sn).
- Skor < 0,45 ise alt fotoğraf reddedilir (yanlış dokuyu yapıştırmaktansa hiç kullanmamak).
- `texture_region()`: yalnız aşağı bakan (nᵧ < −0,3) ve dudakların altındaki yüzeyler + boyun. Burun, dudak, kulak,
  göz ve kafa derisi **hariç**: bu bölgelerin dokusu daha iyi açılardan gelir.

### 3.9 Doku pişirme (`texture.py`, `raster.py`)
1. Her UV texel'i → 3D nokta + normal (kendi UV açılımımız, 2048² doku, yüze ~2,2× texel yoğunluğu).
2. Her görünüme izdüşüm; **z-buffer** ile görünürlük.
3. Ağırlık = cos(normal, bakış)^k × görünüm önceliği × maske aşındırma (silüet kenarı ağırlığı düşük)
   × isteğe bağlı bölge maskesi (`TexView.region`, ör. alt kamera).
4. Görünümler arası **renk eşitleme** (ortak görülen texel'lerde kazanç / ofset).
5. **Çok bantlı (Laplacian piramidi) harmanlama:** düşük frekans geniş geçişle, yüksek frekans keskin seçimle;
   dikiş ve hayalet çizgi oluşmaz.
6. Görülmeyen texel'ler kişinin kendi ten / saç istatistiğinden doldurulur; güven haritası `meta.json`'a yazılır.

Tüm adımlar PyTorch tensörleriyle GPU'da (veya MPS / CPU) çalışır.

### 3.10 Çıktı ve doğrulama (`export.py`, `validate.py`, `render.py`, `pafta.py`)
- **GLB:** pygltflib ile dokulu mesh; tarayıcıda araçların çalışması için köşe sırası FLAME topolojisiyle aynıdır.
- **meta.json:** ölçek, kameralar, burun bölge ağırlıkları (her araç için köşe başına ağırlık), anatomik ölçüm
  noktaları (`nose/profile.py`), aşama süreleri, VRAM tepe değeri, atlanan güçlendiriciler ve nedenleri.
- **Doğrulama:** her giriş fotoğrafı için fotoğraf / render / bindirme üçlüsü ve landmark hatası (`metrics.json`).

### 3.11 Fotoğraf üzerinde simülasyon (`photosim.py`, `lama.py`)
Düzenlenen 3D burun, kişinin ön / çapraz fotoğrafının kamerasıyla çizilir. Burun küçüldüğünde açılan arka plan
**LaMa** ile doldurulur (göz bölgesi hariç). Güvenilirlik kapısı: hizalama hatası `align_px ≤ 5` değilse bu görünüm
kapatılır. 3D modelin yerine geçmez, ek bir karşılaştırmadır.

---

## 4. Burun araçları (`nose/regions.py`, `frontend/js/tools.js`)

- Her araç = (köşe ağırlık alanı, yer değiştirme yönü / pivotu, birim). Ağırlıklar sunucuda FLAME topolojisinde bir
  kez hesaplanır ve `meta.json` ile tarayıcıya gelir.
- Tarayıcı, kaydırıcı değerini doğrudan köşe tamponuna uygular: `v' = v + değer[mm] · 0,001 · ağırlık · yön`
  (dönüşlerde pivot etrafında açı). Bu nedenle değer = modeldeki mm.
- Simetri: sol / sağ köşe eşleri aynı ağırlığı alır (eğrilik düzeltme hariç: o, orta çizgiye çeker).
- Testler: `test_step3.py` (sentetik, tabanların mm doğruluğu), `test_tools.py` (gerçek çıktı: yırtılma, katlanma),
  `test_tool_ranges.py` (aralığın uçlarında üçgen ters dönmesi yok).
- Araç seçilince kamera aracın referans görünümüne (profil / ön / alt / çapraz) yumuşakça döner.

---

## 5. Arayüz akışı

```mermaid
stateDiagram-v2
    [*] --> Yükleme
    Yükleme --> AçıAtama: dosyalar bırakıldı
    AçıAtama --> Uyarı: eksik / uygunsuz
    Uyarı --> Yükleme: fotoğrafları değiştir
    Uyarı --> Kuyruk: yine de devam et
    AçıAtama --> Kuyruk: hepsi uygun
    Kuyruk --> Üretim: sıra geldi
    Üretim --> Görüntüleyici: model.glb hazır
    Görüntüleyici --> Düzenleme: araç seçildi
    Düzenleme --> Görüntüleyici: geri al / sıfırla
    Görüntüleyici --> Dışaaktarma: İndir
    Dışaaktarma --> [*]
```

- Kişi sekmeleri ve kayıtlı oturum yolları `localStorage`'da; fotoğraf tarayıcıda saklanmaz.
- Silme gibi onaylar sayfa içi modal ile yapılır (gömülü tarayıcılarda `confirm()` engellenebilir).
- ZIP teslim paketi `zip.js` ile tarayıcıda üretilir: veriler sunucudan dışarı çıkmaz.

---

## 6. Dağıtım (Docker)

```mermaid
flowchart LR
    subgraph Host["Ana makine"]
        F["./assets/flame<br/>(FLAME, elle)"]
        S["./sessions<br/>(çıktılar)"]
    end
    subgraph Vol["Docker volume'ları"]
        V["vggt (~5 GB)"]
        L["lama"]
    end
    subgraph C["Konteyner estetik3d (python:3.11-slim + torch cu128)"]
        E["entrypoint.sh"] --> D["download_models.py"]
        D --> U["make_uv.py (FLAME varsa)"]
        U --> K["check_env.py"]
        K --> W["uvicorn :8000"]
    end
    F --> C
    S <--> C
    V <--> C
    L <--> C
    W -->|"yalnız 127.0.0.1:8000"| B["Tarayıcı"]
```

| Katman | İçerik | Neden ayrı |
|---|---|---|
| `pip install torch` | ~3 GB | En büyük ve en az değişen; önbellekte kalır |
| `requirements.txt` | diğer bağımlılıklar | Kod değişince yeniden kurulmaz |
| `git clone vggt` | VGGT kodu | requirements kurulmaz, yalnız `sys.path` |
| `COPY . .` | uygulama | Sık değişir, en üstte |

- Konteyner **root olmayan** `estetik` kullanıcısıyla çalışır; `HEALTHCHECK` `/api/health`'i yoklar.
- `.dockerignore`: kişisel veriler (sessions, data, glb, mp4), ağırlıklar ve sunum dosyaları imaja girmez.
- `.gitattributes`: `*.sh` dosyaları LF kalır; Windows'ta klonlansa da konteyner betiği bozulmaz.

---

## 7. Bilinen teknik borçlar

- Alt kamera araması (~20 sn) toplam süreyi uzatır; ızgara GPU'da toplu render ile hızlandırılabilir.
- VGGT kapısı bazı gerçek setlerde (RMS ~4–5 mm) geçilemiyor; yüz bölgesine kırpılmış girdi denenebilir.
- Mutlak ölçek tek bir antropometrik varsayıma (63 mm) dayanıyor; referans nesneli kalibrasyon eklenebilir.
