"""Symulacja progresji (etap 4). Uruchom: python3 tools/sim/progresja.py
Model: typowy nowy gracz, ok. 40 s na skok (z cutscenką i powtórką), bez zakupów sprzętu."""
import random, statistics
# Model typowego nowego gracza (8–13 lat), ok. 40 s na skok (z cutscenką i powtórką) = 1,5 skoku/min.
SEC_PER_JUMP = 40
HILLS = {  # K, mnożnik monet, punkty: średnia/odchylenie na początku i po nauce (po ~20 skokach)
 'K60':  dict(K=60,  mult=1.0,  p0=78,  p1=100, sd=12, pK0=0.10, pK1=0.40),
 'K95':  dict(K=95,  mult=1.35, p0=70,  p1=95,  sd=14, pK0=0.08, pK1=0.30),
 'K125': dict(K=125, mult=1.8,  p0=65,  p1=90,  sd=15, pK0=0.05, pK1=0.25),
 'K200': dict(K=200, mult=2.0, p0=60, p1=90, sd=16, pK0=0.03, pK1=0.2),
}
ORDER=['K60','K95','K125','K200']
ACH = [('Jumps',1,100),('Jumps',10,200),('Jumps',100,1000),('Tele',1,150),('Tele',50,800),('BK',1,200),('BK',25,800),
       ('Best',50,100),('Best',100,500),('Perfect',1,200),('MaxPts',120,500),('Style',57,500),('K_K60',1,200),('K_K95',1,400),
       ('K_K125',1,700),('Hills',2,0),('Level',10,500)]
def need(L): return 100+(L-1)*40
def lvlreward(L): return 100+L*20
def sim(after, rng, PRICES, NEED, QUICK=None):
    """QUICK = None (zwykłe skoki) albo dict(prizes=[...], per_hour=N): gracz skacze tylko szybkie konkursy
    (2 skoki = 1 konkurs); nagrodę za miejsce dostaje tylko N pierwszych konkursów w każdej godzinie gry."""
    prices = PRICES
    coins=200+250  # start + pierwsza nagroda dzienna
    st=dict(Jumps=0,Tele=0,BK=0,Best=0,Perfect=0,MaxPts=0,Style=0,K_K60=0,K_K95=0,K_K125=0,Hills=1,Level=1)
    got=set(); xp=0; level=1; hills=['K60']; cur='K60'; n=0; res={}
    if after: coins+=500  # nagroda za samouczek (pierwszy skok)
    # misje: 3 dziennie, średnio ok. 300 monet każda, wykonane po ~6, ~10, ~14 skokach
    mission_at={6:300,10:300,14:300} if after else {}
    perhill={}
    while n<600 and len(res)<3:
        n+=1; h=HILLS[cur]; k=perhill.get(cur,0); perhill[cur]=k+1
        learn=min(1,k/20)
        mu=h['p0']+(h['p1']-h['p0'])*learn
        fall = rng.random()<0.10*(1-learn)+0.03
        pts=max(10,rng.gauss(mu,h['sd']))
        if fall: pts*=0.5
        beyond = (not fall) and rng.random()<h['pK0']+(h['pK1']-h['pK0'])*learn
        tele=(not fall) and rng.random()<0.35+0.3*learn
        perfect=rng.random()<0.10+0.15*learn
        dist=h['K']*(0.85+0.2*rng.random()) if not beyond else h['K']*(1+0.08*rng.random())
        c=pts*0.6*h['mult']*(1.2 if beyond else 1)*(0.3 if fall else 1)
        coins+=max(5,int(c))
        if after:
            st['Jumps']+=1; st['Tele']+=tele; st['BK']+=beyond; st['Perfect']+=perfect
            if beyond: st['K_'+cur]+=1
            if not fall: st['Best']=max(st['Best'],dist)
            st['MaxPts']=max(st['MaxPts'],pts); st['Style']=max(st['Style'],50+7*learn+rng.random()*4)
            x=(10+int(pts/10)) if not fall else 5
            x+=5*tele+10*beyond; xp+=x
            while xp>=need(level): xp-=need(level); level+=1; coins+=lvlreward(level)
            st['Level']=level; st['Hills']=len(hills)
            for key,th,rw in ACH:
                if (key,th) not in got and st[key]>=th: got.add((key,th)); coins+=rw
            coins+=mission_at.get(n,0)
        if QUICK and n%2==0:
            # koniec konkursu: miejsce wśród 10 (rywale dopasowani do poziomu, gracz z nauką coraz wyżej)
            place=min(10,max(1,round(rng.gauss(4.5-3*learn,1.8))))
            contest=n//2; per_hour=int(3600/SEC_PER_JUMP/2)  # ile konkursów mieści się w godzinie
            if QUICK['per_hour'] is None or (contest-1)%per_hour < QUICK['per_hour']:
                coins+=int(QUICK['prizes'][place-1]*h['mult'])
        # odblokowanie: kupno albo wyzwanie (3 ustane skoki za K na poprzedniej skoczni)
        nxt=ORDER[len(hills)]
        if nxt in prices:
            ch = after and NEED.get(nxt) and st.get('K_'+hills[-1],0)>=NEED[nxt]
            if coins>=prices[nxt] or ch:
                if not ch: coins-=prices[nxt]
                hills.append(nxt); cur=nxt; res[nxt]=n
    return res

import statistics
def stat(after, prices, need, quick=None):
    rng = random.Random(7)
    r = [sim(after, rng, prices, need, quick) for _ in range(3000)]
    out = []
    for h in ('K95', 'K125', 'K200'):
        v = [x[h] for x in r if h in x]
        md = statistics.median(v)
        out.append(f"{h}: {md:.0f} skoków ≈ {md*SEC_PER_JUMP/60:.0f} min")
    return "  |  ".join(out)
print("v6 (bez etapów 1–3), ceny 1500/6000/20000:        ", stat(False, {'K95':1500,'K125':6000,'K200':20000}, {}))
print("etapy 1–3, stare ceny, bez wyzwań:                ", stat(True, {'K95':1500,'K125':6000,'K200':20000}, {}))
print("PO (etap 4): ceny 2500/9000/25000 + wyzwania 3/5/8:", stat(True, {'K95':2500,'K125':9000,'K200':25000}, {'K95':3,'K125':5,'K200':8}))

# etap 5: gracz, który skacze wyłącznie szybkie konkursy (najgorszy przypadek dla ekonomii)
P4=({'K95':2500,'K125':9000,'K200':25000}, {'K95':3,'K125':5,'K200':8})
print("etap 5 przed poprawką: tylko szybkie konkursy, 400/250/…, bez limitu: ",
      stat(True, *P4, dict(prizes=[400,250,180,120,90,70,55,45,35,25], per_hour=None)))
print("etap 5 po poprawce: tylko szybkie konkursy, 150/100/…, 5 na godzinę:  ",
      stat(True, *P4, dict(prizes=[150,100,70,40,30,25,20,15,10,10], per_hour=5)))
