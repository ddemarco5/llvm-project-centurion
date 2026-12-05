# Minus and Value after the instructions whose test CPU6ShrinkInstrs drops
# (OPTIMIZATION_PLAN O7.1): the shifts at counts 0 and 3, CLR, IVR, the
# literal AND/ORI/ORE, XFR between registers, a long XFR load and a long
# STR. Each runs into Y (the stored word for STR) on a zero, a negative
# and a positive result, after B is loaded with a value whose flags are
# the opposite. f<n> is the flags after it (1 = Value (zero), 2 = Minus,
# 0 = neither), v<n> the word in Y. ADD, SUB, AND, ORI and ORE in register
# and memory forms are alu-mem.s; the short transfers are xfr-short.s.
#   image.py test-flags.s -o build/cenree/test-flags
# CENREE-EXPECT: f0=0001
# CENREE-EXPECT: v0=0000
# CENREE-EXPECT: f1=0002
# CENREE-EXPECT: v1=c000
# CENREE-EXPECT: f2=0000
# CENREE-EXPECT: v2=0080
# CENREE-EXPECT: f3=0001
# CENREE-EXPECT: v3=0000
# CENREE-EXPECT: f4=0002
# CENREE-EXPECT: v4=f800
# CENREE-EXPECT: f5=0000
# CENREE-EXPECT: v5=0123
# CENREE-EXPECT: f6=0001
# CENREE-EXPECT: v6=0000
# CENREE-EXPECT: f7=0002
# CENREE-EXPECT: v7=8000
# CENREE-EXPECT: f8=0000
# CENREE-EXPECT: v8=0002
# CENREE-EXPECT: f9=0001
# CENREE-EXPECT: v9=0000
# CENREE-EXPECT: f10=0002
# CENREE-EXPECT: v10=8000
# CENREE-EXPECT: f11=0000
# CENREE-EXPECT: v11=1230
# CENREE-EXPECT: f12=0001
# CENREE-EXPECT: v12=0000
# CENREE-EXPECT: f13=0000
# CENREE-EXPECT: v13=0005
# CENREE-EXPECT: f14=0001
# CENREE-EXPECT: v14=0000
# CENREE-EXPECT: f15=0002
# CENREE-EXPECT: v15=ffff
# CENREE-EXPECT: f16=0000
# CENREE-EXPECT: v16=7fff
# CENREE-EXPECT: f17=0001
# CENREE-EXPECT: v17=0000
# CENREE-EXPECT: f18=0002
# CENREE-EXPECT: v18=8000
# CENREE-EXPECT: f19=0000
# CENREE-EXPECT: v19=0034
# CENREE-EXPECT: f20=0001
# CENREE-EXPECT: v20=0000
# CENREE-EXPECT: f21=0002
# CENREE-EXPECT: v21=8001
# CENREE-EXPECT: f22=0000
# CENREE-EXPECT: v22=0011
# CENREE-EXPECT: f23=0001
# CENREE-EXPECT: v23=0000
# CENREE-EXPECT: f24=0002
# CENREE-EXPECT: v24=8001
# CENREE-EXPECT: f25=0000
# CENREE-EXPECT: v25=00ff
# CENREE-EXPECT: f26=0001
# CENREE-EXPECT: v26=0000
# CENREE-EXPECT: f27=0002
# CENREE-EXPECT: v27=8000
# CENREE-EXPECT: f28=0000
# CENREE-EXPECT: v28=1234
# CENREE-EXPECT: f29=0001
# CENREE-EXPECT: v29=0000
# CENREE-EXPECT: f30=0002
# CENREE-EXPECT: v30=8000
# CENREE-EXPECT: f31=0000
# CENREE-EXPECT: v31=1234
# CENREE-EXPECT: f32=0001
# CENREE-EXPECT: v32=0000
# CENREE-EXPECT: f33=0002
# CENREE-EXPECT: v33=8000
# CENREE-EXPECT: f34=0000
# CENREE-EXPECT: v34=1234

	.text
	.globl	main
main:
	STK	X,1
# SRR Y,0 on 0x0001
	XFR	Y,1
	XFR	B,-1
	SRR	Y,0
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
	STR	Y,(v0)
# SRR Y,0 on 0x8000
	XFR	Y,32768
	XFR	B,0
	SRR	Y,0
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
	STR	Y,(v1)
# SRR Y,0 on 0x0100
	XFR	Y,256
	XFR	B,0
	SRR	Y,0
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
	STR	Y,(v2)
# SRR Y,3 on 0x000f
	XFR	Y,15
	XFR	B,-1
	SRR	Y,3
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
	STR	Y,(v3)
# SRR Y,3 on 0x8000
	XFR	Y,32768
	XFR	B,0
	SRR	Y,3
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
	STR	Y,(v4)
# SRR Y,3 on 0x1230
	XFR	Y,4656
	XFR	B,0
	SRR	Y,3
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
	STR	Y,(v5)
# SLR Y,0 on 0x8000
	XFR	Y,32768
	XFR	B,-1
	SLR	Y,0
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
	STR	Y,(v6)
# SLR Y,0 on 0x4000
	XFR	Y,16384
	XFR	B,0
	SLR	Y,0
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
	STR	Y,(v7)
# SLR Y,0 on 0x0001
	XFR	Y,1
	XFR	B,0
	SLR	Y,0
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
	STR	Y,(v8)
# SLR Y,3 on 0x1000
	XFR	Y,4096
	XFR	B,-1
	SLR	Y,3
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
	STR	Y,(v9)
# SLR Y,3 on 0x0800
	XFR	Y,2048
	XFR	B,0
	SLR	Y,3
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
	STR	Y,(v10)
# SLR Y,3 on 0x0123
	XFR	Y,291
	XFR	B,0
	SLR	Y,3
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
	STR	Y,(v11)
# CLR Y,0
	XFR	Y,-1
	XFR	B,-1
	CLR	Y,0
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
	STR	Y,(v12)
# CLR Y,5
	XFR	Y,-1
	XFR	B,0
	CLR	Y,5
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
	STR	Y,(v13)
# IVR Y,0 on 0xffff
	XFR	Y,65535
	XFR	B,-1
	IVR	Y,0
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
	STR	Y,(v14)
# IVR Y,0 on 0x0000
	XFR	Y,0
	XFR	B,0
	IVR	Y,0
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
	STR	Y,(v15)
# IVR Y,0 on 0x8000
	XFR	Y,32768
	XFR	B,0
	IVR	Y,0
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
	STR	Y,(v16)
# AND C,Y,0x4000 with C=0x1234
	XFR	C,4660
	XFR	Y,0x7777
	XFR	B,-1
	AND	C,Y,16384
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
	STR	Y,(v17)
# AND C,Y,0x8000 with C=0x8001
	XFR	C,32769
	XFR	Y,0x7777
	XFR	B,0
	AND	C,Y,32768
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
	STR	Y,(v18)
# AND C,Y,0x00ff with C=0x1234
	XFR	C,4660
	XFR	Y,0x7777
	XFR	B,0
	AND	C,Y,255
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
	STR	Y,(v19)
# ORI C,Y,0x0000 with C=0x0000
	XFR	C,0
	XFR	Y,0x7777
	XFR	B,-1
	ORI	C,Y,0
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
	STR	Y,(v20)
# ORI C,Y,0x8000 with C=0x0001
	XFR	C,1
	XFR	Y,0x7777
	XFR	B,0
	ORI	C,Y,32768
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
	STR	Y,(v21)
# ORI C,Y,0x0001 with C=0x0010
	XFR	C,16
	XFR	Y,0x7777
	XFR	B,0
	ORI	C,Y,1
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
	STR	Y,(v22)
# ORE C,Y,0x5555 with C=0x5555
	XFR	C,21845
	XFR	Y,0x7777
	XFR	B,-1
	ORE	C,Y,21845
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
	STR	Y,(v23)
# ORE C,Y,0x8000 with C=0x0001
	XFR	C,1
	XFR	Y,0x7777
	XFR	B,0
	ORE	C,Y,32768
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
	STR	Y,(v24)
# ORE C,Y,0x000f with C=0x00f0
	XFR	C,240
	XFR	Y,0x7777
	XFR	B,0
	ORE	C,Y,15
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
	STR	Y,(v25)
# XFR C,Y with C=0x0000
	XFR	C,0
	XFR	Y,0x7777
	XFR	B,-1
	XFR	C,Y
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
	STR	Y,(v26)
# XFR C,Y with C=0x8000
	XFR	C,32768
	XFR	Y,0x7777
	XFR	B,0
	XFR	C,Y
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
	STR	Y,(v27)
# XFR C,Y with C=0x1234
	XFR	C,4660
	XFR	Y,0x7777
	XFR	B,0
	XFR	C,Y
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
	STR	Y,(v28)
# XFR (Z),Y,2 loading 0x0000
	XFR	Z,cell
	XFR	C,0
	STR	C,(Z),2
	XFR	Y,0x7777
	XFR	B,-1
	XFR	(Z),Y,2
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
	STR	Y,(v29)
# XFR (Z),Y,2 loading 0x8000
	XFR	Z,cell
	XFR	C,32768
	STR	C,(Z),2
	XFR	Y,0x7777
	XFR	B,0
	XFR	(Z),Y,2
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
	STR	Y,(v30)
# XFR (Z),Y,2 loading 0x1234
	XFR	Z,cell
	XFR	C,4660
	STR	C,(Z),2
	XFR	Y,0x7777
	XFR	B,0
	XFR	(Z),Y,2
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
	STR	Y,(v31)
# STR Y,(Z),2 storing 0x0000
	XFR	Z,cell
	XFR	Y,0
	XFR	B,-1
	STR	Y,(Z),2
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
	XFR	(Z),C,2
	STR	C,(v32)
# STR Y,(Z),2 storing 0x8000
	XFR	Z,cell
	XFR	Y,32768
	XFR	B,0
	STR	Y,(Z),2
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
	XFR	(Z),C,2
	STR	C,(v33)
# STR Y,(Z),2 storing 0x1234
	XFR	Z,cell
	XFR	Y,4660
	XFR	B,0
	STR	Y,(Z),2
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
	XFR	(Z),C,2
	STR	C,(v34)
	POP	X,1
	RSR

	.data
cell:	.word	0,0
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
