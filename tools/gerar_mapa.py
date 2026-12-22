from PIL import Image
import numpy as np
from scipy import ndimage as ndi
SRC='assets/mapa/mapa_central_referencia.png'
img=Image.open(SRC).convert('RGB')
a=np.array(img).astype(int)
R,G,B=a[...,0],a[...,1],a[...,2]
hsv=np.array(img.convert('HSV')).astype(float)
S,V=hsv[...,1]/255,hsv[...,2]/255
N=1254
water=(B-R>35)
ui=np.zeros((N,N),bool)
ui[0:150,0:150]=True; ui[1020:,0:262]=True; ui[1150:,975:]=True
water&=~ui
water=ndi.binary_closing(water,iterations=7)
water=ndi.binary_opening(water,iterations=2)
lab,n=ndi.label(water)
sizes=ndi.sum(water,lab,range(1,n+1))
keep=np.zeros(n+1,bool); keep[1:]=sizes>1500
water=keep[lab]

# --- completa o trecho do rio escondido pela copa das árvores (anel em volta da cidade)
cx0,cy0=627,556
yy0,xx0=np.mgrid[0:N,0:N]
rr=np.hypot(xx0-cx0,yy0-cy0); ang=(np.degrees(np.arctan2(yy0-cy0,xx0-cx0))+360)%360
ring=water&(rr>120)&(rr<340)&(rr>0)
bins=360
rad=np.full(bins,np.nan); thick=np.full(bins,np.nan)
for b in range(bins):
    m=ring&(ang>=b)&(ang<b+1)
    if m.sum()>20:
        rs_=rr[m]; rad[b]=np.median(rs_); thick[b]=np.percentile(rs_,90)-np.percentile(rs_,10)+6
def near_bridge(b):
    return any(min(abs(b-c),360-abs(b-c))<7 for c in (0,90,180,270))
idx=np.arange(bins)
valid=~np.isnan(rad)
rad_i=np.interp(idx,idx[valid],rad[valid],period=360); th_i=np.interp(idx,idx[valid],thick[valid],period=360)
add=np.zeros((N,N),bool)
for b in range(bins):
    if valid[b] or near_bridge(b): continue
    m=(ang>=b)&(ang<b+1)&(abs(rr-rad_i[b])<th_i[b]/2)
    add|=m
water=water|add
print('rio preenchido em graus:',int((~valid & ~np.array([near_bridge(b) for b in range(bins)])).sum()))
# a ilha: maior componente de terra; todo o resto (cantos com UI, mar) é água
land=~water&~ui
lab,n=ndi.label(land)
sizes=ndi.sum(land,lab,range(1,n+1))
land=lab==(1+int(np.argmax(sizes)))
blocked=~land
# grade de colisão: células de 4 m (240x240); célula bloqueada se >50% da área é água
CELLS=240
blk=blocked.reshape(CELLS,N//CELLS if N%CELLS==0 else 1,CELLS,1) if False else None
cell=np.array(Image.fromarray((blocked*255).astype(np.uint8)).resize((CELLS,CELLS),Image.BOX))
grid=cell>45
Image.fromarray((grid*255).astype(np.uint8)).save('assets/mapa/agua.png')
# splat 1024: R grama, G caminho, B areia, A pedra
M=1024
def rs(x): return np.array(Image.fromarray((x*255).astype(np.uint8)).resize((M,M),Image.BILINEAR)).astype(float)/255
tan=(R>G)&(G>B)&((R-B)>45)&(V>0.38)
grey=(S<0.2)&(V>0.2)&(V<0.8)&~water
dist_sea=ndi.distance_transform_edt(~blocked)  # distância até a água
near=ndi.distance_transform_edt(land)         # distância à borda
# praia: tan junto ao mar (borda externa)
outer=~ndi.binary_fill_holes(~(ndi.binary_dilation(land,iterations=1)))
sea_out=blocked&ndi.binary_dilation(~ndi.binary_fill_holes(land),iterations=1)|(blocked&~ndi.binary_fill_holes(land))
d_out=ndi.distance_transform_edt(~sea_out)
beach=(d_out<38)&land
yy,xx=np.mgrid[0:N,0:N]
cx,cy=645,560
plaza=(np.hypot(xx-cx,yy-cy)<205)&(np.maximum(abs(xx-cx),abs(yy-cy))<215)&((S<0.45)&(V>0.5)&(R>B))&~water
path=tan&~beach&~plaza
chan={
 'sand':beach|(tan&beach),
 'path':path&~beach,
 'stone':plaza|(grey&~plaza&~path),
}
stone=ndi.gaussian_filter(chan['stone'].astype(float),5)
pth=ndi.gaussian_filter(chan['path'].astype(float),3)
snd=ndi.gaussian_filter(chan['sand'].astype(float),5)
stone=np.clip(stone*1.2,0,1); pth=np.clip(pth*1.2,0,1); snd=np.clip(snd*1.2,0,1)
gr=np.clip(1-np.maximum(np.maximum(stone,pth),snd),0,1)
out=np.stack([gr,pth,snd,stone],-1)
out=(np.stack([rs(out[...,i]) for i in range(4)],-1)*255).astype(np.uint8)
Image.fromarray(out,'RGBA').save('assets/mapa/splat.png')
# prévia
vis=np.zeros((N,N,3),np.uint8)
vis[...]=(60,110,50); vis[chan['stone']]=(130,128,125); vis[chan['path']]=(150,115,70); vis[chan['sand']]=(220,200,140); vis[blocked]=(20,60,150)
Image.fromarray(vis).resize((700,700)).save('/tmp/mapa_preview.png')
# conectividade: a partir da praça, o que é alcançável?
from scipy.ndimage import label
free=~np.array(Image.fromarray((grid*255).astype(np.uint8)).resize((N,N),Image.NEAREST)).astype(bool)
free=ndi.binary_erosion(free,iterations=2)
l2,_=label(free)
print('praça', l2[cy,cx], 'caminho oeste', l2[int(0.31*N*1.0)+250, 100] if False else '')
for name,(x,y) in {'A1':(634,133),'A2':(277,813),'A3':(1011,818),'npc1':(636,435),'start':(645,600),'farm':(300,330)}.items():
    print(name,l2[y,x])

# teste de vazamento: bloqueia as 4 pontes; a cidade não pode alcançar o anel externo
fr=free.copy()
for c in (0,90,180,270):
    m=(np.minimum(abs(ang-c),360-abs(ang-c))<9)&(rr>120)&(rr<340)
    fr&=~m
l3,_=label(fr)
print('cidade',l3[cy,cx-100],'anel externo (caminho oeste)',l3[560,60],l3[133,634],l3[813,277],l3[818,1011])
