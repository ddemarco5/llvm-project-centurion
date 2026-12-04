# FILR lit,r (0x67 selector 9, literal source, register destination)
# with the count in AL (OPTIMIZATION_PLAN O4.3). Each test fills from
# X with 0x5a and records the flags (Fault*8 + Link*4 + Minus*2 +
# Value), X and A afterwards, the byte before and after the run and the
# first and last bytes filled. tstart..tend times FILR for 1, 16 and 256
# bytes, and the store-plus-MVFR fill of 16 (window.__log).
#   image.py filr.s -o build/cenree/filr
# CENREE-EXPECT: fl0=000c
# CENREE-EXPECT: a0=0302
# CENREE-EXPECT: x0=03e3
# CENREE-EXPECT: g0_0=00
# CENREE-EXPECT: b0_0=5a
# CENREE-EXPECT: bl_0=5a
# CENREE-EXPECT: g1_0=00
# CENREE-EXPECT: fl1=0001
# CENREE-EXPECT: a1=0000
# CENREE-EXPECT: x1=03eb
# CENREE-EXPECT: g0_1=00
# CENREE-EXPECT: b0_1=5a
# CENREE-EXPECT: bl_1=5a
# CENREE-EXPECT: g1_1=00
# CENREE-EXPECT: fl2=000c
# CENREE-EXPECT: a2=00ff
# CENREE-EXPECT: x2=03f3
# CENREE-EXPECT: g0_2=00
# CENREE-EXPECT: b0_2=5a
# CENREE-EXPECT: bl_2=5a
# CENREE-EXPECT: g1_2=00
# CENREE-EXPECT: fl3=0002
# CENREE-EXPECT: a3=ff0f
# CENREE-EXPECT: x3=04fb
# CENREE-EXPECT: g0_3=00
# CENREE-EXPECT: b0_3=5a
# CENREE-EXPECT: bl_3=5a
# CENREE-EXPECT: g1_3=00

	.text
	.globl	main
main:
	STK	X,1
# FILR 90,X with A=0x0302, preset F=L=1
	XFR	X,buf1+1
	XFR	B,-1
	XFR	C,-32768
	ADD	B,C
	XFR	A,770
	FILR	90,X
	BF	t0_0_8
	BL	t0_1_4
	BM	t0_2_2
	BZ	t0_3_1
	CLR	C,0
	JMP	(d0)
t0_3_1:
	CLR	C,1
	JMP	(d0)
t0_2_2:
	BZ	t0_3_3
	CLR	C,2
	JMP	(d0)
t0_3_3:
	CLR	C,3
	JMP	(d0)
t0_1_4:
	BM	t0_2_6
	BZ	t0_3_5
	CLR	C,4
	JMP	(d0)
t0_3_5:
	CLR	C,5
	JMP	(d0)
t0_2_6:
	BZ	t0_3_7
	CLR	C,6
	JMP	(d0)
t0_3_7:
	CLR	C,7
	JMP	(d0)
t0_0_8:
	BL	t0_1_12
	BM	t0_2_10
	BZ	t0_3_9
	CLR	C,8
	JMP	(d0)
t0_3_9:
	CLR	C,9
	JMP	(d0)
t0_2_10:
	BZ	t0_3_11
	CLR	C,10
	JMP	(d0)
t0_3_11:
	CLR	C,11
	JMP	(d0)
t0_1_12:
	BM	t0_2_14
	BZ	t0_3_13
	CLR	C,12
	JMP	(d0)
t0_3_13:
	CLR	C,13
	JMP	(d0)
t0_2_14:
	BZ	t0_3_15
	CLR	C,14
	JMP	(d0)
t0_3_15:
	CLR	C,15
	JMP	(d0)
d0:
	STR	C,(fl0)
	STX	(x0)
	STA	(a0)
	LDAB	(buf1)
	STAB	(g0_0)
	LDAB	(buf1+1)
	STAB	(b0_0)
	LDAB	(buf1+3)
	STAB	(bl_0)
	LDAB	(buf1+3+1)
	STAB	(g1_0)
# FILR 90,X with A=0x0000, preset F=L=0
	XFR	X,buf2+1
	CLR	B,0
	XFR	A,0
	FILR	90,X
	BF	t1_0_8
	BL	t1_1_4
	BM	t1_2_2
	BZ	t1_3_1
	CLR	C,0
	JMP	(d1)
t1_3_1:
	CLR	C,1
	JMP	(d1)
t1_2_2:
	BZ	t1_3_3
	CLR	C,2
	JMP	(d1)
t1_3_3:
	CLR	C,3
	JMP	(d1)
t1_1_4:
	BM	t1_2_6
	BZ	t1_3_5
	CLR	C,4
	JMP	(d1)
t1_3_5:
	CLR	C,5
	JMP	(d1)
t1_2_6:
	BZ	t1_3_7
	CLR	C,6
	JMP	(d1)
t1_3_7:
	CLR	C,7
	JMP	(d1)
t1_0_8:
	BL	t1_1_12
	BM	t1_2_10
	BZ	t1_3_9
	CLR	C,8
	JMP	(d1)
t1_3_9:
	CLR	C,9
	JMP	(d1)
t1_2_10:
	BZ	t1_3_11
	CLR	C,10
	JMP	(d1)
t1_3_11:
	CLR	C,11
	JMP	(d1)
t1_1_12:
	BM	t1_2_14
	BZ	t1_3_13
	CLR	C,12
	JMP	(d1)
t1_3_13:
	CLR	C,13
	JMP	(d1)
t1_2_14:
	BZ	t1_3_15
	CLR	C,14
	JMP	(d1)
t1_3_15:
	CLR	C,15
	JMP	(d1)
d1:
	STR	C,(fl1)
	STX	(x1)
	STA	(a1)
	LDAB	(buf2)
	STAB	(g0_1)
	LDAB	(buf2+1)
	STAB	(b0_1)
	LDAB	(buf2+1)
	STAB	(bl_1)
	LDAB	(buf2+1+1)
	STAB	(g1_1)
# FILR 90,X with A=0x00ff, preset F=L=1
	XFR	X,buf3+1
	XFR	B,-1
	XFR	C,-32768
	ADD	B,C
	XFR	A,255
	FILR	90,X
	BF	t2_0_8
	BL	t2_1_4
	BM	t2_2_2
	BZ	t2_3_1
	CLR	C,0
	JMP	(d2)
t2_3_1:
	CLR	C,1
	JMP	(d2)
t2_2_2:
	BZ	t2_3_3
	CLR	C,2
	JMP	(d2)
t2_3_3:
	CLR	C,3
	JMP	(d2)
t2_1_4:
	BM	t2_2_6
	BZ	t2_3_5
	CLR	C,4
	JMP	(d2)
t2_3_5:
	CLR	C,5
	JMP	(d2)
t2_2_6:
	BZ	t2_3_7
	CLR	C,6
	JMP	(d2)
t2_3_7:
	CLR	C,7
	JMP	(d2)
t2_0_8:
	BL	t2_1_12
	BM	t2_2_10
	BZ	t2_3_9
	CLR	C,8
	JMP	(d2)
t2_3_9:
	CLR	C,9
	JMP	(d2)
t2_2_10:
	BZ	t2_3_11
	CLR	C,10
	JMP	(d2)
t2_3_11:
	CLR	C,11
	JMP	(d2)
t2_1_12:
	BM	t2_2_14
	BZ	t2_3_13
	CLR	C,12
	JMP	(d2)
t2_3_13:
	CLR	C,13
	JMP	(d2)
t2_2_14:
	BZ	t2_3_15
	CLR	C,14
	JMP	(d2)
t2_3_15:
	CLR	C,15
	JMP	(d2)
d2:
	STR	C,(fl2)
	STX	(x2)
	STA	(a2)
	LDAB	(buf3)
	STAB	(g0_2)
	LDAB	(buf3+1)
	STAB	(b0_2)
	LDAB	(buf3+256)
	STAB	(bl_2)
	LDAB	(buf3+256+1)
	STAB	(g1_2)
# FILR 90,X with A=0xff0f, preset F=L=0
	XFR	X,buf4+1
	CLR	B,0
	XFR	A,65295
	FILR	90,X
	BF	t3_0_8
	BL	t3_1_4
	BM	t3_2_2
	BZ	t3_3_1
	CLR	C,0
	JMP	(d3)
t3_3_1:
	CLR	C,1
	JMP	(d3)
t3_2_2:
	BZ	t3_3_3
	CLR	C,2
	JMP	(d3)
t3_3_3:
	CLR	C,3
	JMP	(d3)
t3_1_4:
	BM	t3_2_6
	BZ	t3_3_5
	CLR	C,4
	JMP	(d3)
t3_3_5:
	CLR	C,5
	JMP	(d3)
t3_2_6:
	BZ	t3_3_7
	CLR	C,6
	JMP	(d3)
t3_3_7:
	CLR	C,7
	JMP	(d3)
t3_0_8:
	BL	t3_1_12
	BM	t3_2_10
	BZ	t3_3_9
	CLR	C,8
	JMP	(d3)
t3_3_9:
	CLR	C,9
	JMP	(d3)
t3_2_10:
	BZ	t3_3_11
	CLR	C,10
	JMP	(d3)
t3_3_11:
	CLR	C,11
	JMP	(d3)
t3_1_12:
	BM	t3_2_14
	BZ	t3_3_13
	CLR	C,12
	JMP	(d3)
t3_3_13:
	CLR	C,13
	JMP	(d3)
t3_2_14:
	BZ	t3_3_15
	CLR	C,14
	JMP	(d3)
t3_3_15:
	CLR	C,15
	JMP	(d3)
d3:
	STR	C,(fl3)
	STX	(x3)
	STA	(a3)
	LDAB	(buf4)
	STAB	(g0_3)
	LDAB	(buf4+1)
	STAB	(b0_3)
	LDAB	(buf4+16)
	STAB	(bl_3)
	LDAB	(buf4+16+1)
	STAB	(g1_3)
tstart:
	XFR	X,tb+1
	CLR	A,0
	FILR	90,X
	CLR	A,15
	FILR	90,X
	XFR	A,255
	FILR	90,X
	LDAB	90
	STAB	(X)
	ADD	X,Y,1
	CLR	A,14
	MVFR	X,Y
tend:
	POP	X,1
	RSR

	.data
fl0:	.word	0
x0:	.word	0
a0:	.word	0
g0_0:	.byte	0
b0_0:	.byte	0
bl_0:	.byte	0
g1_0:	.byte	0
fl1:	.word	0
x1:	.word	0
a1:	.word	0
g0_1:	.byte	0
b0_1:	.byte	0
bl_1:	.byte	0
g1_1:	.byte	0
fl2:	.word	0
x2:	.word	0
a2:	.word	0
g0_2:	.byte	0
b0_2:	.byte	0
bl_2:	.byte	0
g1_2:	.byte	0
fl3:	.word	0
x3:	.word	0
a3:	.word	0
g0_3:	.byte	0
b0_3:	.byte	0
bl_3:	.byte	0
g1_3:	.byte	0
	.bss
buf1:	.zero	8
buf2:	.zero	8
buf3:	.zero	264
buf4:	.zero	24
tb:	.zero	300
