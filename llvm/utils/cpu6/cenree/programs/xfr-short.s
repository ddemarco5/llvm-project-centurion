# Flags and data of the short transfer forms that CPU6ShrinkInstrs
# selects in place of XFR and STR (OPTIMIZATION_PLAN O4.1). Each form
# runs on 0, 0x8000 and 0x1234 with the opposite flags preset; f<n> is
# the flags after it (1 = Value (zero), 2 = Minus, 0 = neither), v<n> the
# register loaded or the word stored. LDAB/LDBB write only the low byte
# of a register holding 0xffff. tstart..tend times each XFR/STR form
# next to its short form (window.__log). X, the return address, is saved.
#   image.py xfr-short.s -o build/cenree/xfr-short
# CENREE-EXPECT: f0=0001
# CENREE-EXPECT: v0=0000
# CENREE-EXPECT: f1=0002
# CENREE-EXPECT: v1=8000
# CENREE-EXPECT: f2=0000
# CENREE-EXPECT: v2=1234
# CENREE-EXPECT: f3=0001
# CENREE-EXPECT: v3=0000
# CENREE-EXPECT: f4=0002
# CENREE-EXPECT: v4=8000
# CENREE-EXPECT: f5=0000
# CENREE-EXPECT: v5=1234
# CENREE-EXPECT: f6=0001
# CENREE-EXPECT: v6=0000
# CENREE-EXPECT: f7=0002
# CENREE-EXPECT: v7=8000
# CENREE-EXPECT: f8=0000
# CENREE-EXPECT: v8=1234
# CENREE-EXPECT: f9=0001
# CENREE-EXPECT: v9=0000
# CENREE-EXPECT: f10=0002
# CENREE-EXPECT: v10=8000
# CENREE-EXPECT: f11=0000
# CENREE-EXPECT: v11=1234
# CENREE-EXPECT: f12=0001
# CENREE-EXPECT: v12=0000
# CENREE-EXPECT: f13=0002
# CENREE-EXPECT: v13=8000
# CENREE-EXPECT: f14=0000
# CENREE-EXPECT: v14=1234
# CENREE-EXPECT: f15=0001
# CENREE-EXPECT: v15=0000
# CENREE-EXPECT: f16=0002
# CENREE-EXPECT: v16=8000
# CENREE-EXPECT: f17=0000
# CENREE-EXPECT: v17=1234
# CENREE-EXPECT: f18=0001
# CENREE-EXPECT: v18=0000
# CENREE-EXPECT: f19=0002
# CENREE-EXPECT: v19=8000
# CENREE-EXPECT: f20=0000
# CENREE-EXPECT: v20=1234
# CENREE-EXPECT: f21=0001
# CENREE-EXPECT: v21=0000
# CENREE-EXPECT: f22=0002
# CENREE-EXPECT: v22=8000
# CENREE-EXPECT: f23=0000
# CENREE-EXPECT: v23=1234
# CENREE-EXPECT: f24=0001
# CENREE-EXPECT: v24=0000
# CENREE-EXPECT: f25=0002
# CENREE-EXPECT: v25=8000
# CENREE-EXPECT: f26=0000
# CENREE-EXPECT: v26=1234
# CENREE-EXPECT: f27=0001
# CENREE-EXPECT: v27=0000
# CENREE-EXPECT: f28=0002
# CENREE-EXPECT: v28=8000
# CENREE-EXPECT: f29=0000
# CENREE-EXPECT: v29=1234
# CENREE-EXPECT: f30=0001
# CENREE-EXPECT: v30=0000
# CENREE-EXPECT: f31=0002
# CENREE-EXPECT: v31=8000
# CENREE-EXPECT: f32=0000
# CENREE-EXPECT: v32=1234
# CENREE-EXPECT: f33=0001
# CENREE-EXPECT: v33=0000
# CENREE-EXPECT: f34=0002
# CENREE-EXPECT: v34=8000
# CENREE-EXPECT: f35=0000
# CENREE-EXPECT: v35=1234
# CENREE-EXPECT: f36=0001
# CENREE-EXPECT: v36=0000
# CENREE-EXPECT: f37=0002
# CENREE-EXPECT: v37=8000
# CENREE-EXPECT: f38=0000
# CENREE-EXPECT: v38=1234
# CENREE-EXPECT: f39=0001
# CENREE-EXPECT: v39=0000
# CENREE-EXPECT: f40=0002
# CENREE-EXPECT: v40=8000
# CENREE-EXPECT: f41=0000
# CENREE-EXPECT: v41=1234
# CENREE-EXPECT: f42=0001
# CENREE-EXPECT: v42=0000
# CENREE-EXPECT: f43=0002
# CENREE-EXPECT: v43=8000
# CENREE-EXPECT: f44=0000
# CENREE-EXPECT: v44=1234
# CENREE-EXPECT: f45=0001
# CENREE-EXPECT: v45=0000
# CENREE-EXPECT: f46=0002
# CENREE-EXPECT: v46=8000
# CENREE-EXPECT: f47=0000
# CENREE-EXPECT: v47=1234
# CENREE-EXPECT: f48=0001
# CENREE-EXPECT: v48=0000
# CENREE-EXPECT: f49=0002
# CENREE-EXPECT: v49=8000
# CENREE-EXPECT: f50=0000
# CENREE-EXPECT: v50=1234
# CENREE-EXPECT: f51=0001
# CENREE-EXPECT: v51=0000
# CENREE-EXPECT: f52=0002
# CENREE-EXPECT: v52=8000
# CENREE-EXPECT: f53=0000
# CENREE-EXPECT: v53=1234
# CENREE-EXPECT: f54=0001
# CENREE-EXPECT: v54=0000
# CENREE-EXPECT: f55=0002
# CENREE-EXPECT: v55=8000
# CENREE-EXPECT: f56=0000
# CENREE-EXPECT: v56=1234
# CENREE-EXPECT: f57=0001
# CENREE-EXPECT: v57=0000
# CENREE-EXPECT: f58=0002
# CENREE-EXPECT: v58=8000
# CENREE-EXPECT: f59=0000
# CENREE-EXPECT: v59=1234
# CENREE-EXPECT: f60=0001
# CENREE-EXPECT: v60=0000
# CENREE-EXPECT: f61=0002
# CENREE-EXPECT: v61=8000
# CENREE-EXPECT: f62=0000
# CENREE-EXPECT: v62=1234
# CENREE-EXPECT: f63=0001
# CENREE-EXPECT: v63=ff00
# CENREE-EXPECT: f64=0002
# CENREE-EXPECT: v64=ff80
# CENREE-EXPECT: f65=0000
# CENREE-EXPECT: v65=ff12
# CENREE-EXPECT: f66=0001
# CENREE-EXPECT: v66=ff00
# CENREE-EXPECT: f67=0002
# CENREE-EXPECT: v67=ff80
# CENREE-EXPECT: f68=0000
# CENREE-EXPECT: v68=ff12

	.text
	.globl	main
main:
	STK	X,1
	DCR	S,3
# LDA imm value 0x0000
	XFR	Z,src
	XFR	A,-1
	XFR	C,-1
	LDA	0
	BM	m0
	BZ	z0
	CLR	C,0
	JMP	(d0)
z0:	CLR	C,1
	JMP	(d0)
m0:	BZ	mz0
	CLR	C,2
	JMP	(d0)
mz0:	CLR	C,3
d0:
	STR	C,(f0)
	STR	A,(v0)
# LDA imm value 0x8000
	XFR	Z,src
	XFR	A,-1
	XFR	C,0
	LDA	32768
	BM	m1
	BZ	z1
	CLR	C,0
	JMP	(d1)
z1:	CLR	C,1
	JMP	(d1)
m1:	BZ	mz1
	CLR	C,2
	JMP	(d1)
mz1:	CLR	C,3
d1:
	STR	C,(f1)
	STR	A,(v1)
# LDA imm value 0x1234
	XFR	Z,src
	XFR	A,-1
	XFR	C,0
	LDA	4660
	BM	m2
	BZ	z2
	CLR	C,0
	JMP	(d2)
z2:	CLR	C,1
	JMP	(d2)
m2:	BZ	mz2
	CLR	C,2
	JMP	(d2)
mz2:	CLR	C,3
d2:
	STR	C,(f2)
	STR	A,(v2)
# LDA abs value 0x0000
	XFR	Z,src
	XFR	C,0
	STR	C,(src)
	XFR	A,-1
	XFR	C,-1
	LDA	(src)
	BM	m3
	BZ	z3
	CLR	C,0
	JMP	(d3)
z3:	CLR	C,1
	JMP	(d3)
m3:	BZ	mz3
	CLR	C,2
	JMP	(d3)
mz3:	CLR	C,3
d3:
	STR	C,(f3)
	STR	A,(v3)
# LDA abs value 0x8000
	XFR	Z,src
	XFR	C,-32768
	STR	C,(src)
	XFR	A,-1
	XFR	C,0
	LDA	(src)
	BM	m4
	BZ	z4
	CLR	C,0
	JMP	(d4)
z4:	CLR	C,1
	JMP	(d4)
m4:	BZ	mz4
	CLR	C,2
	JMP	(d4)
mz4:	CLR	C,3
d4:
	STR	C,(f4)
	STR	A,(v4)
# LDA abs value 0x1234
	XFR	Z,src
	XFR	C,4660
	STR	C,(src)
	XFR	A,-1
	XFR	C,0
	LDA	(src)
	BM	m5
	BZ	z5
	CLR	C,0
	JMP	(d5)
z5:	CLR	C,1
	JMP	(d5)
m5:	BZ	mz5
	CLR	C,2
	JMP	(d5)
mz5:	CLR	C,3
d5:
	STR	C,(f5)
	STR	A,(v5)
# LDA sidx value 0x0000
	XFR	Z,src
	XFR	C,0
	STR	C,(S),2
	XFR	A,-1
	XFR	C,-1
	LDA	(S),2
	BM	m6
	BZ	z6
	CLR	C,0
	JMP	(d6)
z6:	CLR	C,1
	JMP	(d6)
m6:	BZ	mz6
	CLR	C,2
	JMP	(d6)
mz6:	CLR	C,3
d6:
	STR	C,(f6)
	STR	A,(v6)
# LDA sidx value 0x8000
	XFR	Z,src
	XFR	C,-32768
	STR	C,(S),2
	XFR	A,-1
	XFR	C,0
	LDA	(S),2
	BM	m7
	BZ	z7
	CLR	C,0
	JMP	(d7)
z7:	CLR	C,1
	JMP	(d7)
m7:	BZ	mz7
	CLR	C,2
	JMP	(d7)
mz7:	CLR	C,3
d7:
	STR	C,(f7)
	STR	A,(v7)
# LDA sidx value 0x1234
	XFR	Z,src
	XFR	C,4660
	STR	C,(S),2
	XFR	A,-1
	XFR	C,0
	LDA	(S),2
	BM	m8
	BZ	z8
	CLR	C,0
	JMP	(d8)
z8:	CLR	C,1
	JMP	(d8)
m8:	BZ	mz8
	CLR	C,2
	JMP	(d8)
mz8:	CLR	C,3
d8:
	STR	C,(f8)
	STR	A,(v8)
# LDA z0 value 0x0000
	XFR	Z,src
	XFR	C,0
	STR	C,(src)
	XFR	A,-1
	XFR	C,-1
	LDA	(Z)
	BM	m9
	BZ	z9
	CLR	C,0
	JMP	(d9)
z9:	CLR	C,1
	JMP	(d9)
m9:	BZ	mz9
	CLR	C,2
	JMP	(d9)
mz9:	CLR	C,3
d9:
	STR	C,(f9)
	STR	A,(v9)
# LDA z0 value 0x8000
	XFR	Z,src
	XFR	C,-32768
	STR	C,(src)
	XFR	A,-1
	XFR	C,0
	LDA	(Z)
	BM	m10
	BZ	z10
	CLR	C,0
	JMP	(d10)
z10:	CLR	C,1
	JMP	(d10)
m10:	BZ	mz10
	CLR	C,2
	JMP	(d10)
mz10:	CLR	C,3
d10:
	STR	C,(f10)
	STR	A,(v10)
# LDA z0 value 0x1234
	XFR	Z,src
	XFR	C,4660
	STR	C,(src)
	XFR	A,-1
	XFR	C,0
	LDA	(Z)
	BM	m11
	BZ	z11
	CLR	C,0
	JMP	(d11)
z11:	CLR	C,1
	JMP	(d11)
m11:	BZ	mz11
	CLR	C,2
	JMP	(d11)
mz11:	CLR	C,3
d11:
	STR	C,(f11)
	STR	A,(v11)
# STA abs value 0x0000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	A,0
	XFR	Z,src
	XFR	C,-1
	STA	(src)
	BM	m12
	BZ	z12
	CLR	C,0
	JMP	(d12)
z12:	CLR	C,1
	JMP	(d12)
m12:	BZ	mz12
	CLR	C,2
	JMP	(d12)
mz12:	CLR	C,3
d12:
	STR	C,(f12)
	XFR	(src),C
	STR	C,(v12)
# STA abs value 0x8000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	A,-32768
	XFR	Z,src
	XFR	C,0
	STA	(src)
	BM	m13
	BZ	z13
	CLR	C,0
	JMP	(d13)
z13:	CLR	C,1
	JMP	(d13)
m13:	BZ	mz13
	CLR	C,2
	JMP	(d13)
mz13:	CLR	C,3
d13:
	STR	C,(f13)
	XFR	(src),C
	STR	C,(v13)
# STA abs value 0x1234
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	A,4660
	XFR	Z,src
	XFR	C,0
	STA	(src)
	BM	m14
	BZ	z14
	CLR	C,0
	JMP	(d14)
z14:	CLR	C,1
	JMP	(d14)
m14:	BZ	mz14
	CLR	C,2
	JMP	(d14)
mz14:	CLR	C,3
d14:
	STR	C,(f14)
	XFR	(src),C
	STR	C,(v14)
# STA sidx value 0x0000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	A,0
	XFR	Z,src
	XFR	C,-1
	STA	(S),2
	BM	m15
	BZ	z15
	CLR	C,0
	JMP	(d15)
z15:	CLR	C,1
	JMP	(d15)
m15:	BZ	mz15
	CLR	C,2
	JMP	(d15)
mz15:	CLR	C,3
d15:
	STR	C,(f15)
	XFR	(S),C,2
	STR	C,(v15)
# STA sidx value 0x8000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	A,-32768
	XFR	Z,src
	XFR	C,0
	STA	(S),2
	BM	m16
	BZ	z16
	CLR	C,0
	JMP	(d16)
z16:	CLR	C,1
	JMP	(d16)
m16:	BZ	mz16
	CLR	C,2
	JMP	(d16)
mz16:	CLR	C,3
d16:
	STR	C,(f16)
	XFR	(S),C,2
	STR	C,(v16)
# STA sidx value 0x1234
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	A,4660
	XFR	Z,src
	XFR	C,0
	STA	(S),2
	BM	m17
	BZ	z17
	CLR	C,0
	JMP	(d17)
z17:	CLR	C,1
	JMP	(d17)
m17:	BZ	mz17
	CLR	C,2
	JMP	(d17)
mz17:	CLR	C,3
d17:
	STR	C,(f17)
	XFR	(S),C,2
	STR	C,(v17)
# STA z0 value 0x0000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	A,0
	XFR	Z,src
	XFR	C,-1
	STA	(Z)
	BM	m18
	BZ	z18
	CLR	C,0
	JMP	(d18)
z18:	CLR	C,1
	JMP	(d18)
m18:	BZ	mz18
	CLR	C,2
	JMP	(d18)
mz18:	CLR	C,3
d18:
	STR	C,(f18)
	XFR	(src),C
	STR	C,(v18)
# STA z0 value 0x8000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	A,-32768
	XFR	Z,src
	XFR	C,0
	STA	(Z)
	BM	m19
	BZ	z19
	CLR	C,0
	JMP	(d19)
z19:	CLR	C,1
	JMP	(d19)
m19:	BZ	mz19
	CLR	C,2
	JMP	(d19)
mz19:	CLR	C,3
d19:
	STR	C,(f19)
	XFR	(src),C
	STR	C,(v19)
# STA z0 value 0x1234
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	A,4660
	XFR	Z,src
	XFR	C,0
	STA	(Z)
	BM	m20
	BZ	z20
	CLR	C,0
	JMP	(d20)
z20:	CLR	C,1
	JMP	(d20)
m20:	BZ	mz20
	CLR	C,2
	JMP	(d20)
mz20:	CLR	C,3
d20:
	STR	C,(f20)
	XFR	(src),C
	STR	C,(v20)
# LDB imm value 0x0000
	XFR	Z,src
	XFR	B,-1
	XFR	C,-1
	LDB	0
	BM	m21
	BZ	z21
	CLR	C,0
	JMP	(d21)
z21:	CLR	C,1
	JMP	(d21)
m21:	BZ	mz21
	CLR	C,2
	JMP	(d21)
mz21:	CLR	C,3
d21:
	STR	C,(f21)
	STR	B,(v21)
# LDB imm value 0x8000
	XFR	Z,src
	XFR	B,-1
	XFR	C,0
	LDB	32768
	BM	m22
	BZ	z22
	CLR	C,0
	JMP	(d22)
z22:	CLR	C,1
	JMP	(d22)
m22:	BZ	mz22
	CLR	C,2
	JMP	(d22)
mz22:	CLR	C,3
d22:
	STR	C,(f22)
	STR	B,(v22)
# LDB imm value 0x1234
	XFR	Z,src
	XFR	B,-1
	XFR	C,0
	LDB	4660
	BM	m23
	BZ	z23
	CLR	C,0
	JMP	(d23)
z23:	CLR	C,1
	JMP	(d23)
m23:	BZ	mz23
	CLR	C,2
	JMP	(d23)
mz23:	CLR	C,3
d23:
	STR	C,(f23)
	STR	B,(v23)
# LDB abs value 0x0000
	XFR	Z,src
	XFR	C,0
	STR	C,(src)
	XFR	B,-1
	XFR	C,-1
	LDB	(src)
	BM	m24
	BZ	z24
	CLR	C,0
	JMP	(d24)
z24:	CLR	C,1
	JMP	(d24)
m24:	BZ	mz24
	CLR	C,2
	JMP	(d24)
mz24:	CLR	C,3
d24:
	STR	C,(f24)
	STR	B,(v24)
# LDB abs value 0x8000
	XFR	Z,src
	XFR	C,-32768
	STR	C,(src)
	XFR	B,-1
	XFR	C,0
	LDB	(src)
	BM	m25
	BZ	z25
	CLR	C,0
	JMP	(d25)
z25:	CLR	C,1
	JMP	(d25)
m25:	BZ	mz25
	CLR	C,2
	JMP	(d25)
mz25:	CLR	C,3
d25:
	STR	C,(f25)
	STR	B,(v25)
# LDB abs value 0x1234
	XFR	Z,src
	XFR	C,4660
	STR	C,(src)
	XFR	B,-1
	XFR	C,0
	LDB	(src)
	BM	m26
	BZ	z26
	CLR	C,0
	JMP	(d26)
z26:	CLR	C,1
	JMP	(d26)
m26:	BZ	mz26
	CLR	C,2
	JMP	(d26)
mz26:	CLR	C,3
d26:
	STR	C,(f26)
	STR	B,(v26)
# LDB sidx value 0x0000
	XFR	Z,src
	XFR	C,0
	STR	C,(S),2
	XFR	B,-1
	XFR	C,-1
	LDB	(S),2
	BM	m27
	BZ	z27
	CLR	C,0
	JMP	(d27)
z27:	CLR	C,1
	JMP	(d27)
m27:	BZ	mz27
	CLR	C,2
	JMP	(d27)
mz27:	CLR	C,3
d27:
	STR	C,(f27)
	STR	B,(v27)
# LDB sidx value 0x8000
	XFR	Z,src
	XFR	C,-32768
	STR	C,(S),2
	XFR	B,-1
	XFR	C,0
	LDB	(S),2
	BM	m28
	BZ	z28
	CLR	C,0
	JMP	(d28)
z28:	CLR	C,1
	JMP	(d28)
m28:	BZ	mz28
	CLR	C,2
	JMP	(d28)
mz28:	CLR	C,3
d28:
	STR	C,(f28)
	STR	B,(v28)
# LDB sidx value 0x1234
	XFR	Z,src
	XFR	C,4660
	STR	C,(S),2
	XFR	B,-1
	XFR	C,0
	LDB	(S),2
	BM	m29
	BZ	z29
	CLR	C,0
	JMP	(d29)
z29:	CLR	C,1
	JMP	(d29)
m29:	BZ	mz29
	CLR	C,2
	JMP	(d29)
mz29:	CLR	C,3
d29:
	STR	C,(f29)
	STR	B,(v29)
# LDB z0 value 0x0000
	XFR	Z,src
	XFR	C,0
	STR	C,(src)
	XFR	B,-1
	XFR	C,-1
	LDB	(Z)
	BM	m30
	BZ	z30
	CLR	C,0
	JMP	(d30)
z30:	CLR	C,1
	JMP	(d30)
m30:	BZ	mz30
	CLR	C,2
	JMP	(d30)
mz30:	CLR	C,3
d30:
	STR	C,(f30)
	STR	B,(v30)
# LDB z0 value 0x8000
	XFR	Z,src
	XFR	C,-32768
	STR	C,(src)
	XFR	B,-1
	XFR	C,0
	LDB	(Z)
	BM	m31
	BZ	z31
	CLR	C,0
	JMP	(d31)
z31:	CLR	C,1
	JMP	(d31)
m31:	BZ	mz31
	CLR	C,2
	JMP	(d31)
mz31:	CLR	C,3
d31:
	STR	C,(f31)
	STR	B,(v31)
# LDB z0 value 0x1234
	XFR	Z,src
	XFR	C,4660
	STR	C,(src)
	XFR	B,-1
	XFR	C,0
	LDB	(Z)
	BM	m32
	BZ	z32
	CLR	C,0
	JMP	(d32)
z32:	CLR	C,1
	JMP	(d32)
m32:	BZ	mz32
	CLR	C,2
	JMP	(d32)
mz32:	CLR	C,3
d32:
	STR	C,(f32)
	STR	B,(v32)
# STB abs value 0x0000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	B,0
	XFR	Z,src
	XFR	C,-1
	STB	(src)
	BM	m33
	BZ	z33
	CLR	C,0
	JMP	(d33)
z33:	CLR	C,1
	JMP	(d33)
m33:	BZ	mz33
	CLR	C,2
	JMP	(d33)
mz33:	CLR	C,3
d33:
	STR	C,(f33)
	XFR	(src),C
	STR	C,(v33)
# STB abs value 0x8000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	B,-32768
	XFR	Z,src
	XFR	C,0
	STB	(src)
	BM	m34
	BZ	z34
	CLR	C,0
	JMP	(d34)
z34:	CLR	C,1
	JMP	(d34)
m34:	BZ	mz34
	CLR	C,2
	JMP	(d34)
mz34:	CLR	C,3
d34:
	STR	C,(f34)
	XFR	(src),C
	STR	C,(v34)
# STB abs value 0x1234
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	B,4660
	XFR	Z,src
	XFR	C,0
	STB	(src)
	BM	m35
	BZ	z35
	CLR	C,0
	JMP	(d35)
z35:	CLR	C,1
	JMP	(d35)
m35:	BZ	mz35
	CLR	C,2
	JMP	(d35)
mz35:	CLR	C,3
d35:
	STR	C,(f35)
	XFR	(src),C
	STR	C,(v35)
# STB sidx value 0x0000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	B,0
	XFR	Z,src
	XFR	C,-1
	STB	(S),2
	BM	m36
	BZ	z36
	CLR	C,0
	JMP	(d36)
z36:	CLR	C,1
	JMP	(d36)
m36:	BZ	mz36
	CLR	C,2
	JMP	(d36)
mz36:	CLR	C,3
d36:
	STR	C,(f36)
	XFR	(S),C,2
	STR	C,(v36)
# STB sidx value 0x8000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	B,-32768
	XFR	Z,src
	XFR	C,0
	STB	(S),2
	BM	m37
	BZ	z37
	CLR	C,0
	JMP	(d37)
z37:	CLR	C,1
	JMP	(d37)
m37:	BZ	mz37
	CLR	C,2
	JMP	(d37)
mz37:	CLR	C,3
d37:
	STR	C,(f37)
	XFR	(S),C,2
	STR	C,(v37)
# STB sidx value 0x1234
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	B,4660
	XFR	Z,src
	XFR	C,0
	STB	(S),2
	BM	m38
	BZ	z38
	CLR	C,0
	JMP	(d38)
z38:	CLR	C,1
	JMP	(d38)
m38:	BZ	mz38
	CLR	C,2
	JMP	(d38)
mz38:	CLR	C,3
d38:
	STR	C,(f38)
	XFR	(S),C,2
	STR	C,(v38)
# STB z0 value 0x0000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	B,0
	XFR	Z,src
	XFR	C,-1
	STB	(Z)
	BM	m39
	BZ	z39
	CLR	C,0
	JMP	(d39)
z39:	CLR	C,1
	JMP	(d39)
m39:	BZ	mz39
	CLR	C,2
	JMP	(d39)
mz39:	CLR	C,3
d39:
	STR	C,(f39)
	XFR	(src),C
	STR	C,(v39)
# STB z0 value 0x8000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	B,-32768
	XFR	Z,src
	XFR	C,0
	STB	(Z)
	BM	m40
	BZ	z40
	CLR	C,0
	JMP	(d40)
z40:	CLR	C,1
	JMP	(d40)
m40:	BZ	mz40
	CLR	C,2
	JMP	(d40)
mz40:	CLR	C,3
d40:
	STR	C,(f40)
	XFR	(src),C
	STR	C,(v40)
# STB z0 value 0x1234
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	B,4660
	XFR	Z,src
	XFR	C,0
	STB	(Z)
	BM	m41
	BZ	z41
	CLR	C,0
	JMP	(d41)
z41:	CLR	C,1
	JMP	(d41)
m41:	BZ	mz41
	CLR	C,2
	JMP	(d41)
mz41:	CLR	C,3
d41:
	STR	C,(f41)
	XFR	(src),C
	STR	C,(v41)
# LDX imm value 0x0000
	XFR	Z,src
	XFR	X,-1
	XFR	C,-1
	LDX	0
	BM	m42
	BZ	z42
	CLR	C,0
	JMP	(d42)
z42:	CLR	C,1
	JMP	(d42)
m42:	BZ	mz42
	CLR	C,2
	JMP	(d42)
mz42:	CLR	C,3
d42:
	STR	C,(f42)
	STR	X,(v42)
# LDX imm value 0x8000
	XFR	Z,src
	XFR	X,-1
	XFR	C,0
	LDX	32768
	BM	m43
	BZ	z43
	CLR	C,0
	JMP	(d43)
z43:	CLR	C,1
	JMP	(d43)
m43:	BZ	mz43
	CLR	C,2
	JMP	(d43)
mz43:	CLR	C,3
d43:
	STR	C,(f43)
	STR	X,(v43)
# LDX imm value 0x1234
	XFR	Z,src
	XFR	X,-1
	XFR	C,0
	LDX	4660
	BM	m44
	BZ	z44
	CLR	C,0
	JMP	(d44)
z44:	CLR	C,1
	JMP	(d44)
m44:	BZ	mz44
	CLR	C,2
	JMP	(d44)
mz44:	CLR	C,3
d44:
	STR	C,(f44)
	STR	X,(v44)
# LDX abs value 0x0000
	XFR	Z,src
	XFR	C,0
	STR	C,(src)
	XFR	X,-1
	XFR	C,-1
	LDX	(src)
	BM	m45
	BZ	z45
	CLR	C,0
	JMP	(d45)
z45:	CLR	C,1
	JMP	(d45)
m45:	BZ	mz45
	CLR	C,2
	JMP	(d45)
mz45:	CLR	C,3
d45:
	STR	C,(f45)
	STR	X,(v45)
# LDX abs value 0x8000
	XFR	Z,src
	XFR	C,-32768
	STR	C,(src)
	XFR	X,-1
	XFR	C,0
	LDX	(src)
	BM	m46
	BZ	z46
	CLR	C,0
	JMP	(d46)
z46:	CLR	C,1
	JMP	(d46)
m46:	BZ	mz46
	CLR	C,2
	JMP	(d46)
mz46:	CLR	C,3
d46:
	STR	C,(f46)
	STR	X,(v46)
# LDX abs value 0x1234
	XFR	Z,src
	XFR	C,4660
	STR	C,(src)
	XFR	X,-1
	XFR	C,0
	LDX	(src)
	BM	m47
	BZ	z47
	CLR	C,0
	JMP	(d47)
z47:	CLR	C,1
	JMP	(d47)
m47:	BZ	mz47
	CLR	C,2
	JMP	(d47)
mz47:	CLR	C,3
d47:
	STR	C,(f47)
	STR	X,(v47)
# LDX sidx value 0x0000
	XFR	Z,src
	XFR	C,0
	STR	C,(S),2
	XFR	X,-1
	XFR	C,-1
	LDX	(S),2
	BM	m48
	BZ	z48
	CLR	C,0
	JMP	(d48)
z48:	CLR	C,1
	JMP	(d48)
m48:	BZ	mz48
	CLR	C,2
	JMP	(d48)
mz48:	CLR	C,3
d48:
	STR	C,(f48)
	STR	X,(v48)
# LDX sidx value 0x8000
	XFR	Z,src
	XFR	C,-32768
	STR	C,(S),2
	XFR	X,-1
	XFR	C,0
	LDX	(S),2
	BM	m49
	BZ	z49
	CLR	C,0
	JMP	(d49)
z49:	CLR	C,1
	JMP	(d49)
m49:	BZ	mz49
	CLR	C,2
	JMP	(d49)
mz49:	CLR	C,3
d49:
	STR	C,(f49)
	STR	X,(v49)
# LDX sidx value 0x1234
	XFR	Z,src
	XFR	C,4660
	STR	C,(S),2
	XFR	X,-1
	XFR	C,0
	LDX	(S),2
	BM	m50
	BZ	z50
	CLR	C,0
	JMP	(d50)
z50:	CLR	C,1
	JMP	(d50)
m50:	BZ	mz50
	CLR	C,2
	JMP	(d50)
mz50:	CLR	C,3
d50:
	STR	C,(f50)
	STR	X,(v50)
# LDX z0 value 0x0000
	XFR	Z,src
	XFR	C,0
	STR	C,(src)
	XFR	X,-1
	XFR	C,-1
	LDX	(Z)
	BM	m51
	BZ	z51
	CLR	C,0
	JMP	(d51)
z51:	CLR	C,1
	JMP	(d51)
m51:	BZ	mz51
	CLR	C,2
	JMP	(d51)
mz51:	CLR	C,3
d51:
	STR	C,(f51)
	STR	X,(v51)
# LDX z0 value 0x8000
	XFR	Z,src
	XFR	C,-32768
	STR	C,(src)
	XFR	X,-1
	XFR	C,0
	LDX	(Z)
	BM	m52
	BZ	z52
	CLR	C,0
	JMP	(d52)
z52:	CLR	C,1
	JMP	(d52)
m52:	BZ	mz52
	CLR	C,2
	JMP	(d52)
mz52:	CLR	C,3
d52:
	STR	C,(f52)
	STR	X,(v52)
# LDX z0 value 0x1234
	XFR	Z,src
	XFR	C,4660
	STR	C,(src)
	XFR	X,-1
	XFR	C,0
	LDX	(Z)
	BM	m53
	BZ	z53
	CLR	C,0
	JMP	(d53)
z53:	CLR	C,1
	JMP	(d53)
m53:	BZ	mz53
	CLR	C,2
	JMP	(d53)
mz53:	CLR	C,3
d53:
	STR	C,(f53)
	STR	X,(v53)
# STX abs value 0x0000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	X,0
	XFR	C,-1
	STX	(src)
	BM	m54
	BZ	z54
	CLR	C,0
	JMP	(d54)
z54:	CLR	C,1
	JMP	(d54)
m54:	BZ	mz54
	CLR	C,2
	JMP	(d54)
mz54:	CLR	C,3
d54:
	STR	C,(f54)
	XFR	(src),C
	STR	C,(v54)
# STX abs value 0x8000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	X,-32768
	XFR	C,0
	STX	(src)
	BM	m55
	BZ	z55
	CLR	C,0
	JMP	(d55)
z55:	CLR	C,1
	JMP	(d55)
m55:	BZ	mz55
	CLR	C,2
	JMP	(d55)
mz55:	CLR	C,3
d55:
	STR	C,(f55)
	XFR	(src),C
	STR	C,(v55)
# STX abs value 0x1234
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	X,4660
	XFR	C,0
	STX	(src)
	BM	m56
	BZ	z56
	CLR	C,0
	JMP	(d56)
z56:	CLR	C,1
	JMP	(d56)
m56:	BZ	mz56
	CLR	C,2
	JMP	(d56)
mz56:	CLR	C,3
d56:
	STR	C,(f56)
	XFR	(src),C
	STR	C,(v56)
# STX sidx value 0x0000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	X,0
	XFR	C,-1
	STX	(S),2
	BM	m57
	BZ	z57
	CLR	C,0
	JMP	(d57)
z57:	CLR	C,1
	JMP	(d57)
m57:	BZ	mz57
	CLR	C,2
	JMP	(d57)
mz57:	CLR	C,3
d57:
	STR	C,(f57)
	XFR	(S),C,2
	STR	C,(v57)
# STX sidx value 0x8000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	X,-32768
	XFR	C,0
	STX	(S),2
	BM	m58
	BZ	z58
	CLR	C,0
	JMP	(d58)
z58:	CLR	C,1
	JMP	(d58)
m58:	BZ	mz58
	CLR	C,2
	JMP	(d58)
mz58:	CLR	C,3
d58:
	STR	C,(f58)
	XFR	(S),C,2
	STR	C,(v58)
# STX sidx value 0x1234
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	X,4660
	XFR	C,0
	STX	(S),2
	BM	m59
	BZ	z59
	CLR	C,0
	JMP	(d59)
z59:	CLR	C,1
	JMP	(d59)
m59:	BZ	mz59
	CLR	C,2
	JMP	(d59)
mz59:	CLR	C,3
d59:
	STR	C,(f59)
	XFR	(S),C,2
	STR	C,(v59)
# STX z0 value 0x0000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	X,0
	XFR	C,-1
	STX	(Z)
	BM	m60
	BZ	z60
	CLR	C,0
	JMP	(d60)
z60:	CLR	C,1
	JMP	(d60)
m60:	BZ	mz60
	CLR	C,2
	JMP	(d60)
mz60:	CLR	C,3
d60:
	STR	C,(f60)
	XFR	(src),C
	STR	C,(v60)
# STX z0 value 0x8000
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	X,-32768
	XFR	C,0
	STX	(Z)
	BM	m61
	BZ	z61
	CLR	C,0
	JMP	(d61)
z61:	CLR	C,1
	JMP	(d61)
m61:	BZ	mz61
	CLR	C,2
	JMP	(d61)
mz61:	CLR	C,3
d61:
	STR	C,(f61)
	XFR	(src),C
	STR	C,(v61)
# STX z0 value 0x1234
	XFR	Z,src
	CLR	C,0
	STR	C,(src)
	STR	C,(S),2
	XFR	X,4660
	XFR	C,0
	STX	(Z)
	BM	m62
	BZ	z62
	CLR	C,0
	JMP	(d62)
z62:	CLR	C,1
	JMP	(d62)
m62:	BZ	mz62
	CLR	C,2
	JMP	(d62)
mz62:	CLR	C,3
d62:
	STR	C,(f62)
	XFR	(src),C
	STR	C,(v62)
# LDAB imm 0x00
	XFR	A,-1
	XFR	C,-1
	LDAB	0
	BM	m63
	BZ	z63
	CLR	C,0
	JMP	(d63)
z63:	CLR	C,1
	JMP	(d63)
m63:	BZ	mz63
	CLR	C,2
	JMP	(d63)
mz63:	CLR	C,3
d63:
	STR	C,(f63)
	STR	A,(v63)
# LDAB imm 0x80
	XFR	A,-1
	XFR	C,0
	LDAB	128
	BM	m64
	BZ	z64
	CLR	C,0
	JMP	(d64)
z64:	CLR	C,1
	JMP	(d64)
m64:	BZ	mz64
	CLR	C,2
	JMP	(d64)
mz64:	CLR	C,3
d64:
	STR	C,(f64)
	STR	A,(v64)
# LDAB imm 0x12
	XFR	A,-1
	XFR	C,0
	LDAB	18
	BM	m65
	BZ	z65
	CLR	C,0
	JMP	(d65)
z65:	CLR	C,1
	JMP	(d65)
m65:	BZ	mz65
	CLR	C,2
	JMP	(d65)
mz65:	CLR	C,3
d65:
	STR	C,(f65)
	STR	A,(v65)
# LDBB imm 0x00
	XFR	B,-1
	XFR	C,-1
	LDBB	0
	BM	m66
	BZ	z66
	CLR	C,0
	JMP	(d66)
z66:	CLR	C,1
	JMP	(d66)
m66:	BZ	mz66
	CLR	C,2
	JMP	(d66)
mz66:	CLR	C,3
d66:
	STR	C,(f66)
	STR	B,(v66)
# LDBB imm 0x80
	XFR	B,-1
	XFR	C,0
	LDBB	128
	BM	m67
	BZ	z67
	CLR	C,0
	JMP	(d67)
z67:	CLR	C,1
	JMP	(d67)
m67:	BZ	mz67
	CLR	C,2
	JMP	(d67)
mz67:	CLR	C,3
d67:
	STR	C,(f67)
	STR	B,(v67)
# LDBB imm 0x12
	XFR	B,-1
	XFR	C,0
	LDBB	18
	BM	m68
	BZ	z68
	CLR	C,0
	JMP	(d68)
z68:	CLR	C,1
	JMP	(d68)
m68:	BZ	mz68
	CLR	C,2
	JMP	(d68)
mz68:	CLR	C,3
d68:
	STR	C,(f68)
	STR	B,(v68)
	XFR	Z,src
tstart:
	XFR	A,4660
	LDA	4660
	XFR	(src),A
	LDA	(src)
	XFR	(S),A,2
	LDA	(S),2
	XFR	(Z),A,0
	LDA	(Z)
	STR	A,(src)
	STA	(src)
	STR	A,(S),2
	STA	(S),2
	STR	A,(Z),0
	STA	(Z)
	XFR	X,4660
	LDX	4660
	XFR	(S),X,2
	LDX	(S),2
	STR	X,(S),2
	STX	(S),2
	XFR	A,18
	LDAB	18
tend:
	INR	S,3
	POP	X,1
	RSR

	.data
src:	.word	0
f0:	.word	0
v0:	.word	0
f1:	.word	0
v1:	.word	0
f2:	.word	0
v2:	.word	0
f3:	.word	0
v3:	.word	0
f4:	.word	0
v4:	.word	0
f5:	.word	0
v5:	.word	0
f6:	.word	0
v6:	.word	0
f7:	.word	0
v7:	.word	0
f8:	.word	0
v8:	.word	0
f9:	.word	0
v9:	.word	0
f10:	.word	0
v10:	.word	0
f11:	.word	0
v11:	.word	0
f12:	.word	0
v12:	.word	0
f13:	.word	0
v13:	.word	0
f14:	.word	0
v14:	.word	0
f15:	.word	0
v15:	.word	0
f16:	.word	0
v16:	.word	0
f17:	.word	0
v17:	.word	0
f18:	.word	0
v18:	.word	0
f19:	.word	0
v19:	.word	0
f20:	.word	0
v20:	.word	0
f21:	.word	0
v21:	.word	0
f22:	.word	0
v22:	.word	0
f23:	.word	0
v23:	.word	0
f24:	.word	0
v24:	.word	0
f25:	.word	0
v25:	.word	0
f26:	.word	0
v26:	.word	0
f27:	.word	0
v27:	.word	0
f28:	.word	0
v28:	.word	0
f29:	.word	0
v29:	.word	0
f30:	.word	0
v30:	.word	0
f31:	.word	0
v31:	.word	0
f32:	.word	0
v32:	.word	0
f33:	.word	0
v33:	.word	0
f34:	.word	0
v34:	.word	0
f35:	.word	0
v35:	.word	0
f36:	.word	0
v36:	.word	0
f37:	.word	0
v37:	.word	0
f38:	.word	0
v38:	.word	0
f39:	.word	0
v39:	.word	0
f40:	.word	0
v40:	.word	0
f41:	.word	0
v41:	.word	0
f42:	.word	0
v42:	.word	0
f43:	.word	0
v43:	.word	0
f44:	.word	0
v44:	.word	0
f45:	.word	0
v45:	.word	0
f46:	.word	0
v46:	.word	0
f47:	.word	0
v47:	.word	0
f48:	.word	0
v48:	.word	0
f49:	.word	0
v49:	.word	0
f50:	.word	0
v50:	.word	0
f51:	.word	0
v51:	.word	0
f52:	.word	0
v52:	.word	0
f53:	.word	0
v53:	.word	0
f54:	.word	0
v54:	.word	0
f55:	.word	0
v55:	.word	0
f56:	.word	0
v56:	.word	0
f57:	.word	0
v57:	.word	0
f58:	.word	0
v58:	.word	0
f59:	.word	0
v59:	.word	0
f60:	.word	0
v60:	.word	0
f61:	.word	0
v61:	.word	0
f62:	.word	0
v62:	.word	0
f63:	.word	0
v63:	.word	0
f64:	.word	0
v64:	.word	0
f65:	.word	0
v65:	.word	0
f66:	.word	0
v66:	.word	0
f67:	.word	0
v67:	.word	0
f68:	.word	0
v68:	.word	0
