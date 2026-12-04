# The ((abs)) indirect forms CPU6ShrinkInstrs folds a load of a global
# pointer into (OPTIMIZATION_PLAN O4.4). Each load or store goes through
# ptr, which holds the address of cell, with Fault and Link preset to 1
# or 0; f<n> is the flags after it (Fault*8 + Link*4 + Minus*2 + Value),
# v<n> the register loaded or the cell stored. JSR ((fptr)) and
# JMP ((jptr)) reach their targets. tstart..tend times each pair
# against its indirect form (window.__log). X, the return address, is
# saved.
#   image.py ind.s -o build/cenree/ind
# CENREE-EXPECT: v0=0000
# CENREE-EXPECT: f0=000d
# CENREE-EXPECT: v1=0000
# CENREE-EXPECT: f1=0001
# CENREE-EXPECT: v2=0000
# CENREE-EXPECT: f2=000d
# CENREE-EXPECT: v3=8000
# CENREE-EXPECT: f3=0002
# CENREE-EXPECT: v4=8000
# CENREE-EXPECT: f4=000e
# CENREE-EXPECT: v5=8000
# CENREE-EXPECT: f5=0002
# CENREE-EXPECT: v6=1234
# CENREE-EXPECT: f6=000c
# CENREE-EXPECT: v7=1234
# CENREE-EXPECT: f7=0000
# CENREE-EXPECT: v8=1234
# CENREE-EXPECT: f8=000c
# CENREE-EXPECT: v9=ff00
# CENREE-EXPECT: f9=0001
# CENREE-EXPECT: v10=ff80
# CENREE-EXPECT: f10=000e
# CENREE-EXPECT: v11=ff34
# CENREE-EXPECT: f11=0000
# CENREE-EXPECT: v12=0000
# CENREE-EXPECT: f12=0001
# CENREE-EXPECT: v13=0000
# CENREE-EXPECT: f13=000d
# CENREE-EXPECT: v14=8000
# CENREE-EXPECT: f14=000e
# CENREE-EXPECT: v15=8000
# CENREE-EXPECT: f15=0002
# CENREE-EXPECT: v16=1234
# CENREE-EXPECT: f16=0000
# CENREE-EXPECT: v17=1234
# CENREE-EXPECT: f17=000c
# CENREE-EXPECT: v18=00ff
# CENREE-EXPECT: f18=000d
# CENREE-EXPECT: v19=80ff
# CENREE-EXPECT: f19=0002
# CENREE-EXPECT: v20=34ff
# CENREE-EXPECT: f20=000c
# CENREE-EXPECT: hit=1234
# CENREE-EXPECT: xs=1234
# CENREE-EXPECT: jhit=0007
	.text
	.globl	main
main:
	STK	X,1
# LDA ((ptr)) reading 0x0000, preset True
	XFR	C,0
	STR	C,(cell)
	XFR	A,-1
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	LDA	((ptr))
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
	STR	C,(f0)
	STR	A,(v0)
# LDB ((ptr)) reading 0x0000, preset False
	XFR	C,0
	STR	C,(cell)
	XFR	B,-1
	CLR	Y,0
	LDB	((ptr))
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
	STR	C,(f1)
	STR	B,(v1)
# LDX ((ptr)) reading 0x0000, preset True
	XFR	C,0
	STR	C,(cell)
	XFR	X,-1
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	LDX	((ptr))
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
	STR	C,(f2)
	STR	X,(v2)
# LDA ((ptr)) reading 0x8000, preset False
	XFR	C,32768
	STR	C,(cell)
	XFR	A,-1
	CLR	Y,0
	LDA	((ptr))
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
	STR	C,(f3)
	STR	A,(v3)
# LDB ((ptr)) reading 0x8000, preset True
	XFR	C,32768
	STR	C,(cell)
	XFR	B,-1
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	LDB	((ptr))
	BF	t4_0_8
	BL	t4_1_4
	BM	t4_2_2
	BZ	t4_3_1
	CLR	C,0
	JMP	(d4)
t4_3_1:
	CLR	C,1
	JMP	(d4)
t4_2_2:
	BZ	t4_3_3
	CLR	C,2
	JMP	(d4)
t4_3_3:
	CLR	C,3
	JMP	(d4)
t4_1_4:
	BM	t4_2_6
	BZ	t4_3_5
	CLR	C,4
	JMP	(d4)
t4_3_5:
	CLR	C,5
	JMP	(d4)
t4_2_6:
	BZ	t4_3_7
	CLR	C,6
	JMP	(d4)
t4_3_7:
	CLR	C,7
	JMP	(d4)
t4_0_8:
	BL	t4_1_12
	BM	t4_2_10
	BZ	t4_3_9
	CLR	C,8
	JMP	(d4)
t4_3_9:
	CLR	C,9
	JMP	(d4)
t4_2_10:
	BZ	t4_3_11
	CLR	C,10
	JMP	(d4)
t4_3_11:
	CLR	C,11
	JMP	(d4)
t4_1_12:
	BM	t4_2_14
	BZ	t4_3_13
	CLR	C,12
	JMP	(d4)
t4_3_13:
	CLR	C,13
	JMP	(d4)
t4_2_14:
	BZ	t4_3_15
	CLR	C,14
	JMP	(d4)
t4_3_15:
	CLR	C,15
	JMP	(d4)
d4:
	STR	C,(f4)
	STR	B,(v4)
# LDX ((ptr)) reading 0x8000, preset False
	XFR	C,32768
	STR	C,(cell)
	XFR	X,-1
	CLR	Y,0
	LDX	((ptr))
	BF	t5_0_8
	BL	t5_1_4
	BM	t5_2_2
	BZ	t5_3_1
	CLR	C,0
	JMP	(d5)
t5_3_1:
	CLR	C,1
	JMP	(d5)
t5_2_2:
	BZ	t5_3_3
	CLR	C,2
	JMP	(d5)
t5_3_3:
	CLR	C,3
	JMP	(d5)
t5_1_4:
	BM	t5_2_6
	BZ	t5_3_5
	CLR	C,4
	JMP	(d5)
t5_3_5:
	CLR	C,5
	JMP	(d5)
t5_2_6:
	BZ	t5_3_7
	CLR	C,6
	JMP	(d5)
t5_3_7:
	CLR	C,7
	JMP	(d5)
t5_0_8:
	BL	t5_1_12
	BM	t5_2_10
	BZ	t5_3_9
	CLR	C,8
	JMP	(d5)
t5_3_9:
	CLR	C,9
	JMP	(d5)
t5_2_10:
	BZ	t5_3_11
	CLR	C,10
	JMP	(d5)
t5_3_11:
	CLR	C,11
	JMP	(d5)
t5_1_12:
	BM	t5_2_14
	BZ	t5_3_13
	CLR	C,12
	JMP	(d5)
t5_3_13:
	CLR	C,13
	JMP	(d5)
t5_2_14:
	BZ	t5_3_15
	CLR	C,14
	JMP	(d5)
t5_3_15:
	CLR	C,15
	JMP	(d5)
d5:
	STR	C,(f5)
	STR	X,(v5)
# LDA ((ptr)) reading 0x1234, preset True
	XFR	C,4660
	STR	C,(cell)
	XFR	A,-1
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	LDA	((ptr))
	BF	t6_0_8
	BL	t6_1_4
	BM	t6_2_2
	BZ	t6_3_1
	CLR	C,0
	JMP	(d6)
t6_3_1:
	CLR	C,1
	JMP	(d6)
t6_2_2:
	BZ	t6_3_3
	CLR	C,2
	JMP	(d6)
t6_3_3:
	CLR	C,3
	JMP	(d6)
t6_1_4:
	BM	t6_2_6
	BZ	t6_3_5
	CLR	C,4
	JMP	(d6)
t6_3_5:
	CLR	C,5
	JMP	(d6)
t6_2_6:
	BZ	t6_3_7
	CLR	C,6
	JMP	(d6)
t6_3_7:
	CLR	C,7
	JMP	(d6)
t6_0_8:
	BL	t6_1_12
	BM	t6_2_10
	BZ	t6_3_9
	CLR	C,8
	JMP	(d6)
t6_3_9:
	CLR	C,9
	JMP	(d6)
t6_2_10:
	BZ	t6_3_11
	CLR	C,10
	JMP	(d6)
t6_3_11:
	CLR	C,11
	JMP	(d6)
t6_1_12:
	BM	t6_2_14
	BZ	t6_3_13
	CLR	C,12
	JMP	(d6)
t6_3_13:
	CLR	C,13
	JMP	(d6)
t6_2_14:
	BZ	t6_3_15
	CLR	C,14
	JMP	(d6)
t6_3_15:
	CLR	C,15
	JMP	(d6)
d6:
	STR	C,(f6)
	STR	A,(v6)
# LDB ((ptr)) reading 0x1234, preset False
	XFR	C,4660
	STR	C,(cell)
	XFR	B,-1
	CLR	Y,0
	LDB	((ptr))
	BF	t7_0_8
	BL	t7_1_4
	BM	t7_2_2
	BZ	t7_3_1
	CLR	C,0
	JMP	(d7)
t7_3_1:
	CLR	C,1
	JMP	(d7)
t7_2_2:
	BZ	t7_3_3
	CLR	C,2
	JMP	(d7)
t7_3_3:
	CLR	C,3
	JMP	(d7)
t7_1_4:
	BM	t7_2_6
	BZ	t7_3_5
	CLR	C,4
	JMP	(d7)
t7_3_5:
	CLR	C,5
	JMP	(d7)
t7_2_6:
	BZ	t7_3_7
	CLR	C,6
	JMP	(d7)
t7_3_7:
	CLR	C,7
	JMP	(d7)
t7_0_8:
	BL	t7_1_12
	BM	t7_2_10
	BZ	t7_3_9
	CLR	C,8
	JMP	(d7)
t7_3_9:
	CLR	C,9
	JMP	(d7)
t7_2_10:
	BZ	t7_3_11
	CLR	C,10
	JMP	(d7)
t7_3_11:
	CLR	C,11
	JMP	(d7)
t7_1_12:
	BM	t7_2_14
	BZ	t7_3_13
	CLR	C,12
	JMP	(d7)
t7_3_13:
	CLR	C,13
	JMP	(d7)
t7_2_14:
	BZ	t7_3_15
	CLR	C,14
	JMP	(d7)
t7_3_15:
	CLR	C,15
	JMP	(d7)
d7:
	STR	C,(f7)
	STR	B,(v7)
# LDX ((ptr)) reading 0x1234, preset True
	XFR	C,4660
	STR	C,(cell)
	XFR	X,-1
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	LDX	((ptr))
	BF	t8_0_8
	BL	t8_1_4
	BM	t8_2_2
	BZ	t8_3_1
	CLR	C,0
	JMP	(d8)
t8_3_1:
	CLR	C,1
	JMP	(d8)
t8_2_2:
	BZ	t8_3_3
	CLR	C,2
	JMP	(d8)
t8_3_3:
	CLR	C,3
	JMP	(d8)
t8_1_4:
	BM	t8_2_6
	BZ	t8_3_5
	CLR	C,4
	JMP	(d8)
t8_3_5:
	CLR	C,5
	JMP	(d8)
t8_2_6:
	BZ	t8_3_7
	CLR	C,6
	JMP	(d8)
t8_3_7:
	CLR	C,7
	JMP	(d8)
t8_0_8:
	BL	t8_1_12
	BM	t8_2_10
	BZ	t8_3_9
	CLR	C,8
	JMP	(d8)
t8_3_9:
	CLR	C,9
	JMP	(d8)
t8_2_10:
	BZ	t8_3_11
	CLR	C,10
	JMP	(d8)
t8_3_11:
	CLR	C,11
	JMP	(d8)
t8_1_12:
	BM	t8_2_14
	BZ	t8_3_13
	CLR	C,12
	JMP	(d8)
t8_3_13:
	CLR	C,13
	JMP	(d8)
t8_2_14:
	BZ	t8_3_15
	CLR	C,14
	JMP	(d8)
t8_3_15:
	CLR	C,15
	JMP	(d8)
d8:
	STR	C,(f8)
	STR	X,(v8)
# LDAB ((ptr)) reading 0x0000, preset False
	XFR	C,0
	STR	C,(cell)
	XFR	A,-1
	CLR	Y,0
	LDAB	((ptr))
	BF	t9_0_8
	BL	t9_1_4
	BM	t9_2_2
	BZ	t9_3_1
	CLR	C,0
	JMP	(d9)
t9_3_1:
	CLR	C,1
	JMP	(d9)
t9_2_2:
	BZ	t9_3_3
	CLR	C,2
	JMP	(d9)
t9_3_3:
	CLR	C,3
	JMP	(d9)
t9_1_4:
	BM	t9_2_6
	BZ	t9_3_5
	CLR	C,4
	JMP	(d9)
t9_3_5:
	CLR	C,5
	JMP	(d9)
t9_2_6:
	BZ	t9_3_7
	CLR	C,6
	JMP	(d9)
t9_3_7:
	CLR	C,7
	JMP	(d9)
t9_0_8:
	BL	t9_1_12
	BM	t9_2_10
	BZ	t9_3_9
	CLR	C,8
	JMP	(d9)
t9_3_9:
	CLR	C,9
	JMP	(d9)
t9_2_10:
	BZ	t9_3_11
	CLR	C,10
	JMP	(d9)
t9_3_11:
	CLR	C,11
	JMP	(d9)
t9_1_12:
	BM	t9_2_14
	BZ	t9_3_13
	CLR	C,12
	JMP	(d9)
t9_3_13:
	CLR	C,13
	JMP	(d9)
t9_2_14:
	BZ	t9_3_15
	CLR	C,14
	JMP	(d9)
t9_3_15:
	CLR	C,15
	JMP	(d9)
d9:
	STR	C,(f9)
	STR	A,(v9)
# LDAB ((ptr)) reading 0x8000, preset True
	XFR	C,32768
	STR	C,(cell)
	XFR	A,-1
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	LDAB	((ptr))
	BF	t10_0_8
	BL	t10_1_4
	BM	t10_2_2
	BZ	t10_3_1
	CLR	C,0
	JMP	(d10)
t10_3_1:
	CLR	C,1
	JMP	(d10)
t10_2_2:
	BZ	t10_3_3
	CLR	C,2
	JMP	(d10)
t10_3_3:
	CLR	C,3
	JMP	(d10)
t10_1_4:
	BM	t10_2_6
	BZ	t10_3_5
	CLR	C,4
	JMP	(d10)
t10_3_5:
	CLR	C,5
	JMP	(d10)
t10_2_6:
	BZ	t10_3_7
	CLR	C,6
	JMP	(d10)
t10_3_7:
	CLR	C,7
	JMP	(d10)
t10_0_8:
	BL	t10_1_12
	BM	t10_2_10
	BZ	t10_3_9
	CLR	C,8
	JMP	(d10)
t10_3_9:
	CLR	C,9
	JMP	(d10)
t10_2_10:
	BZ	t10_3_11
	CLR	C,10
	JMP	(d10)
t10_3_11:
	CLR	C,11
	JMP	(d10)
t10_1_12:
	BM	t10_2_14
	BZ	t10_3_13
	CLR	C,12
	JMP	(d10)
t10_3_13:
	CLR	C,13
	JMP	(d10)
t10_2_14:
	BZ	t10_3_15
	CLR	C,14
	JMP	(d10)
t10_3_15:
	CLR	C,15
	JMP	(d10)
d10:
	STR	C,(f10)
	STR	A,(v10)
# LDAB ((ptr)) reading 0x3400, preset False
	XFR	C,13312
	STR	C,(cell)
	XFR	A,-1
	CLR	Y,0
	LDAB	((ptr))
	BF	t11_0_8
	BL	t11_1_4
	BM	t11_2_2
	BZ	t11_3_1
	CLR	C,0
	JMP	(d11)
t11_3_1:
	CLR	C,1
	JMP	(d11)
t11_2_2:
	BZ	t11_3_3
	CLR	C,2
	JMP	(d11)
t11_3_3:
	CLR	C,3
	JMP	(d11)
t11_1_4:
	BM	t11_2_6
	BZ	t11_3_5
	CLR	C,4
	JMP	(d11)
t11_3_5:
	CLR	C,5
	JMP	(d11)
t11_2_6:
	BZ	t11_3_7
	CLR	C,6
	JMP	(d11)
t11_3_7:
	CLR	C,7
	JMP	(d11)
t11_0_8:
	BL	t11_1_12
	BM	t11_2_10
	BZ	t11_3_9
	CLR	C,8
	JMP	(d11)
t11_3_9:
	CLR	C,9
	JMP	(d11)
t11_2_10:
	BZ	t11_3_11
	CLR	C,10
	JMP	(d11)
t11_3_11:
	CLR	C,11
	JMP	(d11)
t11_1_12:
	BM	t11_2_14
	BZ	t11_3_13
	CLR	C,12
	JMP	(d11)
t11_3_13:
	CLR	C,13
	JMP	(d11)
t11_2_14:
	BZ	t11_3_15
	CLR	C,14
	JMP	(d11)
t11_3_15:
	CLR	C,15
	JMP	(d11)
d11:
	STR	C,(f11)
	STR	A,(v11)
# STA ((ptr)) writing 0x0000, preset False
	XFR	C,-1
	STR	C,(cell)
	XFR	A,0
	CLR	Y,0
	STA	((ptr))
	BF	t12_0_8
	BL	t12_1_4
	BM	t12_2_2
	BZ	t12_3_1
	CLR	C,0
	JMP	(d12)
t12_3_1:
	CLR	C,1
	JMP	(d12)
t12_2_2:
	BZ	t12_3_3
	CLR	C,2
	JMP	(d12)
t12_3_3:
	CLR	C,3
	JMP	(d12)
t12_1_4:
	BM	t12_2_6
	BZ	t12_3_5
	CLR	C,4
	JMP	(d12)
t12_3_5:
	CLR	C,5
	JMP	(d12)
t12_2_6:
	BZ	t12_3_7
	CLR	C,6
	JMP	(d12)
t12_3_7:
	CLR	C,7
	JMP	(d12)
t12_0_8:
	BL	t12_1_12
	BM	t12_2_10
	BZ	t12_3_9
	CLR	C,8
	JMP	(d12)
t12_3_9:
	CLR	C,9
	JMP	(d12)
t12_2_10:
	BZ	t12_3_11
	CLR	C,10
	JMP	(d12)
t12_3_11:
	CLR	C,11
	JMP	(d12)
t12_1_12:
	BM	t12_2_14
	BZ	t12_3_13
	CLR	C,12
	JMP	(d12)
t12_3_13:
	CLR	C,13
	JMP	(d12)
t12_2_14:
	BZ	t12_3_15
	CLR	C,14
	JMP	(d12)
t12_3_15:
	CLR	C,15
	JMP	(d12)
d12:
	STR	C,(f12)
	XFR	(cell),C
	STR	C,(v12)
# STB ((ptr)) writing 0x0000, preset True
	XFR	C,-1
	STR	C,(cell)
	XFR	B,0
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	STB	((ptr))
	BF	t13_0_8
	BL	t13_1_4
	BM	t13_2_2
	BZ	t13_3_1
	CLR	C,0
	JMP	(d13)
t13_3_1:
	CLR	C,1
	JMP	(d13)
t13_2_2:
	BZ	t13_3_3
	CLR	C,2
	JMP	(d13)
t13_3_3:
	CLR	C,3
	JMP	(d13)
t13_1_4:
	BM	t13_2_6
	BZ	t13_3_5
	CLR	C,4
	JMP	(d13)
t13_3_5:
	CLR	C,5
	JMP	(d13)
t13_2_6:
	BZ	t13_3_7
	CLR	C,6
	JMP	(d13)
t13_3_7:
	CLR	C,7
	JMP	(d13)
t13_0_8:
	BL	t13_1_12
	BM	t13_2_10
	BZ	t13_3_9
	CLR	C,8
	JMP	(d13)
t13_3_9:
	CLR	C,9
	JMP	(d13)
t13_2_10:
	BZ	t13_3_11
	CLR	C,10
	JMP	(d13)
t13_3_11:
	CLR	C,11
	JMP	(d13)
t13_1_12:
	BM	t13_2_14
	BZ	t13_3_13
	CLR	C,12
	JMP	(d13)
t13_3_13:
	CLR	C,13
	JMP	(d13)
t13_2_14:
	BZ	t13_3_15
	CLR	C,14
	JMP	(d13)
t13_3_15:
	CLR	C,15
	JMP	(d13)
d13:
	STR	C,(f13)
	XFR	(cell),C
	STR	C,(v13)
# STA ((ptr)) writing 0x8000, preset True
	XFR	C,-1
	STR	C,(cell)
	XFR	A,32768
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	STA	((ptr))
	BF	t14_0_8
	BL	t14_1_4
	BM	t14_2_2
	BZ	t14_3_1
	CLR	C,0
	JMP	(d14)
t14_3_1:
	CLR	C,1
	JMP	(d14)
t14_2_2:
	BZ	t14_3_3
	CLR	C,2
	JMP	(d14)
t14_3_3:
	CLR	C,3
	JMP	(d14)
t14_1_4:
	BM	t14_2_6
	BZ	t14_3_5
	CLR	C,4
	JMP	(d14)
t14_3_5:
	CLR	C,5
	JMP	(d14)
t14_2_6:
	BZ	t14_3_7
	CLR	C,6
	JMP	(d14)
t14_3_7:
	CLR	C,7
	JMP	(d14)
t14_0_8:
	BL	t14_1_12
	BM	t14_2_10
	BZ	t14_3_9
	CLR	C,8
	JMP	(d14)
t14_3_9:
	CLR	C,9
	JMP	(d14)
t14_2_10:
	BZ	t14_3_11
	CLR	C,10
	JMP	(d14)
t14_3_11:
	CLR	C,11
	JMP	(d14)
t14_1_12:
	BM	t14_2_14
	BZ	t14_3_13
	CLR	C,12
	JMP	(d14)
t14_3_13:
	CLR	C,13
	JMP	(d14)
t14_2_14:
	BZ	t14_3_15
	CLR	C,14
	JMP	(d14)
t14_3_15:
	CLR	C,15
	JMP	(d14)
d14:
	STR	C,(f14)
	XFR	(cell),C
	STR	C,(v14)
# STB ((ptr)) writing 0x8000, preset False
	XFR	C,-1
	STR	C,(cell)
	XFR	B,32768
	CLR	Y,0
	STB	((ptr))
	BF	t15_0_8
	BL	t15_1_4
	BM	t15_2_2
	BZ	t15_3_1
	CLR	C,0
	JMP	(d15)
t15_3_1:
	CLR	C,1
	JMP	(d15)
t15_2_2:
	BZ	t15_3_3
	CLR	C,2
	JMP	(d15)
t15_3_3:
	CLR	C,3
	JMP	(d15)
t15_1_4:
	BM	t15_2_6
	BZ	t15_3_5
	CLR	C,4
	JMP	(d15)
t15_3_5:
	CLR	C,5
	JMP	(d15)
t15_2_6:
	BZ	t15_3_7
	CLR	C,6
	JMP	(d15)
t15_3_7:
	CLR	C,7
	JMP	(d15)
t15_0_8:
	BL	t15_1_12
	BM	t15_2_10
	BZ	t15_3_9
	CLR	C,8
	JMP	(d15)
t15_3_9:
	CLR	C,9
	JMP	(d15)
t15_2_10:
	BZ	t15_3_11
	CLR	C,10
	JMP	(d15)
t15_3_11:
	CLR	C,11
	JMP	(d15)
t15_1_12:
	BM	t15_2_14
	BZ	t15_3_13
	CLR	C,12
	JMP	(d15)
t15_3_13:
	CLR	C,13
	JMP	(d15)
t15_2_14:
	BZ	t15_3_15
	CLR	C,14
	JMP	(d15)
t15_3_15:
	CLR	C,15
	JMP	(d15)
d15:
	STR	C,(f15)
	XFR	(cell),C
	STR	C,(v15)
# STA ((ptr)) writing 0x1234, preset False
	XFR	C,-1
	STR	C,(cell)
	XFR	A,4660
	CLR	Y,0
	STA	((ptr))
	BF	t16_0_8
	BL	t16_1_4
	BM	t16_2_2
	BZ	t16_3_1
	CLR	C,0
	JMP	(d16)
t16_3_1:
	CLR	C,1
	JMP	(d16)
t16_2_2:
	BZ	t16_3_3
	CLR	C,2
	JMP	(d16)
t16_3_3:
	CLR	C,3
	JMP	(d16)
t16_1_4:
	BM	t16_2_6
	BZ	t16_3_5
	CLR	C,4
	JMP	(d16)
t16_3_5:
	CLR	C,5
	JMP	(d16)
t16_2_6:
	BZ	t16_3_7
	CLR	C,6
	JMP	(d16)
t16_3_7:
	CLR	C,7
	JMP	(d16)
t16_0_8:
	BL	t16_1_12
	BM	t16_2_10
	BZ	t16_3_9
	CLR	C,8
	JMP	(d16)
t16_3_9:
	CLR	C,9
	JMP	(d16)
t16_2_10:
	BZ	t16_3_11
	CLR	C,10
	JMP	(d16)
t16_3_11:
	CLR	C,11
	JMP	(d16)
t16_1_12:
	BM	t16_2_14
	BZ	t16_3_13
	CLR	C,12
	JMP	(d16)
t16_3_13:
	CLR	C,13
	JMP	(d16)
t16_2_14:
	BZ	t16_3_15
	CLR	C,14
	JMP	(d16)
t16_3_15:
	CLR	C,15
	JMP	(d16)
d16:
	STR	C,(f16)
	XFR	(cell),C
	STR	C,(v16)
# STB ((ptr)) writing 0x1234, preset True
	XFR	C,-1
	STR	C,(cell)
	XFR	B,4660
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	STB	((ptr))
	BF	t17_0_8
	BL	t17_1_4
	BM	t17_2_2
	BZ	t17_3_1
	CLR	C,0
	JMP	(d17)
t17_3_1:
	CLR	C,1
	JMP	(d17)
t17_2_2:
	BZ	t17_3_3
	CLR	C,2
	JMP	(d17)
t17_3_3:
	CLR	C,3
	JMP	(d17)
t17_1_4:
	BM	t17_2_6
	BZ	t17_3_5
	CLR	C,4
	JMP	(d17)
t17_3_5:
	CLR	C,5
	JMP	(d17)
t17_2_6:
	BZ	t17_3_7
	CLR	C,6
	JMP	(d17)
t17_3_7:
	CLR	C,7
	JMP	(d17)
t17_0_8:
	BL	t17_1_12
	BM	t17_2_10
	BZ	t17_3_9
	CLR	C,8
	JMP	(d17)
t17_3_9:
	CLR	C,9
	JMP	(d17)
t17_2_10:
	BZ	t17_3_11
	CLR	C,10
	JMP	(d17)
t17_3_11:
	CLR	C,11
	JMP	(d17)
t17_1_12:
	BM	t17_2_14
	BZ	t17_3_13
	CLR	C,12
	JMP	(d17)
t17_3_13:
	CLR	C,13
	JMP	(d17)
t17_2_14:
	BZ	t17_3_15
	CLR	C,14
	JMP	(d17)
t17_3_15:
	CLR	C,15
	JMP	(d17)
d17:
	STR	C,(f17)
	XFR	(cell),C
	STR	C,(v17)
# STAB ((ptr)) writing 0x0000, preset True
	XFR	C,-1
	STR	C,(cell)
	XFR	A,0
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	STAB	((ptr))
	BF	t18_0_8
	BL	t18_1_4
	BM	t18_2_2
	BZ	t18_3_1
	CLR	C,0
	JMP	(d18)
t18_3_1:
	CLR	C,1
	JMP	(d18)
t18_2_2:
	BZ	t18_3_3
	CLR	C,2
	JMP	(d18)
t18_3_3:
	CLR	C,3
	JMP	(d18)
t18_1_4:
	BM	t18_2_6
	BZ	t18_3_5
	CLR	C,4
	JMP	(d18)
t18_3_5:
	CLR	C,5
	JMP	(d18)
t18_2_6:
	BZ	t18_3_7
	CLR	C,6
	JMP	(d18)
t18_3_7:
	CLR	C,7
	JMP	(d18)
t18_0_8:
	BL	t18_1_12
	BM	t18_2_10
	BZ	t18_3_9
	CLR	C,8
	JMP	(d18)
t18_3_9:
	CLR	C,9
	JMP	(d18)
t18_2_10:
	BZ	t18_3_11
	CLR	C,10
	JMP	(d18)
t18_3_11:
	CLR	C,11
	JMP	(d18)
t18_1_12:
	BM	t18_2_14
	BZ	t18_3_13
	CLR	C,12
	JMP	(d18)
t18_3_13:
	CLR	C,13
	JMP	(d18)
t18_2_14:
	BZ	t18_3_15
	CLR	C,14
	JMP	(d18)
t18_3_15:
	CLR	C,15
	JMP	(d18)
d18:
	STR	C,(f18)
	XFR	(cell),C
	STR	C,(v18)
# STAB ((ptr)) writing 0x0080, preset False
	XFR	C,-1
	STR	C,(cell)
	XFR	A,128
	CLR	Y,0
	STAB	((ptr))
	BF	t19_0_8
	BL	t19_1_4
	BM	t19_2_2
	BZ	t19_3_1
	CLR	C,0
	JMP	(d19)
t19_3_1:
	CLR	C,1
	JMP	(d19)
t19_2_2:
	BZ	t19_3_3
	CLR	C,2
	JMP	(d19)
t19_3_3:
	CLR	C,3
	JMP	(d19)
t19_1_4:
	BM	t19_2_6
	BZ	t19_3_5
	CLR	C,4
	JMP	(d19)
t19_3_5:
	CLR	C,5
	JMP	(d19)
t19_2_6:
	BZ	t19_3_7
	CLR	C,6
	JMP	(d19)
t19_3_7:
	CLR	C,7
	JMP	(d19)
t19_0_8:
	BL	t19_1_12
	BM	t19_2_10
	BZ	t19_3_9
	CLR	C,8
	JMP	(d19)
t19_3_9:
	CLR	C,9
	JMP	(d19)
t19_2_10:
	BZ	t19_3_11
	CLR	C,10
	JMP	(d19)
t19_3_11:
	CLR	C,11
	JMP	(d19)
t19_1_12:
	BM	t19_2_14
	BZ	t19_3_13
	CLR	C,12
	JMP	(d19)
t19_3_13:
	CLR	C,13
	JMP	(d19)
t19_2_14:
	BZ	t19_3_15
	CLR	C,14
	JMP	(d19)
t19_3_15:
	CLR	C,15
	JMP	(d19)
d19:
	STR	C,(f19)
	XFR	(cell),C
	STR	C,(v19)
# STAB ((ptr)) writing 0x0034, preset True
	XFR	C,-1
	STR	C,(cell)
	XFR	A,52
	XFR	Y,-1
	XFR	C,-32768
	ADD	Y,C
	XFR	Y,1
	STAB	((ptr))
	BF	t20_0_8
	BL	t20_1_4
	BM	t20_2_2
	BZ	t20_3_1
	CLR	C,0
	JMP	(d20)
t20_3_1:
	CLR	C,1
	JMP	(d20)
t20_2_2:
	BZ	t20_3_3
	CLR	C,2
	JMP	(d20)
t20_3_3:
	CLR	C,3
	JMP	(d20)
t20_1_4:
	BM	t20_2_6
	BZ	t20_3_5
	CLR	C,4
	JMP	(d20)
t20_3_5:
	CLR	C,5
	JMP	(d20)
t20_2_6:
	BZ	t20_3_7
	CLR	C,6
	JMP	(d20)
t20_3_7:
	CLR	C,7
	JMP	(d20)
t20_0_8:
	BL	t20_1_12
	BM	t20_2_10
	BZ	t20_3_9
	CLR	C,8
	JMP	(d20)
t20_3_9:
	CLR	C,9
	JMP	(d20)
t20_2_10:
	BZ	t20_3_11
	CLR	C,10
	JMP	(d20)
t20_3_11:
	CLR	C,11
	JMP	(d20)
t20_1_12:
	BM	t20_2_14
	BZ	t20_3_13
	CLR	C,12
	JMP	(d20)
t20_3_13:
	CLR	C,13
	JMP	(d20)
t20_2_14:
	BZ	t20_3_15
	CLR	C,14
	JMP	(d20)
t20_3_15:
	CLR	C,15
	JMP	(d20)
d20:
	STR	C,(f20)
	XFR	(cell),C
	STR	C,(v20)
# JSR ((fptr)): sub sets hit; X comes back
	XFR	X,4660
	JSR	((fptr))
	STX	(xs)
# JMP ((jptr))
	JMP	((jptr))
	CLR	C,0
	STR	C,(jhit)
jback:
tstart:
	LDA	(ptr)
	LDA	(A)
	LDA	((ptr))
	LDB	(ptr)
	STA	(B)
	STA	((ptr))
	LDAB	((ptr))
	LDB	(fptr)
	JSR	(B)
	JSR	((fptr))
	LDB	(jptr2)
	JMP	(B)
j2:
	JMP	((jptr3))
j3:
tend:
	POP	X,1
	RSR
sub:
	XFR	C,4660
	STR	C,(hit)
	RSR
jtgt:
	CLR	C,7
	STR	C,(jhit)
	JMP	(jback)
nop:
	RSR
	.data
ptr:	.word	cell
fptr:	.word	sub
jptr:	.word	jtgt
jptr2:	.word	j2
jptr3:	.word	j3
cell:	.word	0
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
xs:	.word	0
hit:	.word	0
jhit:	.word	0
