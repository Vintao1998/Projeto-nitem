"""Gera o relevo do Mapa 1 e o minimapa a partir de agua.png e splat.png.

Saídas (em assets/mapa/):
- altura.png: grade 241x241 (células de 4 m). Altura em 16 bits: R = byte alto, G = byte baixo.
  altura_m = (R*256 + G) / 65535 * ALT_RANGE + ALT_MIN. Células só de água valem WATER_DEPTH.
- minimapa.png: 1024x1024 (cima = norte = -z), terreno sombreado, água, trilhas e montanhas.

Uso: python tools/gerar_relevo.py   (precisa de numpy, scipy e pillow)
"""
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

CELLS = 240
VERTS = CELLS + 1
CELL = 4.0
MAP_SIZE = 960.0
PLAN_PX = 1254.0
WATER_DEPTH = -3.0
ALT_MIN = -5.0
ALT_RANGE = 80.0
SLOPE_LIMIT = 3.4  # m de desnível por célula (~40 graus)
MAP_PX = 1024

CITY_PX = (627, 556)
AREAS_PX = [(634, 133), (277, 813), (1011, 818)]
rng = np.random.default_rng(11)


def px_to_world(px):
    return ((px[0] / PLAN_PX - 0.5) * MAP_SIZE, (px[1] / PLAN_PX - 0.5) * MAP_SIZE)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def noise(size, cell_m, seed):
    """Ruído suave em [-1, 1] com feições de ~cell_m metros."""
    g = np.random.default_rng(seed)
    n = int(MAP_SIZE / cell_m) + 4
    coarse = g.standard_normal((n, n))
    up = ndi.zoom(coarse, size / (n - 3), order=3)[:size, :size]
    up = up[:size, :size]
    return up / (np.abs(up).max() + 1e-9)


def fbm(size, base_m, octaves, seed):
    total = np.zeros((size, size))
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        total += amp * noise(size, base_m / (2 ** o), seed + o * 17)
        norm += amp
        amp *= 0.5
    return total / norm


def limit_slope(h, limit):
    """Limita o desnível entre células vizinhas rebaixando os picos."""
    h = h.copy()
    for _ in range(3):
        for axis in (0, 1):
            a = np.swapaxes(h, 0, axis)
            for k in range(1, a.shape[0]):
                a[k] = np.minimum(a[k], a[k - 1] + limit)
            for k in range(a.shape[0] - 2, -1, -1):
                a[k] = np.minimum(a[k], a[k + 1] + limit)
    return h


water_cells = np.array(Image.open("assets/mapa/agua.png").convert("L")) > 127
padded = np.pad(water_cells, 1, constant_values=True)
all_water = padded[:-1, :-1] & padded[:-1, 1:] & padded[1:, :-1] & padded[1:, 1:]  # (VERTS, VERTS)
land = ~all_water

splat = np.array(Image.open("assets/mapa/splat.png").convert("RGBA")).astype(float) / 255.0
splat_v = np.stack([np.array(Image.fromarray((splat[..., c] * 255).astype(np.uint8)).resize((VERTS, VERTS), Image.BILINEAR)) for c in range(4)], -1).astype(float) / 255.0
total = np.maximum(splat_v.sum(-1), 1e-3)
path_w = ndi.gaussian_filter(splat_v[..., 1] / total, 1.2)
path_w = np.clip(path_w * 1.2, 0, 1)

jj, ii = np.mgrid[0:VERTS, 0:VERTS]
wx = (ii - CELLS / 2) * CELL
wz = (jj - CELLS / 2) * CELL

coast = ndi.distance_transform_edt(land) * CELL
coast_mask = smoothstep(12.0, 75.0, coast)

cx, cz = px_to_world(CITY_PX)
city_d = np.hypot(wx - cx, wz - cz)
city_mask = smoothstep(180.0, 260.0, city_d)  # praça central plana; colinas suaves até a margem
area_mask = np.ones_like(city_mask)
for a in AREAS_PX:
    ax, az = px_to_world(a)
    area_mask *= smoothstep(85.0, 150.0, np.hypot(wx - ax, wz - az))
mask = coast_mask * city_mask * area_mask

hills = fbm(VERTS, 220.0, 3, 101)
ridge = (1.0 - np.abs(fbm(VERTS, 170.0, 4, 505))) ** 2.2
# maciços (centro em px do minimapa 1024, raio em m)
MASSIFS = [((175, 215), 150.0), ((890, 215), 135.0), ((560, 850), 150.0), ((955, 560), 95.0), ((90, 560), 80.0)]
bump = np.zeros((VERTS, VERTS))
for (mx, my), r in MASSIFS:
    mwx = (mx / MAP_PX - 0.5) * MAP_SIZE
    mwz = (my / MAP_PX - 0.5) * MAP_SIZE
    d = np.hypot(wx - mwx, wz - mwz)
    bump = np.maximum(bump, np.exp(-1.6 * (d / r) ** 2))
mountains = bump * (14.0 + 34.0 * ridge) * smoothstep(0.05, 0.4, bump)
h = (hills * 4.0 + 2.5 + mountains) * mask
h = np.maximum(h, 0.0)

# Trilhas: reduz o relevo ao longo do caminho
smooth = ndi.gaussian_filter(h, 4.0)
h = h * (1.0 - 0.9 * path_w)
h = np.minimum(h, smooth * (1.0 - 0.8 * path_w) + 0.5)
h = ndi.gaussian_filter(h, 0.8)
h = limit_slope(h, SLOPE_LIMIT)
h = ndi.gaussian_filter(h, 1.0)
h = np.where(land, h, WATER_DEPTH)

# Alcançabilidade: a cidade precisa chegar às áreas de mobs sem cruzar água/penhascos
gy, gx = np.gradient(h, CELL)
slope = np.degrees(np.arctan(np.hypot(gx, gy)))
free = land & (slope < 40)
labels, _ = ndi.label(ndi.binary_erosion(free, iterations=1))
def vidx(p):
    x, z = px_to_world(p)
    return int(round(z / CELL + CELLS / 2)), int(round(x / CELL + CELLS / 2))
ci = vidx((645, 600))
print("altura máx %.1f m; declive máx %.1f°" % (h.max(), slope[land].max()))
for name, p in zip(["norte", "sudoeste", "sudeste"], AREAS_PX):
    i = vidx(p)
    print("área", name, "altura %.2f" % h[i], "alcançável da praça:", labels[i] == labels[ci] and labels[ci] != 0)

enc = np.clip((h - ALT_MIN) / ALT_RANGE, 0, 1) * 65535.0
enc = np.round(enc).astype(np.uint32)
alt_img = np.zeros((VERTS, VERTS, 3), np.uint8)
alt_img[..., 0] = enc >> 8
alt_img[..., 1] = enc & 255
Image.fromarray(alt_img, "RGB").save("assets/mapa/altura.png")

# ---------------- minimapa ----------------
# vértices ficam em (i - 120)*4; centraliza no raster de 1024 px
hv = np.array(Image.fromarray(h.astype(np.float32), "F").resize((MAP_PX, MAP_PX), Image.BICUBIC))
water_px = np.array(Image.fromarray((water_cells * 255).astype(np.uint8)).resize((MAP_PX, MAP_PX), Image.BICUBIC)).astype(float) / 255.0
water_px = ndi.gaussian_filter(water_px, 1.0)
sp = splat
sp_total = np.maximum(sp.sum(-1, keepdims=True), 1e-3)
sp = sp / sp_total
px_cell = MAP_SIZE / MAP_PX
gy, gx = np.gradient(ndi.gaussian_filter(hv, 1.0), px_cell)
slope_px = np.hypot(gx, gy)
nx, ny, nz = -gx, np.ones_like(gx), -gy
nl = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
light = np.array([-0.55, 0.7, -0.45])
light /= np.linalg.norm(light)
shade = np.clip((nx * light[0] + ny * light[1] + nz * light[2]) / nl, 0, 1)

n_detail = ndi.gaussian_filter(rng.standard_normal((MAP_PX, MAP_PX)), 2.0)
n_detail /= np.abs(n_detail).max()
grass = np.array([78, 128, 58.0])
path = np.array([176, 140, 90.0])
sand = np.array([224, 206, 152.0])
stone = np.array([132, 130, 126.0])
col = (sp[..., 0:1] * grass + sp[..., 1:2] * path + sp[..., 2:3] * sand + sp[..., 3:4] * stone)
col *= (1.0 + 0.06 * n_detail[..., None])
rock_w = smoothstep(0.55, 0.95, slope_px)[..., None]
col = col * (1 - rock_w) + np.array([112, 106, 100.0]) * rock_w
snow_w = (smoothstep(33.0, 38.0, hv + n_detail * 2.5) * (1.0 - smoothstep(0.7, 1.1, slope_px)))[..., None]
col = col * (1 - snow_w) + np.array([238, 240, 245.0]) * snow_w
col *= (0.68 + 0.6 * shade[..., None])
# faixas de altitude suaves nas montanhas
col *= (1.0 + 0.08 * smoothstep(8.0, 40.0, hv)[..., None])
water_col = np.array([34, 92, 158.0])
shore = np.clip(water_px * 1.0, 0, 1)
col = col * (1 - shore[..., None]) + water_col * shore[..., None]
Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").save("assets/mapa/minimapa.png")
print("ok")
