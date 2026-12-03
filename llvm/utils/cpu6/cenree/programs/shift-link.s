# What SLR and SRR leave in Link, and the one-bit Link chains O3.4 builds
# for constant wide shifts (OPTIMIZATION_PLAN O3.4). RLR B,0 of a cleared B
# reads Link back as 0 or 1.
#   l_slr   SLR 0x8001,0 -> Link is the old bit 15 (1)
#   l_slr0  SLR 0x4001,0 -> 0
#   l_slr4  SLR 0x1000,3 (by 4) -> the last bit out, bit 12 (1)
#   l_srr   SRR 0x0001,0 -> Link is the old bit 0 (1)
#   l_srr0  SRR 0x0002,0 -> 0
#   shl     0x1234:8765 << 1, SLR lo,0; RLR hi,0       -> 2469:0eca
#   srl     0x8001:0002 >> 1, RL; RRR hi,0; RRR lo,0  -> 4000:8001
#   sra     0x8001:0002 >> 1, SRR hi,0; RRR lo,0      -> c000:8001
#   srl2    0x8001:0002 >> 2, then SRR hi,0; RRR lo,0 -> 2000:4000
#   image.py shift-link.s -o build/cenree/shift-link
# CENREE-EXPECT: l_slr=0001
# CENREE-EXPECT: l_slr0=0000
# CENREE-EXPECT: l_slr4=0001
# CENREE-EXPECT: l_srr=0001
# CENREE-EXPECT: l_srr0=0000
# CENREE-EXPECT: r_shl=24690eca
# CENREE-EXPECT: r_srl=40008001
# CENREE-EXPECT: r_sra=c0008001
# CENREE-EXPECT: r_srl2=20004000

	.text
	.globl	main
main:
	CLR	B,0
	XFR	A,-32767
	SLR	A,0
	RLR	B,0
	STR	B,(l_slr)
	CLR	B,0
	XFR	A,16385
	SLR	A,0
	RLR	B,0
	STR	B,(l_slr0)
	CLR	B,0
	XFR	A,4096
	SLR	A,3
	RLR	B,0
	STR	B,(l_slr4)
	CLR	B,0
	XFR	A,1
	SRR	A,0
	RLR	B,0
	STR	B,(l_srr)
	CLR	B,0
	XFR	A,2
	SRR	A,0
	RLR	B,0
	STR	B,(l_srr0)

	XFR	A,4660
	XFR	B,-30875
	SLR	B,0
	RLR	A,0
	STR	A,(r_shl)
	STR	B,(r_shl+2)

	XFR	A,-32767
	XFR	B,2
	RL
	RRR	A,0
	RRR	B,0
	STR	A,(r_srl)
	STR	B,(r_srl+2)
	SRR	A,0
	RRR	B,0
	STR	A,(r_srl2)
	STR	B,(r_srl2+2)

	XFR	A,-32767
	XFR	B,2
	SRR	A,0
	RRR	B,0
	STR	A,(r_sra)
	STR	B,(r_sra+2)
	RSR

	.data
l_slr:	.word	0
l_slr0:	.word	0
l_slr4:	.word	0
l_srr:	.word	0
l_srr0:	.word	0
r_shl:	.word	0, 0
r_srl:	.word	0, 0
r_sra:	.word	0, 0
r_srl2:	.word	0, 0
