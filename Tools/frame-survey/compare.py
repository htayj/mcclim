#!/usr/bin/env python3
"""compare.py OLD NEW: the frames whose sheets ask for something else or lie elsewhere in NEW,
the files being those that Tools/frame-survey/run writes."""
import re,sys
def parse(path):
    out={}
    tok=re.findall(r'\(|\)|"(?:[^"\\]|\\.)*"|[^\s()]+',open(path).read())
    def read(i):
        if tok[i]=='(':
            l=[];i+=1
            while tok[i]!=')':
                v,i=read(i);l.append(v)
            return l,i+1
        return tok[i],i+1
    i=0
    while i<len(tok):
        v,i=read(i)
        out[v[0].strip('"')]=v[1:]
    return out
def num(x):
    try: return int(x)
    except: return None
def visible(place,w,h):
    if not isinstance(place,list): return 0
    x,y,pw,ph=[num(v) or 0 for v in place]
    return max(0,min(x+pw,w)-max(x,0))*max(0,min(y+ph,h)-max(y,0))
def leaves(sheets):
    """The sheets a user sees: a viewport under the name of what it shows, and every other sheet without children."""
    res=[]; skip=False
    for i,s in enumerate(sheets):
        if skip: skip=False; continue
        last = i+1>=len(sheets) or int(sheets[i+1][0])<=int(s[0])
        if s[1].endswith('VIEWPORT-PANE') and not last:
            t=list(s); t[1]=sheets[i+1][1]+' (viewport)'; t[2]=sheets[i+1][2]; res.append(t); skip=True
        elif last: res.append(s)
    return res
def small(place,w,h):
    if not isinstance(place,list): return True
    x,y,pw,ph=[num(v) or 0 for v in place]
    return (min(x+pw,w)-max(x,0))<16 or (min(y+ph,h)-max(y,0))<16
old=parse(sys.argv[1]); new=parse(sys.argv[2])
rows=[]
for name in sorted(set(old)|set(new)):
    o=old.get(name); n=new.get(name)
    if o is None or n is None: rows.append((name,'only in one',[])); continue
    if o[0]==':ERROR' or n[0]==':ERROR':
        rows.append((name,'error old=%s new=%s'%(o[0]==':ERROR',n[0]==':ERROR'),[o[1:3] if o[0]==':ERROR' else '', n[1:3] if n[0]==':ERROR' else ''])); continue
    notes=[]
    nat_o,nat_n=o[1],n[1]
    if nat_o!=nat_n: notes.append('NATURAL SIZE %s -> %s'%('x'.join(nat_o),'x'.join(nat_n)))
    so,sn=o[2],n[2]
    asks_changed=sum(1 for a,b in zip(so,sn) if a[4]!=b[4]) if len(so)==len(sn) else -1
    if len(so)!=len(sn): notes.append('different number of sheets %d -> %d'%(len(so),len(sn)))
    w,h=int(nat_n[0]),int(nat_n[1])
    for key,idx,fw,fh in ((':HALF',4,w//2,h//2),(':MORE',6,w*3//2,h*3//2)):
        lo,ln=leaves(o[idx]),leaves(n[idx])
        if len(lo)!=len(ln): continue
        for a,b in zip(lo,ln):
            if a[5]==b[5]: continue
            va,vb=visible(a[5],fw,fh),visible(b[5],fw,fh)
            label='%s %s'%(b[1].split('::')[-1], b[2].split('::')[-1] if b[2]!='NIL' else '')
            tag=''
            if key==':HALF':
                sa,sb=small(a[5],fw,fh),small(b[5],fw,fh)
                if not sa and sb: tag=' WORSE: out of sight or under 16 pixels'
                elif sa and not sb: tag=' better: in sight now'
                elif vb>va: tag=' more in sight'
                elif vb<va: tag=' less in sight'
            else:
                pa,pb=a[5],b[5]
                if isinstance(pa,list) and isinstance(pb,list):
                    ha,hb=num(pa[3]) or 0,num(pb[3]) or 0
                    if ha and ha<=45 and hb>=2*ha: tag=' WORSE?: a low pane grows to %d'%hb
            notes.append('%s %s: %s -> %s%s'%(key.lower()[1:],label.strip(),' '.join(map(str,a[5])) if isinstance(a[5],list) else a[5],' '.join(map(str,b[5])) if isinstance(b[5],list) else b[5],tag))
    rows.append((name,'asks changed in %d sheets'%asks_changed,notes))
same=[r for r in rows if r[1]=='asks changed in 0 sheets' and not r[2]]
print('FRAMES %d, unchanged %d, changed %d'%(len(rows),len(same),len(rows)-len(same)))
for name,head,notes in rows:
    if (name,head,notes) in same: continue
    print('==',name,'|',head)
    for x in notes: print('   ',x)
