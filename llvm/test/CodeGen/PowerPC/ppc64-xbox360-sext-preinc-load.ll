; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -O2 -verify-machineinstrs < %s | FileCheck %s
;
; With 32-bit pointers in 64-bit registers, the address of a global is the
; sum of a high part in a register and the low part of the symbol. A load
; from the global can then become an update load that displaces the base by
; that low part. There is no lwau, so a word load that sign extends to i64
; must not use an update form with a displacement.

@Words = internal global [3 x i32] zeroinitializer, align 4

declare void @use(i64)

; CHECK-LABEL: sext_words:
; CHECK-NOT: lwzu
; CHECK-DAG: lis [[HI:[0-9]+]], Words@ha
; CHECK-DAG: li [[LO:[0-9]+]], Words@l
; CHECK: lwax 3, [[HI]], [[LO]]
; CHECK-NOT: lwzu
; CHECK: bl use
; CHECK: lwa 3, 4({{[0-9]+}})
; CHECK: bl use
; CHECK: lwa 3, 8({{[0-9]+}})
; CHECK: bl use
; CHECK: blr
define void @sext_words() {
entry:
  %0 = load i32, ptr @Words, align 4
  %a = sext i32 %0 to i64
  call void @use(i64 %a)
  %1 = load i32, ptr getelementptr inbounds nuw (i8, ptr @Words, i32 4), align 4
  %b = sext i32 %1 to i64
  call void @use(i64 %b)
  %2 = load i32, ptr getelementptr inbounds nuw (i8, ptr @Words, i32 8), align 4
  %c = sext i32 %2 to i64
  call void @use(i64 %c)
  ret void
}

; A zero-extending word load has an update form.
; CHECK-LABEL: zext_words:
; CHECK: lis [[HI:[0-9]+]], Words@ha
; CHECK: lwzu 3, Words@l([[HI]])
; CHECK: bl use
; CHECK: lwz 3, 4({{[0-9]+}})
; CHECK: bl use
; CHECK: blr
define void @zext_words() {
entry:
  %0 = load i32, ptr @Words, align 4
  %a = zext i32 %0 to i64
  call void @use(i64 %a)
  %1 = load i32, ptr getelementptr inbounds nuw (i8, ptr @Words, i32 4), align 4
  %b = zext i32 %1 to i64
  call void @use(i64 %b)
  ret void
}
