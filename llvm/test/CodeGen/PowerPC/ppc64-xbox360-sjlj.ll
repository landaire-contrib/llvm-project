; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -O2 -verify-machineinstrs < %s | FileCheck %s
;
; Under the ILP32 ABI the slots of a __builtin_setjmp buffer are four bytes
; wide even though the GPRs are 64 bits wide: setjmp stores the resume address
; and the base pointer as words, and longjmp reloads them as words.

; CHECK-LABEL: set:
; CHECK: stw {{[0-9]+}}, 8([[BUF:[0-9]+]])
; CHECK: stw 1, 16([[BUF]])
; CHECK: bcl 20, 31, [[MAIN:\.LBB[0-9_]+]]
; CHECK: [[MAIN]]:
; CHECK: mflr [[LR:[0-9]+]]
; CHECK-NEXT: stw [[LR]], 4({{[0-9]+}})
define i32 @set(ptr %buf) {
entry:
  %fa = call ptr @llvm.frameaddress.p0(i32 0)
  store ptr %fa, ptr %buf, align 4
  %sp = call ptr @llvm.stacksave.p0()
  %spslot = getelementptr inbounds i8, ptr %buf, i32 8
  store ptr %sp, ptr %spslot, align 4
  %r = call i32 @llvm.eh.sjlj.setjmp(ptr %buf)
  ret i32 %r
}

; CHECK-LABEL: jump:
; CHECK: lwz 31, 0([[B:[0-9]+]])
; CHECK-NEXT: lwz [[IP:[0-9]+]], 4([[B]])
; CHECK-NEXT: lwz 1, 8([[B]])
; CHECK-DAG: mtctr [[IP]]
; CHECK-DAG: lwz 30, 16([[B]])
; CHECK: bctr
define void @jump(ptr %buf) {
entry:
  call void @llvm.eh.sjlj.longjmp(ptr %buf)
  unreachable
}
