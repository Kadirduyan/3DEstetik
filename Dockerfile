# syntax=docker/dockerfile:1
# Estetik3D — fotoğraftan kişiye özgü 3D burun simülasyonu
#
# Derleme:   docker compose build            (ya da: docker build -t estetik3d .)
# Çalıştırma: docker compose up               ->  http://127.0.0.1:8000
#
# GPU: NVIDIA sürücüsü + NVIDIA Container Toolkit (Windows'ta Docker Desktop + WSL2) gerekir.
# PyTorch tekerleği CUDA 12.8 çalışma kütüphanelerini kendisi getirir; RTX 50 serisi (sm_120) dahil.
# GPU yoksa akış CPU'da da çalışır (çok daha yavaş).

FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# OpenCV / MediaPipe çalışma kütüphaneleri, VGGT kodu için git
RUN apt-get update \
 && apt-get install -y --no-install-recommends libgl1 libglib2.0-0 libgomp1 git ca-certificates \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# 1) PyTorch (ayrı katman: en büyük ve en az değişen bağımlılık)
ARG TORCH_INDEX_URL=https://download.pytorch.org/whl/cu128
RUN pip install torch torchvision --index-url ${TORCH_INDEX_URL}

# 2) Diğer Python bağımlılıkları
COPY requirements.txt .
RUN pip install -r requirements.txt

# 3) VGGT kodu (yalnız sys.path'e eklenir; requirements.txt'si torch'u eski sürüme düşürdüğü için KURULMAZ)
RUN git clone --depth 1 https://github.com/facebookresearch/vggt.git third_party/vggt

# 4) Uygulama
COPY . .
RUN chmod +x docker/entrypoint.sh \
 && useradd --create-home --uid 1000 estetik \
 && mkdir -p sessions assets/flame assets/vggt assets/lama \
 && chown -R estetik:estetik /app
USER estetik

EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=180s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/api/health', timeout=4).status == 200 else 1)"

ENTRYPOINT ["docker/entrypoint.sh"]
