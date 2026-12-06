"""Alt (cene alti) fotografi: kamera parca eslemesiyle aranir, fotograf YALNIZ dokuda, cene alti + boyun icin.

Neden: on / +-45 / +-90 fotograflarin hicbiri cene altini ve boynu dik gormez; bu bolge tahminle (boyun medyani)
doluyor, alt gorunumde bulanik leke kaliyordu. Alttan cekilen fotograf bu yuzeyi neredeyse dik gorur.

Kamera: MediaPipe bu acida yuz noktasi bulamiyor (yalniz goruntu ters cevrilince, anlamsiz acilarla). Yalniz
siluetle arama (profile_cam skoru) denendi: yaw -23 / olcek 1.2 ile izgara sinirina dayandi, model 1-2 cm kaydi ve
cene ortasinda ten rengi kama kaldi. Simdi BiSeNet parcalari (burun, dudak) + kafa siluetinin IoU'su birlikte
eniyilenir; burun ve dudak alttan bakista net ayrilir ve kamerayi yuz merkezine kilitler. Kayma FFT ile taranir.

Sekil oturtmaya KATILMAZ: hatali bir kamera yuzu bozamaz; dokuda da yalniz cene alti ve boyun koselerine renk
verir (yuz, burun, dudak, goz, kulak, sac derisi haric).
"""
from __future__ import annotations

import time

import cv2
import numpy as np
from scipy.signal import fftconvolve

from .camera import Camera, init_rotation
from .profile_cam import _camera
from .raster import rasterize

SIDE = 384
MAX_SHIFT = 48          # dusuk cozunurluk pikseli
MIN_SCORE = 0.45        # altindaysa alt fotograf kullanilmaz (kamera guvenilmez)
W_HEAD, W_NOSE, W_LIPS = 0.4, 0.35, 0.25
BISENET_NOSE, BISENET_LIPS = 10, (11, 12, 13)


class _PartScorer:
    """Kafa siluet + burun + dudak IoU'su; ortak 2B kayma FFT capraz korelasyonla."""

    def __init__(self, verts, faces, masks, W, H, f, person, nose_ph, lips_ph):
        self.verts, self.faces, self.f = verts, faces, f
        self.s = SIDE / max(W, H)
        self.W, self.H = round(W * self.s), round(H * self.s)
        rs = lambda m: cv2.resize(m.astype(np.uint8), (self.W, self.H), interpolation=cv2.INTER_NEAREST).astype(np.float32)
        self.ph = {"head": rs(person), "nose": rs(nose_ph), "lips": rs(lips_ph)}

        def tri(keys):
            v = np.zeros(len(verts), bool)
            for k in keys:
                if k in masks:
                    v[masks[k]] = True
            return v[faces].all(1)

        nk = np.zeros(len(verts), bool)
        for k in ("neck", "boundary"):
            if k in masks:
                nk[masks[k]] = True
        self.tri = {"head": ~nk[faces].any(1), "nose": tri(["nose"]), "lips": tri(["lips"]), "face": tri(["face"])}

    def render(self, R, t, k):
        X = self.verts @ R.T + t
        p = k * self.f * self.s * X[:, :2] / X[:, 2:3] + np.array([self.W / 2, self.H / 2])
        fid, _, _ = rasterize(p, X[:, 2], self.faces, self.H, self.W)
        ok = fid >= 0
        f = np.maximum(fid, 0)
        return {n: (ok & m[f]).astype(np.float32) for n, m in self.tri.items()}

    def score(self, R, t, k):
        A = self.render(R, t, k)
        rows = np.nonzero(A["face"].any(1))[0]
        if len(rows) < 5 or A["nose"].sum() < 10:
            return -1.0, (0, 0), {}
        P = dict(self.ph)
        P["head"] = P["head"].copy()
        P["head"][rows.max() + 1:] = 0          # cene alti (boyun/govde/giysi) siluette karsilastirilmaz
        cy, cx, r = self.H // 2, self.W // 2, MAX_SHIFT
        total, ious = 0.0, {}
        for n, w in (("head", W_HEAD), ("nose", W_NOSE), ("lips", W_LIPS)):
            ih = fftconvolve(P[n], A[n][::-1, ::-1], mode="same")[cy - r:cy + r + 1, cx - r:cx + r + 1]
            iou = ih / (A[n].sum() + P[n].sum() - ih + 1e-6)
            ious[n] = iou
            total = total + w * iou
        j = int(np.argmax(total))
        dy, dx = np.unravel_index(j, total.shape)
        return float(total.flat[j]), (int(dx) - r, int(dy) - r), {n: round(float(v.flat[j]), 3) for n, v in ious.items()}


def _initial(verts, head_idx, face_idx, R, ref: Camera, W, H, face_px, head_px_w) -> Camera:
    """Verilen donusle: olcek bas genisliginden, konum yuz agirlik merkezinden."""
    S = float(max(W, H))
    f = ref.f / ref.S * S
    Xr = verts @ R.T
    d = f * float(np.ptp(Xr[head_idx, 0])) / max(head_px_w, 1.0)
    mc = Xr[face_idx].mean(0)
    t = np.array([(face_px[0] - W / 2) * d / f - mc[0], (face_px[1] - H / 2) * d / f - mc[1], d - mc[2]])
    return Camera(R, t, f, W, H, "bottom", {"from_silhouette": True})


def find_bottom_camera(verts, faces, masks, image, cat, ref: Camera, parser=None) -> tuple[Camera | None, dict]:
    """Donus: (kamera ya da None, bilgi). verts: hizalanmis uzay (y yukari, z ileri)."""
    from . import seg

    t0 = time.perf_counter()
    H, W = image.shape[:2]
    head = np.isin(cat, [seg.FACE_SKIN, seg.HAIR])
    if (cat == seg.FACE_SKIN).sum() < 2000 or parser is None:
        return None, {"used": False, "reason": "yüz bölgesi ya da yüz ayrıştırıcı yok"}
    ys, xs = np.nonzero(head)
    lab = parser.categories(image, np.array([[xs.min(), ys.min()], [xs.max(), ys.max()]], float))
    nose_ph = lab == BISENET_NOSE
    lips_ph = np.isin(lab, BISENET_LIPS)
    if nose_ph.sum() < 500 or lips_ph.sum() < 300:
        return None, {"used": False, "reason": "alt fotoğrafta burun/dudak ayrıştırılamadı"}
    head_px_w = float(np.percentile(xs, 98) - np.percentile(xs, 2))
    face_px = np.array(np.nonzero(nose_ph | lips_ph)[::-1], float).mean(1)    # (x, y): burun + dudak merkezi

    nk = np.zeros(len(verts), bool)
    for k in ("neck", "boundary"):
        if k in masks:
            nk[masks[k]] = True
    head_idx = np.flatnonzero(~nk)
    nl = np.concatenate([np.asarray(masks[k]) for k in ("nose", "lips") if k in masks])
    f = ref.f / ref.S * float(max(W, H))
    sc = _PartScorer(verts, faces, masks, W, H, f, seg.person_mask(cat), nose_ph, lips_ph)
    best = (-1.0, None)
    n_eval = 0

    def run(pitches, yaws, rolls, ks):
        nonlocal best, n_eval
        for pt in pitches:
            for yw in yaws:
                for rl in rolls:
                    R = init_rotation(float(yw), float(pt), float(rl))
                    cam = _initial(verts, head_idx, nl, R, ref, W, H, face_px, head_px_w)
                    for k in ks:
                        n_eval += 1
                        r = sc.score(R, cam.t, k)
                        if r[0] > best[0]:
                            best = (r[0], (float(pt), float(yw), float(rl), float(k), cam, r))

    # kaba (roll 0): egim 35-80 (alttan bakis = burun yukari), yaw +-20, olcek
    run(np.arange(35, 81, 7.5), (-20, -10, 0, 10, 20), (0.0,), (0.9, 1.05, 1.2))
    if best[1] is None:
        return None, {"used": False, "reason": "kamera bulunamadı"}
    p0, y0, _, k0 = best[1][:4]
    run((p0 - 3.5, p0, p0 + 3.5), (y0 - 5, y0, y0 + 5), (-10, -5, 0, 5, 10), (k0 - 0.07, k0, k0 + 0.07))
    p0, y0, r0, k0 = best[1][:4]
    run((p0 - 1.5, p0, p0 + 1.5), (y0 - 2, y0, y0 + 2), (r0 - 2, r0, r0 + 2), (k0 - 0.03, k0, k0 + 0.03))
    score, (pt, yw, rl, k, cam0, r) = best
    info = {"score": round(score, 4), "pitch": pt, "yaw": yw, "roll": rl, "scale": round(k, 3), "iou": r[2],
            "evals": n_eval, "elapsed_s": round(time.perf_counter() - t0, 2)}
    if score < MIN_SCORE:
        info.update(used=False, reason=f"burun/dudak/siluet uyumu zayıf (skor {score:.2f} < {MIN_SCORE})")
        return None, info
    cam = _camera(cam0, cam0.R, k, r[1], sc.s)
    cam.name = "bottom"
    cam.meta = {"from_silhouette": True, "bottom_search": True}
    info["used"] = True
    return cam, info


def texture_region(verts: np.ndarray, faces: np.ndarray, masks: dict) -> np.ndarray:
    """Alt fotografin renk verebilecegi koseler: cene alti (asagi bakan, dudak altindaki yuzey) + boyun.

    Yuz, burun, dudak, goz ve kulaklar haric: alt fotograftaki kucuk kamera hatasi bu bolgeleri bozmasin."""
    from .texture import _vertex_normals

    n = _vertex_normals(verts, faces)
    region = np.zeros(len(verts), bool)
    if "lips" in masks:
        y_lim = float(verts[masks["lips"], 1].min())
        region |= (n[:, 1] < -0.3) & (verts[:, 1] < y_lim)
    for k in ("neck", "boundary"):
        if k in masks:
            region[masks[k]] = True
    for k in ("nose", "lips", "left_ear", "right_ear", "left_eye_region", "right_eye_region",
              "left_eyeball", "right_eyeball", "scalp"):
        if k in masks:
            region[masks[k]] = False
    return region
