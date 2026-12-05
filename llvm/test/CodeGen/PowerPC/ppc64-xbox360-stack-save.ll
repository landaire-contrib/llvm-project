; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -O2 -verify-machineinstrs < %s | FileCheck %s
;
; Under the ILP32 ABI the stack pointer is a pointer, so saving and restoring
; it copies r1 to and from 32-bit registers rather than x1.

declare void @use(ptr)

; CHECK-LABEL: save_restore:
; CHECK: stwu 1, -{{[0-9]+}}(1)
; CHECK: stwux {{[0-9]+}}, 1, {{[0-9]+}}
; CHECK: bl use
; CHECK: lwz [[LINK:[0-9]+]], 0(1)
; CHECK-NEXT: mr 1, {{[0-9]+}}
; CHECK-NEXT: stw [[LINK]], 0(1)
; CHECK: blr
define void @save_restore(i32 %n) {
entry:
  %sp = call ptr @llvm.stacksave.p0()
  %buf = alloca i8, i32 %n, align 16
  call void @use(ptr %buf)
  call void @llvm.stackrestore.p0(ptr %sp)
  ret void
}
