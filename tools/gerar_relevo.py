"""Gera ilha, relevo, mistura de texturas e minimapa do Mapa 1 - Central.

Entradas (planta convertida): tools/agua_planta.png e tools/splat_planta.png.
Saídas em assets/mapa/:
- agua.png:    máscara de água/bloqueio (240x240, célula = 4 m). Usada para as paredes invisíveis.
- splat.png:   mistura de texturas 1024x1024 (R grama, G trilha, B areia, A pedra).
- altura.png:  alturas 241x241 em 16 bits (R = byte alto, G = byte baixo).
               altura_m = (R*256 + G) / 65535 * ALT_RANGE + ALT_MIN. O mar fica em y = -1.2.
- minimapa.png: 1024x1024, norte (-z) no topo.

Ideia do mapa: uma ilha com praia ao redor; o jogador só circula pelos corredores
abertos (cidade, trilhas, áreas de mobs e litoral). O resto é montanha com paredões
íngremes (> 45°), que o CharacterBody3D não consegue subir.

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
ALT_MIN = -5.0
ALT_RANGE = 80.0
SEA_LEVEL = -1.2
MAP_PX = 1024

CITY_PX = (627, 556)
AREAS_PX = [(634, 133), (277, 813), (1011, 818)]


def px_to_world(px):
    return ((px[0] / PLAN_PX - 0.5) * MAP_SIZE, (px[1] / PLAN_PX - 0.5) * MAP_SIZE)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def noise(size, feature_m, seed):
    """Ruído suave em [-1, 1] com feições de ~feature_m metros."""
    g = np.random.default_rng(seed)
    n = int(MAP_SIZE / feature_m) + 4
    coarse = g.standard_normal((n, n))
    up = ndi.zoom(coarse, size / (n - 3), order=3)[:size, :size]
    return up / (np.abs(up).max() + 1e-9)


def fbm(size, base_m, octaves, seed):
    total = np.zeros((size, size))
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        total += amp * noise(size, base_m / (2 ** o), seed + o * 17)
        norm += amp
        amp *= 0.5
    return total / norm


def resize(a, size, resample=Image.BILINEAR):
    return np.array(Image.fromarray(a.astype(np.float32), "F").resize((size, size), resample))


# ---------- ilha limpa (sem faixas de terra no mar) ----------
water_planta = np.array(Image.open("tools/agua_planta.png").convert("L")) > 127
land = ~water_planta
land = ndi.binary_opening(land, structure=np.ones((3, 3)), iterations=2)  # remove faixas finas
labels, n = ndi.label(land)
sizes = ndi.sum(land, labels, range(1, n + 1))
land = labels == (1 + int(np.argmax(sizes)))
land[:8, :] = land[-8:, :] = False
land[:, :8] = land[:, -8:] = False
# vértices (241x241): usa o centro das células
land_v = np.pad(land, ((0, 1), (0, 1)), mode="edge")
land_v = (land_v.astype(float))
land_v = (land_v + np.roll(land_v, 1, 0) + np.roll(land_v, 1, 1) + np.roll(np.roll(land_v, 1, 0), 1, 1)) / 4.0
land_v = land_v > 0.5
inside = ndi.distance_transform_edt(land_v) * CELL
outside = ndi.distance_transform_edt(~land_v) * CELL
sd = ndi.gaussian_filter(np.where(land_v, inside, -outside), 1.3)  # distância com sinal até a costa (m)

# máscara de bloqueio por célula: água quando a costa suavizada fica abaixo de -2 m
sd_cell = (sd[:-1, :-1] + sd[1:, :-1] + sd[:-1, 1:] + sd[1:, 1:]) / 4.0
water_cells = sd_cell < -2.0
Image.fromarray((water_cells * 255).astype(np.uint8)).save("assets/mapa/agua.png")

jj, ii = np.mgrid[0:VERTS, 0:VERTS]
wx = (ii - CELLS / 2) * CELL
wz = (jj - CELLS / 2) * CELL

# ---------- trilhas e corredores abertos ----------
splat_in = np.array(Image.open("tools/splat_planta.png").convert("RGBA")).astype(float) / 255.0
tot_in = np.maximum(splat_in.sum(-1), 1e-3)

# Estradas em px do minimapa 1024 (as pontes ficam nos cruzamentos com o rio em anel)
ROADS = [
    [(512, 454), (400, 455), (100, 455)],
    [(512, 454), (700, 455), (1000, 455)],
    [(512, 454), (515, 230), (520, 110)],
    [(512, 454), (525, 650), (520, 830)],
    [(110, 455), (100, 240), (250, 120), (520, 105), (780, 125), (900, 230), (915, 455),
     (940, 700), (820, 800), (520, 830), (215, 790), (110, 640), (110, 455)],
    [(110, 640), (215, 650)],
    [(930, 690), (815, 670)],
]
from PIL import ImageDraw
road_img = Image.new("L", (MAP_PX, MAP_PX), 0)
dr = ImageDraw.Draw(road_img)
for line in ROADS:
    dr.line(line, fill=255, width=3, joint="curve")
# entorta as estradas com um deslocamento suave para não parecerem uma grade
yy, xx = np.mgrid[0:MAP_PX, 0:MAP_PX].astype(float)
warp_x = resize(fbm(VERTS, 140.0, 2, 901), MAP_PX) * 26.0
warp_y = resize(fbm(VERTS, 140.0, 2, 902), MAP_PX) * 26.0
road_arr = ndi.map_coordinates(np.array(road_img).astype(float), [yy + warp_y, xx + warp_x], order=1) > 100
road_dist_px = ndi.distance_transform_edt(~road_arr) * (MAP_SIZE / MAP_PX)  # m
road_dist = resize(road_dist_px, VERTS)

cx, cz = px_to_world(CITY_PX)
city_d = np.hypot(wx - cx, wz - cz)
corridor = road_dist.copy()
corridor = np.minimum(corridor, np.maximum(city_d - 262.0, 0.0))
for a_px in AREAS_PX:
    ax, az = px_to_world(a_px)
    corridor = np.minimum(corridor, np.maximum(np.hypot(wx - ax, wz - az) - 80.0, 0.0))
corridor = np.where(sd < 30.0, 0.0, corridor)  # faixa litorânea aberta
path_v = np.clip(smoothstep(9.0, 4.5, road_dist), 0, 1)

# ---------- altura ----------
ridge = (1.0 - np.abs(fbm(VERTS, 90.0, 4, 505))) ** 1.5
detail = fbm(VERTS, 60.0, 3, 707)
# degrau íngreme logo após o corredor (paredão) e depois sobe até o pico
mountain_w = smoothstep(11.0, 26.0, corridor)
peaks = 16.0 + 26.0 * ridge + 10.0 * detail + 12.0 * smoothstep(30.0, 100.0, corridor)
mountains = mountain_w * peaks
# colinas suaves dentro dos corredores (cidade e áreas de mobs ficam planas)
flat_city = smoothstep(150.0, 260.0, city_d)
flat_areas = np.ones_like(flat_city)
for a in AREAS_PX:
    ax, az = px_to_world(a)
    flat_areas *= smoothstep(60.0, 110.0, np.hypot(wx - ax, wz - az))
path_flat = 1.0 - 0.85 * path_v
hills = (fbm(VERTS, 200.0, 3, 101) * 3.2 + 1.0) * flat_city * flat_areas * path_flat
inland = smoothstep(22.0, 52.0, sd)  # relevo só depois da praia
relief = (hills * inland) + mountains * smoothstep(20.0, 60.0, sd)
# perfil de praia: do fundo do mar (-3) até a areia seca
beach = np.interp(sd, [-80.0, -14.0, 0.0, 8.0, 22.0, 40.0], [-3.2, -2.3, SEA_LEVEL, -0.45, 0.25, 0.6])
h = beach + relief
h = ndi.gaussian_filter(h, 0.7)
# pontes e trilhas que cruzam o rio ficam acima da água
bridge = (path_v > 0.4) & (sd > 0) & (sd < 14.0)
h = np.where(bridge, np.maximum(h, 0.3), h)
h = np.minimum(h, ALT_MIN + ALT_RANGE - 1.0)

# ---------- verificações ----------
gy, gx = np.gradient(h, CELL)
slope = np.degrees(np.arctan(np.hypot(gx, gy)))
walk = (sd > 3.0) & (slope < 42.0) & (h > SEA_LEVEL + 0.1)
labels, _ = ndi.label(ndi.binary_erosion(walk))
land_area = (sd > 3.0).sum()
print("altura máx %.1f m | terra caminhável: %.0f%%" % (h.max(), 100.0 * walk.sum() / land_area))


def vidx(p):
    x, z = px_to_world(p)
    return int(round(z / CELL + CELLS / 2)), int(round(x / CELL + CELLS / 2))


plaza = vidx((645, 600))
for name, p in zip(["norte", "sudoeste", "sudeste"], AREAS_PX):
    i = vidx(p)
    print("área", name, "altura %.2f" % h[i], "alcançável da praça:", labels[i] != 0 and labels[i] == labels[plaza])

enc = np.round(np.clip((h - ALT_MIN) / ALT_RANGE, 0, 1) * 65535.0).astype(np.uint32)
alt = np.zeros((VERTS, VERTS, 3), np.uint8)
alt[..., 0] = enc >> 8
alt[..., 1] = enc & 255
Image.fromarray(alt, "RGB").save("assets/mapa/altura.png")

# ---------- splat (1024) ----------
sd_px = resize(sd, MAP_PX, Image.BICUBIC)
h_px = resize(h, MAP_PX, Image.BICUBIC)
trail = smoothstep(9.0, 4.5, road_dist_px)
wx_px = (np.arange(MAP_PX) / MAP_PX - 0.5) * MAP_SIZE
pcx, pcz = px_to_world((645, 555))  # praça pacífica (MapData.PEACEFUL_CENTER_PX)
box = np.maximum(np.abs(wx_px[None, :] - pcx), np.abs(wx_px[:, None] - pcz))
stone = smoothstep(70.0, 52.0, box)
sand = smoothstep(26.0, 12.0, sd_px) * (sd_px > -6.0)
trail = trail * (1.0 - sand * 0.6)
grass = np.clip(1.0 - np.maximum.reduce([trail, sand, stone]), 0, 1)
out = np.stack([grass, trail, sand, stone], -1)
Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA").save("assets/mapa/splat.png")

# ---------- minimapa ----------
sp = out / np.maximum(out.sum(-1, keepdims=True), 1e-3)
px_m = MAP_SIZE / MAP_PX
gy, gx = np.gradient(ndi.gaussian_filter(h_px, 1.0), px_m)
slope_px = np.hypot(gx, gy)
nl = np.sqrt(gx ** 2 + 1.0 + gy ** 2)
light = np.array([-0.55, 0.7, -0.45])
light /= np.linalg.norm(light)
shade = np.clip((-gx * light[0] + light[1] - gy * light[2]) / nl, 0, 1)
g = np.random.default_rng(3)
nd = ndi.gaussian_filter(g.standard_normal((MAP_PX, MAP_PX)), 2.0)
nd /= np.abs(nd).max()
col = (sp[..., 0:1] * np.array([86, 132, 62.0]) + sp[..., 1:2] * np.array([214, 208, 194.0]) +
       sp[..., 2:3] * np.array([226, 210, 160.0]) + sp[..., 3:4] * np.array([160, 158, 152.0]))
col *= 1.0 + 0.06 * nd[..., None]
rock = smoothstep(0.5, 0.9, slope_px)[..., None]
col = col * (1 - rock) + np.array([128, 122, 114.0]) * rock
snow = (smoothstep(47.0, 51.0, h_px + nd * 2.5) * (1.0 - smoothstep(0.8, 1.2, slope_px)))[..., None]
col = col * (1 - snow) + np.array([240, 242, 246.0]) * snow
col *= 0.7 + 0.55 * shade[..., None]
water = smoothstep(SEA_LEVEL + 0.15, SEA_LEVEL - 0.35, h_px)[..., None]
deep = smoothstep(-1.4, -3.0, h_px)[..., None]
water_col = np.array([60, 140, 190.0]) * (1 - deep) + np.array([30, 88, 150.0]) * deep
col = col * (1 - water) + water_col * water
Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").save("assets/mapa/minimapa.png")
print("ok")
