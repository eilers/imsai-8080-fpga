import math
# Case: client off, module powered from USB (PC on), rail +3V3_J5 floating; LED D4 (red) via R22=1k to 0V is the only DC load
def led_i(v, vf1=1.75, i1=1e-3, n=2.0):   # diode model: 1 mA at vf1
    vt=0.02585*n
    return i1*math.exp((v-vf1)/vt)
def solve(sources, extra_load=None):
    # sources: list of (Vsrc, Rser). KCL at rail: sum((Vs-Vr)/R) = I_led_branch(Vr) [R22 + LED]
    lo,hi=0.0,5.0
    for _ in range(200):
        vr=(lo+hi)/2
        inj=sum((vs-vr)/r for vs,r in sources if vs>vr)
        # LED branch: find current i with vr = i*1000 + Vled(i)
        a,b=0.0,5e-3
        for _ in range(100):
            i=(a+b)/2
            vled=0.02585*2.0*math.log(i/1e-3+1e-30)+1.75 if i>0 else 0
            if i*1000+vled < vr: a=i
            else: b=i
        iled=a if vr>1.0 else 0
        if inj>iled: lo=vr
        else: hi=vr
    vr=(lo+hi)/2
    inj=sum((vs-vr)/r for vs,r in sources if vs>vr)
    return vr,inj
for name,V in (('5 V module',5.0),('3.3 V module',3.3)):
    s=[(V,330+47000),(V,330+47000)]            # TXD -> R33, DTR -> R35 (R44 fitted)
    s+= [(V,200e3+10e3)]*2 if V==5.0 else [(V,200e3+10e3)]*2   # FT232R-type module inputs: 200k internal pull-up to VCCIO + R19/R32 10k
    vr,i=solve(s)
    i0=sum(vs/r for vs,r in s)
    print(name,'rail floats to %.2f V, total injected %.0f uA; if client holds rail at 0 V: %.0f uA'%(vr,i*1e6,i0*1e6))
    # per line at 0 V
print('per output line at rail 0 V, 5 V:',5/(330+47000)*1e6,'uA; 3.3 V:',3.3/(330+47000)*1e6)
print('worst case if module inputs have a strong 10k pull-up to 5V (not FT232R: 200k):', 2*5/(10e3+10e3)*1e6,'uA extra')
# LED currents
for name,vf in (('rot AlGaInP 1.8',1.8),('gelb 2.0',2.0),('gruen GaP/AlGaInP 2.1',2.1),('gruen InGaN 3.0',3.0)):
    print(name,[round((3.3-vf)/R*1e3,2) for R in (1000,680,470,330,220)],'mA at 1k,680,470,330,220')
