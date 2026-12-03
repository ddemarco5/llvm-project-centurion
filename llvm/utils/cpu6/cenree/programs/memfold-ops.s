# The memory forms of INR, DCR, CLR, IVR and SRR (0x30-0x34, odd high
# nibble), absolute and indexed from S, against what the register forms do
# (OPTIMIZATION_PLAN O3.3, foldMemoryOperandImpl). Each result is checked:
#   r_inr  0x1234 INR (w),2   -> +3       r_dcr  0x1234 DCR (w),0 -> -1
#   r_clr  0xffff CLR (w),5   -> 5        r_ivr  0x00f0 IVR (w),0 -> 0xff0f
#   r_srr  0x8010 SRR (w),3   -> >> 4 arithmetic, 0xf801
#   r_sinr 7 on the stack, INR (S),0,3 -> 11
#   r_sclr 0xffff on the stack, CLR (S),0,9 -> 9
#   image.py memfold-ops.s -o build/cenree/memfold-ops
# CENREE-EXPECT: r_inr=1237
# CENREE-EXPECT: r_dcr=1233
# CENREE-EXPECT: r_clr=0005
# CENREE-EXPECT: r_ivr=ff0f
# CENREE-EXPECT: r_srr=f801
# CENREE-EXPECT: r_sinr=000b
# CENREE-EXPECT: r_sclr=0009

	.text
	.globl	main
main:
	XFR	A,4660
	STR	A,(r_inr)
	INR	(r_inr),2
	STR	A,(r_dcr)
	DCR	(r_dcr),0
	XFR	A,-1
	STR	A,(r_clr)
	CLR	(r_clr),5
	XFR	A,240
	STR	A,(r_ivr)
	IVR	(r_ivr),0
	XFR	A,-32752
	STR	A,(r_srr)
	SRR	(r_srr),3
	DCR	S,1
	XFR	A,7
	STR	A,(S),0
	INR	(S),0,3
	XFR	(S),A,0
	STR	A,(r_sinr)
	XFR	A,-1
	STR	A,(S),0
	CLR	(S),0,9
	XFR	(S),A,0
	STR	A,(r_sclr)
	INR	S,1
	RSR

	.data
r_inr:	.word	0
r_dcr:	.word	0
r_clr:	.word	0
r_ivr:	.word	0
r_srr:	.word	0
r_sinr:	.word	0
r_sclr:	.word	0
