# Memory forms of INR, DCR, CLR, IVR, SRR and the 0x35 (SLR) opcode on
# a word (OPTIMIZATION_PLAN O4.2). Each runs with Fault and Link preset to
# 1 and to 0; fl<n> is Fault*8 + Link*4 + Minus*2 + Value after it,
# v<n> the word after it. tstart..tend times
# the register sequence against the memory form (window.__log).
#   image.py rmw-mem.s -o build/cenree/rmw-mem
# Results (CenREE v0.23): IVR keeps Fault and Link; INR and DCR keep Link;
# CLR clears all but Value; SRR and 0x35 (SLR on memory) put the bit
# shifted out in Link. The values match the register forms.
# CENREE-EXPECT: fl0r=000c
# CENREE-EXPECT: v0r=1234
# CENREE-EXPECT: fl1r=000e
# CENREE-EXPECT: v1r=ff0f
# CENREE-EXPECT: fl2r=000e
# CENREE-EXPECT: v2r=ff0f
# CENREE-EXPECT: fl3r=000e
# CENREE-EXPECT: v3r=8000
# CENREE-EXPECT: fl4r=0005
# CENREE-EXPECT: v4r=0000
# CENREE-EXPECT: fl5r=000e
# CENREE-EXPECT: v5r=c000
# CENREE-EXPECT: fl6r=0000
# CENREE-EXPECT: v6r=0005
# CENREE-EXPECT: fl7r=000c
# CENREE-EXPECT: v7r=0002
# CENREE-EXPECT: fl8r=000a
# CENREE-EXPECT: v8r=8002
# CENREE-EXPECT: fl9r=000a
# CENREE-EXPECT: v9r=8002
# CENREE-EXPECT: fl10r=0004
# CENREE-EXPECT: v10r=0110
# CENREE-EXPECT: fl11r=0001
# CENREE-EXPECT: v11r=1234
# CENREE-EXPECT: fl12r=0002
# CENREE-EXPECT: v12r=ff0f
# CENREE-EXPECT: fl13r=0002
# CENREE-EXPECT: v13r=ff0f
# CENREE-EXPECT: fl14r=000a
# CENREE-EXPECT: v14r=8000
# CENREE-EXPECT: fl15r=0001
# CENREE-EXPECT: v15r=0000
# CENREE-EXPECT: fl16r=0006
# CENREE-EXPECT: v16r=c000
# CENREE-EXPECT: fl17r=0000
# CENREE-EXPECT: v17r=0005
# CENREE-EXPECT: fl18r=000c
# CENREE-EXPECT: v18r=0002
# CENREE-EXPECT: fl19r=000a
# CENREE-EXPECT: v19r=8002
# CENREE-EXPECT: fl20r=000a
# CENREE-EXPECT: v20r=8002
# CENREE-EXPECT: fl21r=0000
# CENREE-EXPECT: v21r=0110

	.text
	.globl	main
main:
	STK	X,1
	DCR	S,3
# preset only, value 0x1234, F=L=1
	XFR	Z,4660
	STR	Z,(w)
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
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
	STR	C,(fl0r)
	XFR	(w),C
	STR	C,(v0r)
# IVR (w), value 0x00f0, F=L=1
	XFR	Z,240
	STR	Z,(w)
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	IVR	(w),0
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
	STR	C,(fl1r)
	XFR	(w),C
	STR	C,(v1r)
# IVR (S),2, value 0x00f0, F=L=1
	XFR	Z,240
	STR	Z,(S),2
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	IVR	(S),2,0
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
	STR	C,(fl2r)
	XFR	(S),C,2
	STR	C,(v2r)
# INR (w),0, value 0x7fff, F=L=1
	XFR	Z,32767
	STR	Z,(w)
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	INR	(w),0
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
	STR	C,(fl3r)
	XFR	(w),C
	STR	C,(v3r)
# DCR (w),0, value 0x0001, F=L=1
	XFR	Z,1
	STR	Z,(w)
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	DCR	(w),0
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
	STR	C,(fl4r)
	XFR	(w),C
	STR	C,(v4r)
# SRR (w),0, value 0x8001, F=L=1
	XFR	Z,-32767
	STR	Z,(w)
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	SRR	(w),0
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
	STR	C,(fl5r)
	XFR	(w),C
	STR	C,(v5r)
# CLR (w),5, value 0x1234, F=L=1
	XFR	Z,4660
	STR	Z,(w)
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	CLR	(w),5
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
	STR	C,(fl6r)
	XFR	(w),C
	STR	C,(v6r)
# 0x35 (w),0, value 0x8001, F=L=1
	XFR	Z,-32767
	STR	Z,(w)
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	.byte	0x35,0x10
	.word	w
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
	STR	C,(fl7r)
	XFR	(w),C
	STR	C,(v7r)
# 0x35 (w),0, value 0x4001, F=L=1
	XFR	Z,16385
	STR	Z,(w)
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	.byte	0x35,0x10
	.word	w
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
	STR	C,(fl8r)
	XFR	(w),C
	STR	C,(v8r)
# 0x35 (S),2,0, value 0x4001, F=L=1
	XFR	Z,16385
	STR	Z,(S),2
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	.byte	0x35,0xb0
	.word	2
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
	STR	C,(fl9r)
	XFR	(S),C,2
	STR	C,(v9r)
# INR (w),15, value 0x0100, F=L=1
	XFR	Z,256
	STR	Z,(w)
	XFR	A,-1
	XFR	B,-32768
	ADD	A,B
	INR	(w),15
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
	STR	C,(fl10r)
	XFR	(w),C
	STR	C,(v10r)
# preset only, value 0x1234, F=L=0
	XFR	Z,4660
	STR	Z,(w)
	CLR	A,0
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
	STR	C,(fl11r)
	XFR	(w),C
	STR	C,(v11r)
# IVR (w), value 0x00f0, F=L=0
	XFR	Z,240
	STR	Z,(w)
	CLR	A,0
	IVR	(w),0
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
	STR	C,(fl12r)
	XFR	(w),C
	STR	C,(v12r)
# IVR (S),2, value 0x00f0, F=L=0
	XFR	Z,240
	STR	Z,(S),2
	CLR	A,0
	IVR	(S),2,0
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
	STR	C,(fl13r)
	XFR	(S),C,2
	STR	C,(v13r)
# INR (w),0, value 0x7fff, F=L=0
	XFR	Z,32767
	STR	Z,(w)
	CLR	A,0
	INR	(w),0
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
	STR	C,(fl14r)
	XFR	(w),C
	STR	C,(v14r)
# DCR (w),0, value 0x0001, F=L=0
	XFR	Z,1
	STR	Z,(w)
	CLR	A,0
	DCR	(w),0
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
	STR	C,(fl15r)
	XFR	(w),C
	STR	C,(v15r)
# SRR (w),0, value 0x8001, F=L=0
	XFR	Z,-32767
	STR	Z,(w)
	CLR	A,0
	SRR	(w),0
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
	STR	C,(fl16r)
	XFR	(w),C
	STR	C,(v16r)
# CLR (w),5, value 0x1234, F=L=0
	XFR	Z,4660
	STR	Z,(w)
	CLR	A,0
	CLR	(w),5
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
	STR	C,(fl17r)
	XFR	(w),C
	STR	C,(v17r)
# 0x35 (w),0, value 0x8001, F=L=0
	XFR	Z,-32767
	STR	Z,(w)
	CLR	A,0
	.byte	0x35,0x10
	.word	w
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
	STR	C,(fl18r)
	XFR	(w),C
	STR	C,(v18r)
# 0x35 (w),0, value 0x4001, F=L=0
	XFR	Z,16385
	STR	Z,(w)
	CLR	A,0
	.byte	0x35,0x10
	.word	w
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
	STR	C,(fl19r)
	XFR	(w),C
	STR	C,(v19r)
# 0x35 (S),2,0, value 0x4001, F=L=0
	XFR	Z,16385
	STR	Z,(S),2
	CLR	A,0
	.byte	0x35,0xb0
	.word	2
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
	STR	C,(fl20r)
	XFR	(S),C,2
	STR	C,(v20r)
# INR (w),15, value 0x0100, F=L=0
	XFR	Z,256
	STR	Z,(w)
	CLR	A,0
	INR	(w),15
	BF	t21_0_8
	BL	t21_1_4
	BM	t21_2_2
	BZ	t21_3_1
	CLR	C,0
	JMP	(d21)
t21_3_1:
	CLR	C,1
	JMP	(d21)
t21_2_2:
	BZ	t21_3_3
	CLR	C,2
	JMP	(d21)
t21_3_3:
	CLR	C,3
	JMP	(d21)
t21_1_4:
	BM	t21_2_6
	BZ	t21_3_5
	CLR	C,4
	JMP	(d21)
t21_3_5:
	CLR	C,5
	JMP	(d21)
t21_2_6:
	BZ	t21_3_7
	CLR	C,6
	JMP	(d21)
t21_3_7:
	CLR	C,7
	JMP	(d21)
t21_0_8:
	BL	t21_1_12
	BM	t21_2_10
	BZ	t21_3_9
	CLR	C,8
	JMP	(d21)
t21_3_9:
	CLR	C,9
	JMP	(d21)
t21_2_10:
	BZ	t21_3_11
	CLR	C,10
	JMP	(d21)
t21_3_11:
	CLR	C,11
	JMP	(d21)
t21_1_12:
	BM	t21_2_14
	BZ	t21_3_13
	CLR	C,12
	JMP	(d21)
t21_3_13:
	CLR	C,13
	JMP	(d21)
t21_2_14:
	BZ	t21_3_15
	CLR	C,14
	JMP	(d21)
t21_3_15:
	CLR	C,15
	JMP	(d21)
d21:
	STR	C,(fl21r)
	XFR	(w),C
	STR	C,(v21r)
tstart:
	LDA	(w)
	INR	A,2
	STA	(w)
	INR	(w),2
	XFR	(w),C
	INR	C,2
	STR	C,(w)
	LDA	(S),2
	INR	A,2
	STA	(S),2
	INR	(S),2,2
	XFR	Z,w
	LDA	(Z)
	INR	A,2
	STA	(Z)
	INR	(Z),0,2
	CLR	A,5
	STA	(w)
	CLR	(w),5
	CLR	A,5
	STA	(S),2
	CLR	(S),2,5
	LDA	(w)
	IVA
	STA	(w)
	IVR	(w),0
	LDA	(w)
	SRA
	STA	(w)
	SRR	(w),0
tend:
	INR	S,3
	POP	X,1
	RSR

	.data
w:	.word	0
fl0r:	.word	0
v0r:	.word	0
fl1r:	.word	0
v1r:	.word	0
fl2r:	.word	0
v2r:	.word	0
fl3r:	.word	0
v3r:	.word	0
fl4r:	.word	0
v4r:	.word	0
fl5r:	.word	0
v5r:	.word	0
fl6r:	.word	0
v6r:	.word	0
fl7r:	.word	0
v7r:	.word	0
fl8r:	.word	0
v8r:	.word	0
fl9r:	.word	0
v9r:	.word	0
fl10r:	.word	0
v10r:	.word	0
fl11r:	.word	0
v11r:	.word	0
fl12r:	.word	0
v12r:	.word	0
fl13r:	.word	0
v13r:	.word	0
fl14r:	.word	0
v14r:	.word	0
fl15r:	.word	0
v15r:	.word	0
fl16r:	.word	0
v16r:	.word	0
fl17r:	.word	0
v17r:	.word	0
fl18r:	.word	0
v18r:	.word	0
fl19r:	.word	0
v19r:	.word	0
fl20r:	.word	0
v20r:	.word	0
fl21r:	.word	0
v21r:	.word	0
