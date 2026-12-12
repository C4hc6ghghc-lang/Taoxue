"""Three campus entrance models built from their distinct elevations and site plans."""
from mesh import *
from random import uniform as U,choice as pick
ivory=0xffedcd
stone=0xded2ba
trim=0xb4b1a5
iron=0x273948
bronze=0xad713e
gold=0xffca56
red=0xe05339
jade=0x176659
ink=0x152e38
def title(code,x,y,z,w,h,col):
    M.quad([(x-w/2,y-h/2,z),(x+w/2,y-h/2,z),(x+w/2,y+h/2,z),(x-w/2,y+h/2,z)],col,code+'Title',[(0,1),(1,1),(1,0),(0,0)])
def pillar(x,z,y,h,r,col):
    tube((x,y,z),(x,y+h,z),r,col,r*.92,16)
    for dy,m,t in [(.12,1.39,.24),(.31,1.23,.14),(.46,1.1,.15),(h-.24,1.11,.12),(h-.1,1.27,.2)]:
        tube((x,y+dy-t/2,z),(x,y+dy+t/2,z),r*m,col,n=16)
def tree(x,z,s,y=.03):
    # Bifurcating trunks and overlapping clusters of sunlit leaves.
    bark=pick([0x705040,0x654231,0x885237])
    tube((x,y,z),(x+.08*s,y+s*2.36,z),.21*s,bark,.095*s)
    palette=pick([(0x437e54,0x77aa39,0xb8d740),(0x236859,0x439e53,0x8fcf40),(0x628037,0xa2c635,0xe6df52),(0x22645c,0x4b975c,0x88bf49)])
    for i in range(5):
        a=2*pi*i/5+U(-.3,.3)
        dx,dz=cos(a)*s*.92,sin(a)*s*.92
        h=U(2.15,3.12)
        tube((x,y+s*1.06,z),(x+dx,y+s*h,z+dz),s*.094,bark,s*.035,6)
        ball(x+dx,y+h*s,z+dz,s*.97,s*.93,s*.97,palette[0],8,'Leaves',noise=.17)
        ball(x+dx,y+(h+.56)*s,z+dz,s*.9,s*.81,s*.91,palette[1],8,'Leaves',noise=.18)
        for j in range(3):
            ball(x+dx+U(-.48,.48)*s,y+(h+U(.85,1.24))*s,z+dz+U(-.48,.48)*s,.5*s,.49*s,.51*s,palette[2],6,'Leaves',noise=.19)
    ball(x,y+4.06*s,z,1.35*s,1.35*s,1.31*s,palette[1],10,'Leaves',noise=.16)
    ball(x-.25*s,y+4.79*s,z,1.12*s,.76*s,1.15*s,palette[2],8,'Leaves',noise=.15)
def hedge(x,z,y=0,r=.57):
    for i in range(3):
        ball(x+(i-1)*r*.82,y+r*.36,z+U(-.22,.22),r*.87,r*U(.54,1.04),r*.84,pick([0x7eae3a,0x548241,0x3c914a,0x91c646]),7,'Leaves',noise=.14)
    for i in range(5):
        ball(x+U(-1,1)*r,y+r*.94,z+U(.12,.62)*r,.085,.1,.085,pick([0xffc558,0xff6150,0xffefad]),5)
def lamp(x,z,y=0):
    tube((x,y,z),(x,y+2.9,z),.069,iron,.042)
    tube((x,y,z),(x,y+.27,z),.155,iron,.106)
    for i in range(8):
        a=i*pi/8;b=(i+1)*pi/8
        tube((x,y+2.9+.34*sin(a),z+.34*(1-cos(a))),(x,y+2.9+.34*sin(b),z+.34*(1-cos(b))),.041,iron,n=6)
    tube((x,y+2.74,z+.68),(x,y+2.91,z+.68),.265,jade,.09,12)
    ball(x,y+2.71,z+.68,.15,.16,.15,0xffdc8b,10,'Glow')
    M.lamps.append([x,y+2.56,z+.68])
def bench(x,z):
    for i in range(4):box(x,.48,z-.25+i*.16,1.95,.086,.13,0xb67240)
    for i in range(3):box(x,.63+i*.15,z-.28,1.95,.12,.072,0xd98a4f)
    for i in [-.73,.73]:
        for j in [-.24,.23]:
            box(x+i,.24,z+j,.076,.5,.076,iron)
        box(x+i,.69,z-.32,.063,.65,.08,iron)
def fence(x,y,z,length):
    for h in [.14,1.45,1.7]:box(x,y+h,z,length,.064,.09,iron)
    for i in range(round(length/.16)):
        ix=x-length/2+i*.16
        box(ix,y+.93,z,.03,1.6,.036,iron)
        tube((ix,y+1.7,z),(ix,y+1.87,z),.044,bronze,.003,5)
def schoolhouse(x,z,w,h,color=0xe3a477):
    box(x,h/2,z,w,h,3,color,'Brick')
    for i in range(int(h/1.34)):
        y=.78+i*1.34
        box(x,y-.57,z,w+.1,.111,3.17,ivory)
        for dx in np.arange(-w/2+.78,w/2-.29,1.26):
            box(x+dx,y,z+1.51,.74,.95,.07,ivory)
            box(x+dx,y,z+1.56,.62,.84,.044,pick([0x355465,0x568088,0x427085]),'Window')
            box(x+dx,y,z+1.59,.038,.84,.04,stone)
    box(x,h,z,w+.4,.21,3.32,stone)
    box(x,h+.18,z,w+.13,.21,3.1,0x516170)
def bicycle(x,z,col):
    for i in [-1,1]:
        for k in range(18):
            a=k*pi/9;b=(k+1)*pi/9
            cx=x+.519*i
            p=(cx+.34*cos(a),.433+.34*sin(a),z)
            tube(p,(cx+.34*cos(b),.433+.34*sin(b),z),.037,ink,n=5)
            if k%2==0:tube(p,(cx,.433,z),.008,trim,n=4)
        tube((x+.52*i,.43,z),(x,.37,z),.035,col,n=6)
        tube((x+.52*i,.43,z),(x+(.39 if i>0 else -.13),1,z),.035,col,n=6)
    tube((x-.13,1,z),(x,.37,z),.043,col,n=6)
    tube((x-.085,.815,z),(x+.43,.865,z),.037,col,n=6)
    tube((x,.37,z),(x+.43,.865,z),.034,col,n=6)
    ball(x-.126,1,z,.168,.054,.105,iron,8)
    tube((x+.39,1,z),(x+.29,1.201,z),.026,iron,n=6)
    tube((x+.29,1.2,z-.24),(x+.29,1.2,z+.24),.03,iron,n=6)
    box(x+.582,.922,z,.304,.246,.27,bronze)
    box(x+.582,1.037,z,.335,.036,.3,gold)
def road(temple=False):
    box(0,-.54,0,26,1,19,0xd6cbb4)
    box(0,-.72,0,26.07,.09,19.06,0xba9674)
    box(0,-1.04,0,25.86,.12,18.9,0x735141)
    box(0,-.016,-.1,25.96,.03,18.78,0xc0b29e)
    for x in [-11,11]:
        box(x,.015,-3.0,3.98,.18,12.91,0x97b950,'Leaves')
        for z in [-7.6,-4.34,-1,2.1]:tree(x+U(-.57,.57),z,U(.87,1.36),.1)
        for z in [-5,-3,0,1.3,2.9]:hedge(x*.87,z,.12)
    for j in range(11):
        for i in range(-8,8):
            box((i+.5)*1.12,.011,j*.53-.42,1.102,.046,.513,pick([0xe1d6c6,0xd8c9b7,0xf2dfcf,0xe9dcca]))
    box(0,.005,7.05,26,.085,4.8,0x6a747b)
    for i in ([] if temple else range(-6,7)):box(i*2,.054,7,1.15,.015,.065,0xffde8f)
    for i in ([] if temple else range(-4,5)):
        box(i*.67,.056,5.91,.38,.013,1.65,0xfffae9)
        box(i*.67,.056,8.05,.38,.013,1.65,0xfffae9)
    for d in [-1,1]:
        for i in range(10):box(d*(3.5+i),.09,4.68,.97,.15,.2,stone)
        lamp(8*d,3.87)
        if not temple:bench(d*6.45,2.47)
        else:
            for i in range(3):
                box(d*(4.7+1.21*i),.31,2.46,.88,.59,.84,0xb76a47)
                box(d*(4.7+1.21*i),.59,2.46,.947,.1,.89,stone)
                hedge(d*(4.7+1.21*i),2.46,.671,.41)
                for j in range(8):ball(d*(4.7+1.21*i)+U(-.39,.39),1.12,2.46+U(-.3,.3),.086,.071,.085,pick([red,0xff849e,gold]),6)
        for i in range(3):hedge(d*(5+i*1.5),1.65)
        tree(11*d,4.13,.82)
        box(10.95*d,.108,4.1,3.36,.22,1.11,0x839944,'Leaves')
        for z in [-8.3,-5.35,-3.02]:tree(3.64*d,z,U(.76,1.14))
        for j in range(4):
            x=(j*.77+3.25)*d
            tube((x,.03,4.25),(x,.82,4.25),.083,iron)
            tube((x,.66,4.25),(x,.75,4.25),.086,gold)
    box(0,.002,-5.21,6.1,.048,8.5,0xa8b6ac)
    for i in range(120):
        x=U(-12,12);z=U(.8,9.19)
        box(x,.069 if z>4.65 else .046,z,.08,.008,.045,pick([0xe3b147,0xc0c644,0xf5d474,0xed8f4a]),yaw=U(-pi,pi))
def fudan():
    road()
    for d in [-1,1]:
        schoolhouse(d*7.1,-7.73,4.8,6.86,0xd28662)
        box(d*8,2.37,0,4.94,4.79,2.7,0xb95235,'Brick')
        box(d*8,.21,0,5.14,.42,2.84,stone)
        for side in [-1,1]:
            z=side*1.4
            box(d*7.85,2.55,z,1.52,3.66,.14,ink)
            for i in range(5):box(d*7.85-.73+i*.365,2.55,z*1.07,.085,3.74,.16,ivory)
            for i in range(10):box(d*7.85,.72+i*.405,z*1.08,1.55,.081,.15,ivory)
            for x in [3.39,5.43]:
                box(d*x,2.35,z,.56,4.74,.72,0xc05e42,'Brick')
                box(d*x,.11,z,.64,.24,.79,stone)
            for x in [6.05,6.64]:box(x*d,1.95,z*1.01,.5,.83,.057,bronze)
        for x in [4.4,2.76]:fence(x*d,0,1.13,1.48)
        for j in range(2):
            x=(4.39-j*1.64)*d
            ball(x,1,1.22,.31,.31,.055,bronze,12)
            M.quad([(x-.27,.73,1.29),(x+.27,.73,1.29),(x+.27,1.27,1.29),(x-.27,1.27,1.29)],ivory,'fdSeal',[(0,1),(1,1),(1,0),(0,0)])
        fence(11.5*d,0,0,3)
    box(0,4.15,0,11.3,1.3,3.04,ivory)
    for h,w,t,l,c in [(4.83,21.36,.23,3.9,trim),(5.04,21.57,.17,4.23,stone),(5.41,16.08,.59,3.55,ivory),(5.73,16.18,.076,3.6,trim)]:
        box(0,h,0,w,t,l,c)
    bicycle(-6.9,3.42,0xfbb521)
    bicycle(-5.7,3.87,0x16a6c3)
    for i in range(3):
        x=6.59+i*.51
        tube((x,0,3.67),(x,1.62,3.67),.037,iron)
        ball(x,1.59,3.67,.25,.25,.044,red,16)
        box(x,1.59,3.722,.365,.081,.036,ivory)
    title('fd',0,4.13,1.54,3.55,1.12,0x6a221a)
def lion(x,z,d):
    marble=0xeee4d3
    for y,w,h in [(.11,1.17,.22),(.34,1,.32),(.56,1.12,.14),(.69,1.19,.11)]:
        box(x,y,z,w,h,w*1.08,marble)
    for i in range(3):box(x,.37,z+.55,.45-i*.11,.23-i*.06,.035+i*.02,stone)
    ball(x,1.16,z-.03,.48,.57,.42,marble,16)
    for b in [-1,1]:
        ball(x+b*.32,.98,z-.15,.226,.278,.29,marble)
        ball(x+b*.24,1.09,z+.238,.14,.35,.14,marble,12,tilt=-b*.12)
        ball(x+b*.24,.82,z+.36,.17,.104,.19,marble)
        for j in range(3):ball(x+b*.24+(j-1)*.091,.812,z+.49,.047,.06,.084,marble,7)
    ball(x,1.73,z+.1,.49,.459,.444,marble,16)
    for i in range(21):
        a=2*pi*i/21
        cx=x+.479*cos(a);cy=1.76+.454*sin(a)
        ball(cx,cy,z+.09,.112,.105,.19,marble,8)
        ball(cx,cy,z+.25,.065,.065,.057,stone,8)
    for b in [-1,1]:
        ball(x+b*.188,1.782,z+.505,.088,.069,.06,0x7e7967)
        ball(x+b*.176,1.858,z+.476,.204,.067,.084,marble,tilt=b*.21)
        ball(x+b*.12,1.645,z+.498,.187,.095,.107,marble)
        ball(x+b*.257,2.065,z+.073,.178,.18,.095,marble)
    ball(x,1.515,z+.476,.231,.073,.072,0x645b4d)
    ball(x,1.68,z+.58,.092,.065,.05,trim)
    ball(x,1.44,z+.45,.221,.066,.094,marble)
    ball(x+d*.28,.89,z+.43,.153,.15,.144,stone)
def sjtu():
    road(True)
    for d in [-1,1]:
        for j in range(5):box(d*(3.8+j*1.81),.065,7.88,1.39,.016,.084,ivory)
    bicycle(-8.87,4.02,0xfb3922)
    bicycle(-10.46,3.943,0xeeb731)
    for x in [6.03,7.21,8.4]:
        tube((x,.04,4.33),(x,1.56,4.33),.084,iron)
        tube((x,1.38,4.33),(x,1.52,4.33),.095,gold)
    for i in range(4):box(7.18,.56+.19*i,4.33,2.32,.052,.047,iron)
    for d in [-1,1]:
        if d<0:schoolhouse(d*6.6,-7.35,5.7,7.6,0xc18b79)
        else:
            for i in range(6):tree(U(5.5,9.7),U(-8.3,-4.4),U(.9,1.43))
        for i in range(5):
            for j in [-1,1]:
                box(d*(3.61+i*.91),4.042,j*2.41,.845,.32,.173,0x0e5056)
                ball(d*(3.61+i*.91),4.042,j*2.534,.127,.142,.045,gold,8)
                for q in [-1,1]:
                    ball(d*(3.61+i*.91+q*.211),4.042,j*2.534,.089,.048,.046,ivory,8)
        box(d*5.13,1.9,0,5.71,3.8,3.85,0xd85f44,'Brick')
        box(d*5.13,.44,0,5.77,.88,3.93,0xc6c6b8)
        box(d*5.13,3.66,0,5.77,.23,3.97,0xffbd4b)
        for i in range(4):
            z=(1.25-i*.76)
            box(d*2.16,1.8,z,.26,3.57,.73,0x8e2920)
            for j in range(4):ball(d*2.009,.68+j*.8,z,.045,.05,.049,gold,6)
        for k in [-1,1]:
            pillar(d*2.25,k*1.98,0,3.92,.222,0xa42a23)
            box(d*2.28,3.69,2.12,.47,.64,.43,bronze)
        lion(3.23*d,3.22,d)
        fence(9.49*d,0,0,3)
        for x in [.54,1.53]:
            tube((d*x,3.39,1.23),(d*x,3.89,1.23),.02,bronze)
            ball(x*d,3.17,1.23,.35,.318,.33,0xff361b,16,'Glow')
            for y in [2.85,3.49]:box(x*d,y,1.23,.26,.08,.26,gold)
            for i in range(5):
                tube((x*d+i*.033-.06,2.58,1.23),(x*d+i*.033-.06,2.86,1.23),.013,red,n=5)
            M.lamps.append([x*d,2.69,1.22])
    box(0,4.04,0,16.17,.51,4.29,0x184948)
    for h,w,depth,c in [(3.8,16.3,4.36,gold),(4.17,16.51,4.6,red),(4.25,16.91,4.78,0x266f64)]:
        box(0,h,0,w,.088,depth,c)
    # Individual stepped painted brackets under the eaves.
    for k in [-1,1]:
        for i in range(-15,16):
            x=i*.529
            for j,c in enumerate([0xd06029,0xffdb8b,0x238a7e]):
                box(x,3.91+j*.116,k*(2.18+.093*j),.19+j*.098,.109,.28+.14*j,c)
            box(x,4.32,2.47*k,.131,.15,.51,0xe0b255)
        box(0,4.036,2.54*k,3.1,.48,.17,gold)
        box(0,4.039,2.56*k,2.92,.37,.185,0x10494a)
        for i in range(12):box(i*.22-1.21,4.04,2.67*k,.105,.105,.029,bronze, yaw=.32)
    # Sweeping hip-and-gable roof. Each glazed tile roll follows a concave eave.
    def roof(x,v,side):
        dx=max(0,(abs(x)-5.95)/2.77)
        return (x,4.47+1.72*(1-v)**1.56+.64*dx**2.45*(.33+.67*v),side*(.12+2.88*v))
    for side in [-1,1]:
        for i in range(88):
            x=-8.72+i*17.44/88
            color=pick([0x176b65,0x258074,0x337e72,0x337e76])
            for j in range(7):
                a=j/7;b=(j+1)/7;ex=x+17.44/88
                v=[roof(x,a,side),roof(x,b,side),roof(ex,b,side),roof(ex,a,side)]
                M.quad(v if side>0 else v[::-1],color)
                tube(v[0],v[1],.055,0x4f9b83,n=6)
            _,y,z=roof(x,1,side)
            ball(x,y,z,.081,.083,.076,0x73ab8c,6)
            tube(roof(x,1,side),roof(ex,1,side),.105,jade,n=6)
        for x in [-8.68,8.68]:
            for j in range(7):
                tube(roof(x,j/7,side),roof(x,(j+1)/7,side),.13,jade,n=8)
                a=roof(x,j/7,side);b=roof(x,(j+1)/7,side)
                M.quad([a,b,(x,4.21,b[2]),(x,4.21,a[2])],red)
            for j in range(6):
                ball(x,5.13+j*.078,side*(2.94+j*.064),.12-j*.014,.175,.112,jade,8)
    tube((-8.72,6.34,0),(8.72,6.34,0),.164,jade,n=12)
    for d in [-1,1]:
        for i in range(5):ball(d*(8.31+i*.068),6.48+i*.126,0,.28-i*.035,.17,.19,jade)
    box(2.816,2.285,1.99,.637,2.47,.103,ivory)
    # Four glyphs from the university's six-character horizontal master.
    for i,(a,b) in enumerate([(0.363,.531),(.531,.667),(.667,.849),(.849,1)]):
        y=3.087-.54*i
        M.quad([(2.562,y-.26,2.049),(3.07,y-.26,2.049),(3.07,y+.26,2.049),(2.562,y+.26,2.049)],ink,'sjTitle',[(a,1),(b,1),(b,0),(a,0)])
def arch(x,r,base,spring,top,z,depth):
    # The underside, arch bands and brick spandrels are connected around each opening.
    c=0xc26a50
    for i in range(28):
        a=i*pi/28;b=(i+1)*pi/28
        def point(t,s,k,extra=0):
            return (x+(r+s)*cos(t),spring+(r*.94+s)*sin(t),z+k*(depth/2+extra))
        for k in [-1,1]:
            p,q=point(a,0,k),point(b,0,k)
            M.quad([p,q,(q[0],top,q[2]),(p[0],top,p[2])],c,'Brick')
            M.quad([point(a,0,k,.045),point(a,.152,k,.045),point(b,.152,k,.045),point(b,0,k,.045)],ivory)
        M.quad([point(a,0,1),point(b,0,1),point(b,0,-1),point(a,0,-1)],stone)
    for d in [-1,1]:box(x+d*(r+.071),(spring+base)/2,z,.147,spring-base,depth+.09,ivory)
def zju():
    box(0,-.73,0,26,1.1,19,0xbda785)
    box(0,-1.29,0,25.85,.146,18.87,0x735141)
    box(0,-.01,-3.51,25.97,.68,11.96,stone)
    box(0,.775,-4.825,25.94,1.05,9.35,0xa8c85d,'Leaves')
    box(0,1.31,-3.26,25.9,.045,5.17,0xdbcdb5)
    # Five real openings, with a higher central arch.
    z=-2.28
    last=-12.86
    for x,r in [(-9.34,1.79),(-5,1.72),(0,2.38),(5,1.72),(9.34,1.79)]:
        spring=2.39 if x==0 else 2.35
        arch(x,r,1.3,spring,5.4,z,1.39)
        a=x-r
        box((last+a)/2,3.35,z,a-last,4.1,1.39,0xbe694f,'Brick')
        last=x+r
    box((last+12.86)/2,3.35,z,12.86-last,4.1,1.39,0xbe694f,'Brick')
    for y,h,d,c in [(5.22,.14,1.58,stone),(5.4,.21,1.65,ivory),(5.6,.23,1.69,trim),(5.76,.12,1.88,stone)]:
        box(0,y,z,25.9,h,d,c)
    for i in range(-50,51):box(i*.25,5.58,z,.105,.17,1.764,ivory)
    box(0,5.27,z,4.36,.79,1.85,stone)
    title('zj',0,5.28,-1.333,2.9,.625,0x742626)
    for d in [-1,1]:
        for x in [2.64,3.02,7.17,11.57,12.21]:
            pillar(d*x,-1.57,1.29,3.94,.178,ivory)
            box(x*d,1.49,-1.57,.52,.37,.6,stone)
        for i in range(3):tree((8.2+i*1.58)*d,-5.31,1.09+i*.103,1.3)
        tree(d*7.17,-.45,.66,1.27)
        for j in range(4):hedge(d*(8+j),.9,.4,.69)
        schoolhouse(9*d,-7.55,6,5.16)
        lamp(d*6.7,.68,.61)
        for i in range(9):box(d*5.73,1.24-i*.106,-.1+i*.229,1.4,.154,.245,stone)
        # Parallel bridges and pierced balustrades on both banks.
        box(10.13*d,.33,5.875,5.7,.615,7.1,0xd98869,'Brick')
        box(10.13*d,.69,5.875,5.77,.18,7.21,stone)
        for x in [7.35,12.89]:
            box(x*d,1.34,5.88,.19,.111,7.21,ivory)
            for i in range(26):
                box(x*d,1,2.38+i*.28,.177 if i%5==0 else .075,.67,.106,ivory)
        for i in range(3):tree(d*11.87,2.67+i*2.8,.72,.76)
        bench(9.7*d,5.5+.82*d)
        lamp(d*8.64,6.5,.77)
    M.quad([(-5,.36,2),(5,.36,2),(5,1.35,-.44),(-5,1.35,-.44)],0x9dbe4e,'Leaves')
    # Topiary follows the actual title strokes, projected onto the slope.
    mark=Image.open(root/'zjTitle.imageset/zjTitle.png').getchannel('A').resize((85,17))
    for j,i in np.argwhere(np.array(mark)>78):
        x=(i-42)*.107;zz=j*.129-.286
        box(x,1.29-.402*zz,zz,.124,.203,.145,pick([0x95294c,0x8d2b47,0xa33155]),'Leaves')
    for x,z,d in [(-3.55,6.08,1),(-2.57,6.9,1),(3.85,4.21,-1)]:
        ball(x,.133,z,.38,.224,.226,ivory,12)
        ball(x+d*.274,.342,z,.164,.15,.16,0x2d7870,12)
        ball(x+d*.407,.326,z,.139,.044,.119,gold,10)
        for k in [-1,1]:
            ball(x+d*.3,.372,z+k*.143,.026,.024,.027,ink,7)
            ball(x-d*.08,.17,z+k*.134,.254,.131,.12,0xe5c89d,10)
            tube((x-d*.25,.013,z+k*.18),(x-d*.91,.013,z+k*.44),.018,ivory,.004,5)
    box(0,.78,2.27,14.6,.075,.12,ivory)
    for i in range(70):box(i*.207-7.19,.54,2.28,.067,.425,.067,ivory)
    box(0,-.24,6,14.5,.12,7,0x196078)
    M.quad([(-7.28,-.035,9.5),(7.28,-.035,9.5),(7.28,-.035,2.39),(-7.28,-.035,2.39)],0x42cbcd,'Ripple',[(0,2),(3,2),(3,0),(0,0)])
    box(0,-.59,9.47,14.55,1.11,.04,0x2c9fae,'Ripple')
    for i in range(150):
        x=U(-7,7);zz=U(2.5,9.3)
        box(x,-.018,zz,U(.05,.42),.006,.034,pick([0xaffff5,0x75e8d8,0x278e9d]))
    for i in range(42):
        x=pick([-1,1])*U(6.2,7.1);zz=U(2.5,9.35)
        ball(x,.001,zz,.182,.029,.191,0x7bb640,8)
        if i%4==0:ball(x,.069,zz,.089,.1,.089,0xf392a1,7)
if __name__=='__main__':
    tile()
    for name,make in [('fd',fudan),('sj',sjtu),('zj',zju)]:
        random.seed(dict(fd=181,sj=7,zj=3)[name]);np.random.seed(3)
        M=Model()
        box,tube,ball=M.box,M.tube,M.ball
        make();M.save(name+'Model')
