#!/usr/bin/env bash
# Konteyner açılışı: eksik model dosyalarını indirir, FLAME'i kontrol eder, UV açılımını üretir, sunucuyu başlatır.
set -euo pipefail
cd /app

# Kurumsal proxy / antivirüs HTTPS taraması: ./docker/certs/*.crt /certs'e bağlanır, model indirmeleri onunla yapılır
if [ -z "${_CA_DONE:-}" ] && ls /certs/*.crt >/dev/null 2>&1; then
  export _CA_DONE=1 EXTRA_CA_DIR=/certs
  exec sh docker/ca-run.sh "$0" "$@"
fi

echo "== Estetik3D =="

# 1) MediaPipe / BiSeNet (repoda var), LaMa ve isteğe bağlı VGGT-1B (~5 GB, ticari olmayan lisans).
#    Var olan dosyalar atlanır; ağırlıklar volume'da kalıcıdır, yalnız ilk açılışta indirilir.
if [ "${DOWNLOAD_VGGT:-1}" = "1" ]; then
  python tools/download_models.py || echo "[!] Bazı model dosyaları indirilemedi; akış eksiklerle devam eder."
else
  python tools/download_models.py --no-vggt || echo "[!] Bazı model dosyaları indirilemedi; akış eksiklerle devam eder."
fi

# 2) FLAME 2023 Open: lisansı gereği imaja/depoya konmaz, kullanıcı ./assets/flame klasörüne koyar.
if python -c "from backend.app.pipeline.flame import find_flame_files; find_flame_files(require_template=False)" 2>/dev/null; then
  # 3) Kendi UV açılımımız (FLAME paketinde UV yok); yalnız ilk açılışta üretilir (~2 sn)
  if ! python -c "from backend.app.pipeline.flame import find_flame_files; find_flame_files()" 2>/dev/null; then
    echo "UV açılımı üretiliyor (tools/make_uv.py)..."
    python tools/make_uv.py
  fi
else
  cat <<'MSG'
[!] FLAME dosyaları bulunamadı: yeni 3D model üretilemez (arayüz ve kayıtlı modeller yine açılır).
    1. https://flame.is.tue.mpg.de adresinde kayıt olun.
    2. flame2023_Open.pkl, FLAME_masks.pkl, mediapipe_landmark_embedding.npz dosyalarını
       ana makinede ./assets/flame/ klasörüne koyun (alt klasörler de olur).
    3. Konteyneri yeniden başlatın: docker compose restart
MSG
fi

python tools/check_env.py || true

# 4) Sunucu. Konteyner içinde 0.0.0.0'a bağlanır; docker-compose portu YALNIZ ana makinenin 127.0.0.1'ine açar
#    (KVKK: fotoğraflar bu bilgisayardan çıkmaz).
exec python -m uvicorn backend.app.main:app --host 0.0.0.0 --port "${PORT:-8000}"
