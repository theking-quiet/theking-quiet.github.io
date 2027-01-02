#!/usr/bin/env python3
"""知序梅花图标(v177):本地绘制,不下载旧图标。五瓣梅花+书页秩序线,无字。"""
import math, sys
from PIL import Image, ImageDraw
def draw_icon(size=1024):
    S=size; img=Image.new("RGB",(S,S),(239,246,255)); d=ImageDraw.Draw(img,"RGBA"); u=S/1024
    d.ellipse([112*u,112*u,912*u,912*u],fill=(219,234,254,255))
    d.rounded_rectangle([272*u,640*u,752*u,760*u],radius=int(36*u),fill=(37,99,235,255))
    d.rounded_rectangle([312*u,676*u,712*u,700*u],radius=int(12*u),fill=(255,255,255,235))
    d.rounded_rectangle([352*u,716*u,672*u,736*u],radius=int(10*u),fill=(191,219,254,255))
    cx,cy=512*u,430*u
    for i in range(5):
        a=-math.pi/2+i*2*math.pi/5; px,py=cx+math.cos(a)*150*u,cy+math.sin(a)*150*u; r=132*u
        d.ellipse([px-r,py-r,px+r,py+r],fill=(249,168,212,255),outline=(219,39,119,255),width=max(2,int(10*u)))
    r=72*u; d.ellipse([cx-r,cy-r,cx+r,cy+r],fill=(253,224,71,255),outline=(217,119,6,255),width=max(2,int(8*u)))
    for i in range(8):
        a=i*math.pi/4; x,y=cx+math.cos(a)*42*u,cy+math.sin(a)*42*u; r=11*u
        d.ellipse([x-r,y-r,x+r,y+r],fill=(180,83,9,255))
    return img
if __name__=="__main__":
    out=sys.argv[1] if len(sys.argv)>1 else "AppIcon-512@2x.png"
    size=int(sys.argv[2]) if len(sys.argv)>2 else 1024
    draw_icon(size).save(out); print(out,size)
