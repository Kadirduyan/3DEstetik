# syntax=docker/dockerfile:1.7
# Estetik3D — fotoğraftan kişiye özgü 3D burun simülasyonu
#
# Derleme:    docker compose build            (ya da: docker build -t estetik3d .)
# Çalıştırma: docker compose up               ->  http://127.0.0.1:8000
# Hazır imaj: docker pull kadirdyn/estetik3d
#
# GPU: NVIDIA sürücüsü + NVIDIA Container Toolkit (Windows'ta Docker Desktop + WSL2) gerekir.
# PyTorch tekerleği CUDA 12.8 çalışma kütüphanelerini kendisi getirir; RTX 50 serisi (sm_120) dahil.
# GPU yoksa akış CPU'da da çalışır (çok daha yavaş).
#
# İmaja GİRMEYENLER: fotoğraflar / oturumlar (KVKK), FLAME dosyaları (lisans), VGGT / LaMa ağırlıkları
# (ilk açılışta volume'a iner) ve docker/certs/*.crt ek kök sertifikaları (yalnız derlemede bind-mount edilir).

FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# OpenCV / MediaPipe çalışma kütüphaneleri (MediaPipe Linux'ta EGL / GLES ister), Türkçe pafta yazı tipi, git
RUN apt-get update \
 && apt-get install -y --no-install-recommends libgl1 libegl1 libgles2 libglib2.0-0 libgomp1 fonts-dejavu-core git ca-certificates \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Ağ erişimli adımlar docker/ca-run.sh ile çalışır: kurumsal proxy / antivirüs HTTPS taraması olan ağlarda
# docker/certs/*.crt eklenir (bkz. docker/certs/README.md). Sertifika ve pip önbelleği imaja yazılmaz.

# 1) PyTorch (ayrı katman: en büyük ve en az değişen bağımlılık)
ARG TORCH_INDEX_URL=https://download.pytorch.org/whl/cu128
RUN --mount=type=bind,source=docker,target=/tmp/docker \
    --mount=type=bind,source=docker/certs,target=/tmp/certs \
    --mount=type=tmpfs,target=/tmp/ca \
    --mount=type=cache,target=/root/.cache/pip \
    sh /tmp/docker/ca-run.sh pip install torch torchvision --index-url ${TORCH_INDEX_URL}

# 2) Diğer Python bağımlılıkları
RUN --mount=type=bind,source=docker,target=/tmp/docker \
    --mount=type=bind,source=docker/certs,target=/tmp/certs \
    --mount=type=bind,source=requirements.txt,target=/tmp/requirements.txt \
    --mount=type=tmpfs,target=/tmp/ca \
    --mount=type=cache,target=/root/.cache/pip \
    sh /tmp/docker/ca-run.sh pip install -r /tmp/requirements.txt

# 3) VGGT kodu (yalnız sys.path'e eklenir; requirements.txt'si torch'u eski sürüme düşürdüğü için KURULMAZ)
RUN --mount=type=bind,source=docker,target=/tmp/docker \
    --mount=type=bind,source=docker/certs,target=/tmp/certs \
    --mount=type=tmpfs,target=/tmp/ca \
    sh /tmp/docker/ca-run.sh git clone --depth 1 https://github.com/facebookresearch/vggt.git third_party/vggt \
 && rm -rf third_party/vggt/.git

# 4) Uygulama: yalnız çalışması için gerekenler (sertifika, belge, sunum kopyalanmaz)
COPY requirements.txt ./
COPY backend/ backend/
COPY frontend/ frontend/
COPY tools/ tools/
COPY assets/mediapipe/ assets/mediapipe/
COPY third_party/face_parsing/ third_party/face_parsing/
COPY docker/entrypoint.sh docker/ca-run.sh docker/

RUN chmod +x docker/entrypoint.sh \
 && useradd --create-home --uid 1000 estetik \
 && mkdir -p sessions assets/flame assets/vggt assets/lama \
 && chown -R estetik:estetik /app
USER estetik

EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=240s --retries=3 \
  CMD python -c "import json,urllib.request,sys; sys.exit(0 if json.load(urllib.request.urlopen('http://127.0.0.1:8000/api/health', timeout=4)).get('ok') else 1)"

ENTRYPOINT ["docker/entrypoint.sh"]
