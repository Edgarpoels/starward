import math
L=[dict(t='Ground floor: the church',s='Built by the first settlers. The old power still runs',at=(0,-.5),f=10.6,
 R=[(1,'Airlock door',-13.4,1.4),(2,'Font and stores',-12.6,-4.9),(3,'The nave (pews)',-3.5,1.2),(4,'Fallen roof',4.0,-5.0),(5,'Altar and light angel',12.2,1.6),(6,'Stairs down',9.6,-4.9)],
 P=[(-16.6,0),(-13.2,-.1),(8.6,-.1),(9.6,-3.3)],E=[(3.2,-7.6,'through the broken wall'),(13.5,5.2,'from behind the altar')],X=[(4.6,-2.0,'loose roof beam')],K=[(-9.3,-6.3,'medkit')],Q=None,G=None),
 dict(t='First catacomb: the burial galleries',s='Settlers in sleep pods that never opened, and older bones',at=(0,-.9),f=9.5,
 R=[(7,'Stairs from church',-12.6,-1.2),(8,'Long gallery',-.4,.9),(9,'Bone chapel',-4.5,-3.3),(10,"Founders' chapel",5.2,-4.6),(11,'Cave-in',-2.0,4.9),(12,'Well stairs down',12.3,2.9)],
 P=[(-12,-2.3),(-9.6,0),(9.6,0),(10.7,-.2)],E=[(-4.5,-7.3,'pods open'),(11.5,-4.0,'pods open'),(-3.6,5.9,'dug their way in')],X=[(1.8,-.6,'weak floor plates')],K=[(.8,3.1,'medkit')],Q=(8.9,1.1,'the one puzzle: power the gate'),G=None),
 dict(t='Second catacomb: the drowned crypt',s='Black water, and Martian ice breaking in',at=(-.5,-.6),f=9.5,
 R=[(13,'Lower gate',-13.0,1.0),(14,'Causeway',-5.2,1.5),(15,"Founder's tomb",0,-1.9),(16,'Ice break-in',10.6,-2.6),(17,'Lift back to the lander',0,6.9)],
 P=[(-14.2,0),(-3.0,0),(-2.0,.4)],E=[(7.2,-5.0,'out of the ice'),(-4.3,4.4,'up from the water'),(-4.4,-4.9,'up from the water')],X=[(3.6,-3.6,'thin ice')],K=[(-9.0,1.4,'medkit')],Q=None,G=(1.75,.7,'the find'))]
h='''<meta charset=utf8><style>body{margin:0;width:1600px;background:#0b1018;color:#eaf2f8;font:20px "DejaVu Sans",sans-serif}h1{font-size:38px;margin:0;padding:30px 40px 6px}p{margin:0;padding:0 40px 18px;color:#a9bccb}section{position:relative;width:1600px;border-top:2px solid #27405a}h2{font-size:27px;margin:0;padding:16px 40px 2px;color:#7fe4ff}section>p{padding-bottom:10px}svg{display:block}.k{display:flex;flex-wrap:wrap;gap:12px 34px;padding:20px 40px 30px;border-top:2px solid #27405a}.k span{display:flex;align-items:center;gap:10px}</style>
<h1>The ruined church on Mars</h1><p>Three floors seen from straight above. Follow the yellow line to reach the find.</p>'''
def tag(x,y,t,c,fs=17,dy=0):
    w=len(t)*fs*.60+16;x0=min(max(x-w/2,6),1594-w)
    return f'<rect x={x0:.0f} y={y-14+dy:.0f} width={w:.0f} height=27 rx=5 fill="#0b1018" fill-opacity=.86 stroke="{c}" stroke-opacity=.55 /><text x={x0+w/2:.0f} y={y+6+dy:.0f} text-anchor=middle font-size={fs} fill="{c}">{t}</text>'
def mk(k,x,y):
    return {'E':f'<path d="M{x} {y-15}L{x+14} {y+10}L{x-14} {y+10}Z" fill="#ff4d4d" stroke="#fff" stroke-width=2 />','X':f'<rect x={x-11} y={y-11} width=22 height=22 transform="rotate(45 {x} {y})" fill="#ff9a2e" stroke="#fff" stroke-width=2 />','K':f'<rect x={x-13} y={y-13} width=26 height=26 rx=5 fill="#fff"/><path d="M{x-8} {y}H{x+8}M{x} {y-8}V{y+8}" stroke="#1fae5b" stroke-width=6 />','Q':f'<circle cx={x} cy={y} r=14 fill="#a56bff" stroke="#fff" stroke-width=2 /><text x={x} y={y+7} text-anchor=middle font-size=20 font-weight=700 fill="#fff">?</text>','G':f'<path d="M{x} {y-19}L{x+6} {y-6}L{x+19} {y-5}L{x+9} {y+4}L{x+12} {y+18}L{x} {y+10}L{x-12} {y+18}L{x-9} {y+4}L{x-19} {y-5}L{x-6} {y-6}Z" fill="#ffd83d" stroke="#000" stroke-width=2 />'}[k]
for i,l in enumerate(L):
    s=900/(2*120*math.tan(math.radians(l['f']/2)));p=lambda x,z:(round(800+(x-l['at'][0])*s),round(450+(z-l['at'][1])*s))
    h+=f'<section><h2>{l["t"]}</h2><p>{l["s"]}</p><svg width=1600 height=820 viewBox="0 40 1600 820"><image href="out/map{i+1}_2.png" width=1600 height=900 />'
    pts=[p(*q) for q in l['P']];d=' '.join(f'{a},{b}' for a,b in pts)
    h+=f'<defs><marker id=a viewBox="0 0 10 10" refX=7 refY=5 markerWidth=4 markerHeight=4 orient=auto><path d="M0 0L10 5L0 10Z" fill="#ffe14a"/></marker></defs><polyline points="{d}" fill=none stroke="#000" stroke-opacity=.6 stroke-width=11 /><polyline points="{d}" fill=none stroke="#ffe14a" stroke-width=6 stroke-dasharray="18 10" marker-end="url(#a)"/>'
    for k in 'EXK':
        for x,z,t in l[k]: x,y=p(x,z);h+=mk(k,x,y)+tag(x,y,t,{'E':'#ff9c9c','X':'#ffc07a','K':'#9df0bd'}[k],15,30)
    for k in 'QG':
        if l[k]: x,z,t=l[k];x,y=p(x,z);h+=mk(k,x,y)+tag(x,y,t,{'Q':'#d3b8ff','G':'#ffe78a'}[k],15,34)
    for n,t,x,z in l['R']: x,y=p(x,z);h+=tag(x,y,f'{n}  {t}','#ffffff',18)
    h+='</svg></section>'
ic=lambda k:f'<svg width=40 height=40 viewBox="0 0 40 40">{mk(k,20,20)}</svg>'
h+='<div class=k><span><svg width=60 height=12><path d="M0 6H60" stroke="#ffe14a" stroke-width=6 stroke-dasharray="16 8"/></svg>Way through</span>'+''.join(f'<span>{ic(k)}{t}</span>' for k,t in (('E','Enemies come in here'),('X','Trap (always visible)'),('K','Medkit'),('Q','The only puzzle'),('G','The find')))+'</div>'
open('map.html','w').write(h)
