; RUN: llc -mtriple=cpu6 -verify-machineinstrs < %s | FileCheck %s

; foldMemoryOperandImpl: under register pressure the spiller rewrites a
; reload, an increment or a clear, and a spill of the same slot as one
; memory-form instruction on (S),d.

@ramp = external constant [0 x i8]

; The inlined Mandelbrot step keeps the column loop's counters on the stack.
; n += 1 becomes INR on its slot and ci -= 2 becomes DCR (count 1 is 2).
; CHECK-LABEL: picture:
; CHECK: INR (S),{{[0-9]+}},0
; CHECK: DCR (S),{{[0-9]+}},1
define i16 @picture(ptr %out) optsize {
entry:
  br label %for.cond1.preheader

for.cond1.preheader:                              ; preds = %entry, %for.end
  %n.019 = phi i16 [ 0, %entry ], [ %inc, %for.end ]
  %ci.018 = phi i16 [ 22, %entry ], [ %sub, %for.end ]
  %row.017 = phi i16 [ 0, %entry ], [ %inc7, %for.end ]
  br label %for.body.i.preheader

for.body.i.preheader:                             ; preds = %for.cond1.preheader, %iter.exit
  %cr.016 = phi i16 [ -40, %for.cond1.preheader ], [ %add, %iter.exit ]
  %col.015 = phi i16 [ 0, %for.cond1.preheader ], [ %inc5, %iter.exit ]
  %n.114 = phi i16 [ %n.019, %for.cond1.preheader ], [ %inc, %iter.exit ]
  br label %for.body.i

for.body.i:                                       ; preds = %for.body.i.preheader, %for.inc.i
  %zr.027.i = phi i16 [ %add7.i, %for.inc.i ], [ 0, %for.body.i.preheader ]
  %zi.026.i = phi i16 [ %add5.i, %for.inc.i ], [ 0, %for.body.i.preheader ]
  %n.025.i = phi i16 [ %inc.i, %for.inc.i ], [ 0, %for.body.i.preheader ]
  %mul.i = mul nsw i16 %zr.027.i, %zr.027.i
  %mul1.i = mul nsw i16 %zi.026.i, %zi.026.i
  %add.i = add nuw nsw i16 %mul1.i, %mul.i
  %cmp2.i = icmp samesign ugt i16 %add.i, 1023
  br i1 %cmp2.i, label %iter.exit, label %for.inc.i

for.inc.i:                                        ; preds = %for.body.i
  %mul3.i = mul nsw i16 %zi.026.i, %zr.027.i
  %shr.i = ashr i16 %mul3.i, 3
  %add5.i = add nsw i16 %shr.i, %ci.018
  %sub.i = sub nsw i16 %mul.i, %mul1.i
  %shr6.i = ashr i16 %sub.i, 4
  %add7.i = add nsw i16 %shr6.i, %cr.016
  %inc.i = add nuw nsw i16 %n.025.i, 1
  %cmp.i = icmp samesign ult i16 %n.025.i, 9
  br i1 %cmp.i, label %for.body.i, label %iter.exit

iter.exit:                                        ; preds = %for.body.i, %for.inc.i
  %n.0.lcssa.i = phi i16 [ %n.025.i, %for.body.i ], [ 10, %for.inc.i ]
  %arrayidx = getelementptr inbounds nuw i8, ptr @ramp, i16 %n.0.lcssa.i
  %0 = load i8, ptr %arrayidx, align 1
  %inc = add nsw i16 %n.114, 1
  %arrayidx4 = getelementptr inbounds i8, ptr %out, i16 %n.114
  store i8 %0, ptr %arrayidx4, align 1
  %add = add nsw i16 %cr.016, 1
  %inc5 = add nuw nsw i16 %col.015, 1
  %cmp2 = icmp samesign ult i16 %col.015, 77
  br i1 %cmp2, label %for.body.i.preheader, label %for.end

for.end:                                          ; preds = %iter.exit
  %sub = add nsw i16 %ci.018, -2
  %inc7 = add nuw nsw i16 %row.017, 1
  %cmp = icmp samesign ult i16 %row.017, 22
  br i1 %cmp, label %for.cond1.preheader, label %for.end8

for.end8:                                         ; preds = %for.end
  ret i16 %inc
}

; The 0 that a signed i32 compare's result starts from is stored straight
; to its slot with CLR.
; CHECK-LABEL: lcmp:
; CHECK: CLR (S),0,0
; CHECK-NOT: CLR {{[A-Z]}},0
; CHECK: RSR
define i16 @lcmp(i32 %a, i32 %b) {
entry:
  %cmp = icmp slt i32 %a, %b
  %conv = zext i1 %cmp to i16
  ret i16 %conv
}
