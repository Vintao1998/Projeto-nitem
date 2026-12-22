"""Gera relevo, água, mistura de texturas, floresta e minimapa do Mapa 1 - Vale da Serra.

O layout vem da planta "Vale da Serra" (864x1152 px), redesenhada aqui em coordenadas da
planta: rios, baía, pontes, estradas, montanhas, cristas rochosas e florestas. O mundo
tem 960 x 1280 m (1 px da planta = 1,111 m).

Saídas em assets/mapa/:
- agua.png:      máscara de água/bloqueio (240x320, célula = 4 m). Usada para as paredes invisíveis.
- splat.png:     mistura de texturas 768x1024 (R grama, G trilha, B areia, A pedra).
- altura.png:    alturas 241x321 em 16 bits (R = byte alto, G = byte baixo).
                 altura_m = (R*256 + G) / 65535 * ALT_RANGE + ALT_MIN. O mar fica em y = -1.2.
- floresta.png:  densidade de árvores 241x321 (R). O jogo planta as árvores a partir dela.
- minimapa.png:  768x1024, norte (-z) no topo.

Regras de passagem: rios, mar, montanhas e cristas rochosas (paredões > 45°) bloqueiam o
personagem. As estradas atravessam as cristas e as montanhas; os rios só são cruzados pelas
pontes (lista BRIDGES, espelhada em scripts/map_data.gd).

Uso: python tools/gerar_relevo.py   (precisa de numpy, scipy e pillow)
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

CELL = 4.0
CELLS_X, CELLS_Z = 240, 320
VX, VZ = CELLS_X + 1, CELLS_Z + 1
MAP_W, MAP_D = 960.0, 1280.0
PLAN_W, PLAN_H = 864.0, 1152.0
S = MAP_W / PLAN_W  # metros por px da planta
ALT_MIN, ALT_RANGE = -5.0, 80.0
SEA_LEVEL = -1.2
MM_W, MM_H = 768, 1024
CW, CH = int(MAP_W) + 1, int(MAP_D) + 1  # tela de 1 m por px

CITY_PX = (535, 520)
PLAZA_PX = (545, 535)
AREAS_PX = [(520, 80), (170, 380), (75, 955)]  # provisórias; respawn e mobs serão redefinidos depois
CHECK_PX = {"praça": PLAZA_PX, "área 1": AREAS_PX[0], "área 2": AREAS_PX[1], "área 3": AREAS_PX[2],
            "Posto Avançado": (780, 962), "porto": (545, 1000), "torre norte": (345, 120), "fazenda": (170, 700)}

# Rios: (x, y, largura) em px da planta.
RIVERS = [
    [(415, 262, 36), (375, 250, 44), (330, 262, 52), (305, 300, 52), (300, 350, 50), (325, 395, 46), (335, 430, 44),
     (325, 452, 46), (305, 490, 50), (250, 520, 56), (205, 545, 54), (200, 580, 50), (212, 615, 48), (205, 650, 48),
     (190, 700, 50), (190, 760, 52), (215, 810, 50), (240, 850, 46), (215, 890, 46), (180, 930, 50), (168, 975, 54),
     (170, 1015, 56)],
    [(415, 262, 36), (470, 262, 40), (540, 268, 40), (590, 290, 38), (620, 320, 34)],
    [(600, 300, 36), (640, 320, 42), (690, 295, 46), (705, 300, 40), (670, 330, 36), (645, 390, 38), (660, 470, 36),
     (665, 540, 34), (650, 600, 34), (632, 612, 26)],
    [(640, 815, 26), (690, 830, 28), (715, 870, 30), (710, 920, 30), (695, 960, 32), (690, 1010, 36)],
]
# Linha de costa de oeste para leste; o mar fica abaixo dela.
COAST = [(-40, 1034), (0, 1032), (100, 1020), (150, 1003), (205, 1010), (212, 1045), (250, 1068), (320, 1062),
         (338, 1030), (345, 1008), (420, 1022), (500, 1040), (552, 1020), (600, 1032), (680, 1008), (760, 1012),
         (904, 1006)]
ISLAND = [(598, 1048), (625, 1038), (650, 1050), (655, 1072), (625, 1082), (600, 1070)]
# Pontes (extremos em px da planta). Espelhadas em MapData.BRIDGES.
BRIDGES = [
    ((410, 240), (410, 290)), ((296, 452), (356, 452)), ((176, 625), (244, 625)), ((148, 968), (208, 968)),
    ((228, 900), (276, 900)), ((596, 340), (644, 306)), ((616, 535), (672, 535)), ((664, 997), (716, 997)),
]
ROADS = [
    [(110, 100), (155, 170), (160, 250), (150, 330), (120, 420), (85, 520), (110, 590), (180, 625), (244, 625)],
    [(244, 625), (300, 600), (350, 585), (420, 560), (450, 530)],
    [(85, 520), (180, 470), (296, 452), (356, 452), (385, 455), (430, 480), (450, 520)],
    [(110, 100), (190, 125), (300, 150), (350, 185), (410, 205), (410, 240), (410, 290), (420, 330), (470, 380), (505, 415)],
    [(410, 205), (470, 150), (520, 125), (620, 113), (700, 150), (745, 215), (760, 300), (735, 400), (705, 490), (695, 545),
     (672, 535), (616, 535)],
    [(505, 415), (540, 380), (596, 340), (644, 306), (690, 270), (700, 230), (700, 150)],
    [(695, 545), (690, 600), (720, 680), (760, 790), (775, 880), (775, 940), (780, 962)],
    [(555, 605), (560, 670), (590, 740), (600, 800), (560, 850), (500, 870), (440, 880), (400, 905)],
    [(244, 625), (245, 700), (248, 770), (265, 830), (320, 880), (400, 905)],
    [(560, 850), (640, 880), (690, 930), (690, 990), (716, 997), (750, 975), (780, 962)],
    [(400, 905), (350, 890), (276, 900), (228, 900)],
    [(276, 900), (270, 960), (290, 1010)],
    [(110, 590), (125, 700), (150, 800), (180, 880), (190, 930), (178, 968), (148, 968), (120, 975), (85, 960)],
    [(75, 160), (110, 100)],
    [(520, 125), (510, 80)],
    [(150, 330), (170, 380)],
]
# Cristas rochosas (paredões intransponíveis fora das estradas).
CLIFFS = [
    [(440, 430), (420, 470), (425, 520), (445, 580), (470, 620), (520, 640), (560, 635)],
    [(165, 520), (200, 500), (240, 510), (250, 540)],
    [(275, 660), (290, 720), (285, 790), (315, 850), (360, 925)],
    [(480, 690), (520, 760), (580, 820), (600, 840)],
    [(540, 885), (600, 905), (660, 950)],
    [(585, 625), (610, 680), (640, 720)],
    [(645, 790), (662, 830), (670, 880)],
    [(330, 760), (365, 800), (375, 860)],
    [(260, 222), (330, 222), (405, 236)],
    [(430, 240), (520, 235)],
    [(560, 170), (620, 150)],
    [(720, 700), (745, 760)],
]
# Massas de montanha (polígonos em px da planta).
MOUNTAINS = [
    [(0, 55), (70, 80), (110, 150), (135, 250), (115, 330), (95, 420), (70, 520), (55, 600), (60, 700), (55, 800),
     (45, 900), (40, 950), (0, 1000)],
    [(864, 100), (830, 150), (815, 230), (790, 280), (785, 340), (780, 420), (765, 470), (780, 560), (785, 640),
     (805, 700), (810, 800), (810, 900), (815, 985), (864, 1000)],
    [(0, 0), (864, 0), (864, 70), (780, 78), (700, 58), (640, 72), (590, 40), (520, 22), (460, 24), (430, 58),
     (390, 92), (330, 96), (270, 72), (220, 50), (150, 62), (90, 74), (0, 60)],
    [(500, 225), (540, 150), (590, 130), (612, 170), (575, 232), (530, 260)],
    [(480, 350), (500, 312), (550, 298), (580, 322), (560, 372), (500, 386)],
    [(252, 592), (282, 562), (330, 566), (335, 590), (290, 602)],
    [(722, 335), (745, 322), (765, 350), (748, 385), (725, 370)],
    [(165, 560), (190, 545), (205, 575), (180, 590)],
]
# Florestas densas (polígonos em px da planta) com densidade 0..1.
FORESTS = [
    ([(170, 240), (300, 230), (330, 320), (300, 420), (230, 450), (180, 400)], 0.9),
    ([(690, 650), (780, 700), (790, 770), (720, 780), (680, 720)], 0.8),
    ([(120, 160), (220, 150), (250, 210), (170, 230), (100, 220)], 0.7),
    ([(620, 100), (700, 120), (720, 200), (680, 240), (630, 180)], 0.6),
    ([(400, 830), (500, 840), (500, 890), (410, 890)], 0.55),
    ([(290, 1010), (320, 960), (330, 1030)], 0.5),
    ([(80, 700), (130, 660), (150, 760), (100, 790)], 0.55),
    ([(560, 720), (640, 700), (690, 760), (610, 800)], 0.45),
]


def px(p):
    return (p[0] * S, p[1] * S)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def noise(shape, feature_m, seed):
    """Ruído suave em [-1, 1] com feições de ~feature_m metros."""
    g = np.random.default_rng(seed)
    ny, nx = int(MAP_D / feature_m) + 4, int(MAP_W / feature_m) + 4
    coarse = g.standard_normal((ny, nx))
    up = ndi.zoom(coarse, (shape[0] / (ny - 3), shape[1] / (nx - 3)), order=3)[:shape[0], :shape[1]]
    return up / (np.abs(up).max() + 1e-9)


def fbm(shape, base_m, octaves, seed):
    total, amp, norm = np.zeros(shape), 1.0, 0.0
    for o in range(octaves):
        total += amp * noise(shape, base_m / (2 ** o), seed + o * 17)
        norm += amp
        amp *= 0.5
    return total / norm


def resize(a, w, h, resample=Image.BILINEAR):
    return np.array(Image.fromarray(a.astype(np.float32), "F").resize((w, h), resample))


def canvas():
    img = Image.new("L", (CW, CH), 0)
    return img, ImageDraw.Draw(img)


def thick_line(draw, pts, widths):
    for (a, b), (wa, wb) in zip(zip(pts[:-1], pts[1:]), zip(widths[:-1], widths[1:])):
        steps = max(int(np.hypot(b[0] - a[0], b[1] - a[1]) / 2), 1)
        for t in np.linspace(0, 1, steps + 1):
            x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            r = (wa + (wb - wa) * t) / 2
            draw.ellipse([x - r, y - r, x + r, y + r], fill=255)


def warp(arr, amount_m, seed):
    """Deforma uma máscara com ruído suave para tirar o aspecto de traçado reto."""
    wx = resize(fbm((VZ, VX), 120.0, 2, seed), CW, CH) * amount_m
    wy = resize(fbm((VZ, VX), 120.0, 2, seed + 1), CW, CH) * amount_m
    yy, xx = np.mgrid[0:CH, 0:CW].astype(float)
    return ndi.map_coordinates(arr, [yy + wy, xx + wx], order=1, mode="nearest")


def vsample(a):
    return a[::4, ::4][:VZ, :VX]


# ---------- água: mar, baía, rios e pontes ----------
img, d = canvas()
d.polygon([px(p) for p in COAST] + [(MAP_W + 80, MAP_D + 80), (-80, MAP_D + 80)], fill=255)
for river in RIVERS:
    thick_line(d, [px(p[:2]) for p in river], [p[2] * S for p in river])
d.polygon([px(p) for p in ISLAND], fill=0)
water = warp(np.array(img).astype(float), 7.0, 311) > 127
water = ndi.binary_closing(water, iterations=2)

bimg, bd = canvas()
for a, b in BRIDGES:
    bd.line([px(a), px(b)], fill=255, width=11)
bridge = np.array(bimg) > 127
bimg2, bd2 = canvas()
for a, b in BRIDGES:
    bd2.line([px(a), px(b)], fill=255, width=7)
bridge_core = np.array(bimg2) > 127

land = ~water
land = ndi.binary_opening(land, structure=np.ones((3, 3)), iterations=1) | bridge
inside = ndi.distance_transform_edt(land)
outside = ndi.distance_transform_edt(~land)
sd = ndi.gaussian_filter(np.where(land, inside, -outside), 2.0)  # distância com sinal até a margem (m)

sd_v = vsample(sd)
sd_cell = (sd_v[:-1, :-1] + sd_v[1:, :-1] + sd_v[:-1, 1:] + sd_v[1:, 1:]) / 4.0
water_cells = sd_cell < -2.0
bv = vsample(bridge)
b_cells = ndi.binary_dilation(bv[:-1, :-1] | bv[1:, 1:] | bv[:-1, 1:] | bv[1:, :-1], iterations=1)
water_cells &= ~b_cells
Image.fromarray((water_cells * 255).astype(np.uint8)).save("assets/mapa/agua.png")

# ---------- estradas, cristas e montanhas ----------
rimg, rd = canvas()
for line in ROADS:
    rd.line([px(p) for p in line], fill=255, width=3, joint="curve")
road_arr = warp(np.array(rimg).astype(float), 14.0, 901) > 100
road_arr |= bridge
road_dist = ndi.distance_transform_edt(~road_arr)  # m

cimg, cd = canvas()
for line in CLIFFS:
    cd.line([px(p) for p in line], fill=255, width=2, joint="curve")
cliff_arr = warp(np.array(cimg).astype(float), 10.0, 921) > 100
cliff_dist = ndi.distance_transform_edt(~cliff_arr)

mimg, md = canvas()
for poly in MOUNTAINS:
    md.polygon([px(p) for p in poly], fill=255)
mountain_arr = warp(np.array(mimg).astype(float), 22.0, 931) > 127
mountain_depth = ndi.distance_transform_edt(mountain_arr)

yy, xx = np.mgrid[0:CH, 0:CW].astype(float)
cx, cz = px(CITY_PX)
city_d = np.hypot(xx - cx, yy - cz)
area_d = [np.hypot(xx - px(a)[0], yy - px(a)[1]) for a in AREAS_PX]
open_area = np.minimum.reduce(area_d)

# corredores: onde há estrada, cidade, área de mobs ou margem a montanha e crista abrem
corridor = np.minimum.reduce([road_dist, np.maximum(city_d - 125.0, 0), np.maximum(open_area - 85.0, 0),
                              np.where(sd < 14.0, 0.0, 99.0)])
mountain_w = ndi.gaussian_filter(mountain_arr.astype(float), 5.0) * smoothstep(10.0, 24.0, corridor)
ridge_w = smoothstep(7.0, 2.5, cliff_dist) * smoothstep(7.0, 15.0, corridor) * smoothstep(118.0, 135.0, city_d)

# ---------- altura ----------
dv = {k: vsample(v) for k, v in dict(mountain_w=mountain_w, ridge_w=ridge_w, road_dist=road_dist, city_d=city_d,
                                     bridge_core=bridge_core.astype(float), mdepth=mountain_depth).items()}
sdv = sd_v
ridge = (1.0 - np.abs(fbm((VZ, VX), 90.0, 4, 505))) ** 1.5
detail = fbm((VZ, VX), 60.0, 3, 707)
crag = fbm((VZ, VX), 35.0, 3, 808)
peaks = 20.0 + 20.0 * ridge + 7.0 * detail + 6.0 * crag + 16.0 * smoothstep(8.0, 100.0, dv["mdepth"])
mountains = dv["mountain_w"] * peaks
ridges = dv["ridge_w"] * (9.0 + 4.0 * ridge)

path_v = smoothstep(9.0, 4.5, dv["road_dist"])
flat_city = smoothstep(115.0, 170.0, dv["city_d"])
flat_areas = np.ones_like(flat_city)
for dd in area_d:
    flat_areas *= smoothstep(70.0, 120.0, vsample(dd))
hills = (fbm((VZ, VX), 170.0, 3, 101) * 4.6 + 1.5) * flat_city * flat_areas * (1.0 - 0.85 * path_v)
inland = smoothstep(22.0, 52.0, sdv)
beach = np.interp(sdv, [-80.0, -14.0, 0.0, 8.0, 22.0, 40.0], [-3.2, -2.3, SEA_LEVEL, -0.45, 0.25, 0.6])
h = beach + hills * inland + mountains * smoothstep(20.0, 60.0, sdv) + ridges * smoothstep(12.0, 30.0, sdv)
h = ndi.gaussian_filter(h, 0.7)
bridge_v = ndi.gaussian_filter(dv["bridge_core"], 0.8)
h = h * (1 - bridge_v) + np.maximum(h, 0.5) * bridge_v
h = np.where(dv["bridge_core"] > 0.5, 0.5, h)
h = np.minimum(h, ALT_MIN + ALT_RANGE - 1.0)

# ---------- verificações ----------
gy, gx = np.gradient(h, CELL)
slope = np.degrees(np.arctan(np.hypot(gx, gy)))
water_v = np.pad(water_cells, ((0, 1), (0, 1)), mode="edge")
walk = ((sdv > 3.0) | (dv["bridge_core"] > 0.5)) & (slope < 42.0) & (h > SEA_LEVEL + 0.1) & ~water_v
labels, _ = ndi.label(walk)
print("altura máx %.1f m | terra caminhável: %.0f%%" % (h.max(), 100.0 * walk.sum() / (sdv > 3.0).sum()))


def walk_label(p):
    x, z = px(p)
    i, j = int(round(z / CELL)), int(round(x / CELL))
    for r in range(0, 6):
        win = labels[max(i - r, 0):i + r + 1, max(j - r, 0):j + r + 1]
        if win.max() > 0:
            return int(np.bincount(win[win > 0]).argmax())
    return 0


plaza_label = walk_label(PLAZA_PX)
for name, p in CHECK_PX.items():
    print("%-15s alcançável da praça: %s" % (name, plaza_label != 0 and walk_label(p) == plaza_label))

enc = np.round(np.clip((h - ALT_MIN) / ALT_RANGE, 0, 1) * 65535.0).astype(np.uint32)
alt = np.zeros((VZ, VX, 3), np.uint8)
alt[..., 0] = enc >> 8
alt[..., 1] = enc & 255
Image.fromarray(alt, "RGB").save("assets/mapa/altura.png")

# ---------- floresta ----------
fimg = np.zeros((CH, CW))
for poly, dens_poly in FORESTS:
    fi, fd = canvas()
    fd.polygon([px(p) for p in poly], fill=255)
    fimg = np.maximum(fimg, ndi.gaussian_filter(np.array(fi).astype(float) / 255.0, 6.0) * dens_poly)
meadow = np.clip(fbm((VZ, VX), 70.0, 3, 1301) * 2.2 - 0.9, 0, 1) * 0.45
skirt = smoothstep(0.1, 0.5, dv["mountain_w"]) * (h < 34.0) * 0.75
dens = np.maximum.reduce([vsample(fimg) * (0.6 + 0.4 * (fbm((VZ, VX), 25.0, 2, 1401) + 1)), meadow, skirt])
ok = (sdv > 22.0) & (dv["road_dist"] > 8.0) & (slope < 36.0) & (h > 0.0) & (dv["city_d"] > 125.0)
for dd in area_d:
    ok &= vsample(dd) > 85.0
dens = np.where(ok & (dv["ridge_w"] < 0.15), dens, 0.0)
Image.fromarray((np.clip(dens, 0, 1) * 255).astype(np.uint8), "L").save("assets/mapa/floresta.png")
print("árvores estimadas: %d" % int((np.clip(dens, 0, 1) * 1.5).sum()))


# ---------- splat e minimapa ----------
def mm(a):
    return resize(a, MM_W, MM_H, Image.BILINEAR)


sd_px = mm(sd)
h_px = resize(h, MM_W, MM_H, Image.BICUBIC)
trail = smoothstep(9.0, 4.5, mm(road_dist))
trail = np.maximum(trail, mm(bridge_core.astype(float)))
pcx, pcz = px(PLAZA_PX)
xs = (np.arange(MM_W) + 0.5) * MAP_W / MM_W
zs = (np.arange(MM_H) + 0.5) * MAP_D / MM_H
box = np.maximum(np.abs(xs[None, :] - pcx), np.abs(zs[:, None] - pcz))
stone = smoothstep(70.0, 52.0, box)
sand = smoothstep(16.0, 6.0, sd_px) * (sd_px > -6.0)
trail = trail * (1.0 - sand * 0.6)
grass = np.clip(1.0 - np.maximum.reduce([trail, sand, stone]), 0, 1)
out = np.stack([grass, trail, sand, stone], -1)
Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA").save("assets/mapa/splat.png")

sp = out / np.maximum(out.sum(-1, keepdims=True), 1e-3)
px_m = MAP_W / MM_W
gy, gx = np.gradient(ndi.gaussian_filter(h_px, 1.0), px_m)
slope_px = np.hypot(gx, gy)
nl = np.sqrt(gx ** 2 + 1.0 + gy ** 2)
light = np.array([-0.55, 0.7, -0.45])
light /= np.linalg.norm(light)
shade = np.clip((-gx * light[0] + light[1] - gy * light[2]) / nl, 0, 1)
g = np.random.default_rng(3)
nd = ndi.gaussian_filter(g.standard_normal((MM_H, MM_W)), 2.0)
nd /= np.abs(nd).max()
col = (sp[..., 0:1] * np.array([86, 132, 62.0]) + sp[..., 1:2] * np.array([190, 160, 112.0]) +
       sp[..., 2:3] * np.array([226, 210, 160.0]) + sp[..., 3:4] * np.array([160, 158, 152.0]))
col *= 1.0 + 0.06 * nd[..., None]
forest_px = np.clip(resize(dens, MM_W, MM_H) * 1.5, 0, 1)[..., None]
col = col * (1 - 0.4 * forest_px) + np.array([30, 70, 35.0]) * 0.4 * forest_px
rock = np.maximum(smoothstep(0.5, 0.9, slope_px), smoothstep(14.0, 24.0, h_px))[..., None]
col = col * (1 - rock) + np.array([128, 122, 114.0]) * rock
snow = (smoothstep(47.0, 51.0, h_px + nd * 2.5) * (1.0 - smoothstep(0.8, 1.2, slope_px)))[..., None]
col = col * (1 - snow) + np.array([240, 242, 246.0]) * snow
col *= 0.7 + 0.55 * shade[..., None]
wat = smoothstep(SEA_LEVEL + 0.15, SEA_LEVEL - 0.35, h_px)[..., None]
deep = smoothstep(-1.4, -3.0, h_px)[..., None]
water_col = np.array([60, 140, 190.0]) * (1 - deep) + np.array([30, 88, 150.0]) * deep
col = col * (1 - wat) + water_col * wat
Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").save("assets/mapa/minimapa.png")
print("ok")
