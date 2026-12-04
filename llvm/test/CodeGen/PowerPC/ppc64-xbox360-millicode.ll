; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -mattr=+xbox360-millicode \
; RUN:   -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=INLINE
; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -mattr=+xbox360-millicode \
; RUN:   -enable-shrink-wrap=true -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=SHRINK

; __savegprlr_N takes LR in r12 and stores r(N)-r31 and LR below the incoming
; stack pointer, before the frame is claimed. __restgprlr_N reloads them after
; the frame is released and returns. The unwinder of the Xbox 360 kernel
; recognizes this prologue: mflr r12, a call of the save routine, stwu.

declare void @callee()

define i32 @saves_r28(i32 %a) optsize {
; CHECK-LABEL: saves_r28:
; CHECK:       mflr 12
; CHECK-NEXT:  bl __savegprlr_28
; CHECK-NEXT:  stwu 1, -
; CHECK-NOT:   std 2{{[89]}}, {{.*}}(1)
; CHECK-NOT:   std 3{{[01]}}, {{.*}}(1)
; CHECK:       addi 1, 1,
; CHECK-NEXT:  b __restgprlr_28
; CHECK-NOT:   blr
; INLINE-LABEL: saves_r28:
; INLINE:       mflr 0
; INLINE:       std 28,
; INLINE:       blr
  call void asm sideeffect "", "~{r28},~{r30}"()
  call void @callee()
  ret i32 %a
}

; The routine also covers r29 and r31, which the function does not use.
define void @covers_unused(i32 %a) minsize {
; CHECK-LABEL: covers_unused:
; CHECK:       bl __savegprlr_29
; CHECK:       b __restgprlr_29
  call void asm sideeffect "", "~{r29}"()
  call void @callee()
  ret void
}

; Without optsize, the saves stay inline.
define void @speed(i32 %a) {
; CHECK-LABEL: speed:
; CHECK-NOT:   __savegprlr
; CHECK:       std 30,
; CHECK:       blr
  call void asm sideeffect "", "~{r30}"()
  call void @callee()
  ret void
}

; The CR fields go through r0, since the routine takes LR in r12. The save
; slot of CR, below the incoming stack pointer, is outside the routine's area.
define void @saves_cr(i32 %a) optsize {
; CHECK-LABEL: saves_cr:
; CHECK:       mflr 12
; CHECK-NEXT:  mfcr 0
; CHECK-NEXT:  bl __savegprlr_30
; CHECK-NEXT:  stw 0, -4(1)
; CHECK-NEXT:  stwu 1, -
; CHECK:       addi 1, 1,
; CHECK-NEXT:  lwz 12, -4(1)
; CHECK-NEXT:  mtocrf 32, 12
; CHECK-NEXT:  b __restgprlr_30
  call void asm sideeffect "", "~{r30},~{cr2}"()
  call void @callee()
  ret void
}

; A tail call cannot return through __restgprlr_N: its epilogue restores the
; registers and LR from the routine's slots, and the other returns still go
; through the routine.
define void @tail_call(i32 %a) optsize {
; CHECK-LABEL: tail_call:
; CHECK:       mflr 12
; CHECK-NEXT:  bl __savegprlr_29
; CHECK:       beq
; CHECK:       addi 1, 1, [[SIZE:[0-9]+]]
; CHECK-NEXT:  b __restgprlr_29
; CHECK:       ld 31, {{[0-9]+}}(1)
; CHECK-NEXT:  ld 30, {{[0-9]+}}(1)
; CHECK-NEXT:  ld 29, {{[0-9]+}}(1)
; CHECK-NEXT:  addi 1, 1, [[SIZE]]
; CHECK-NEXT:  lwz 0, -8(1)
; CHECK-NEXT:  mtlr 0
; CHECK-NEXT:  b callee
  call void asm sideeffect "", "~{r29}"()
  call void @callee()
  %c = icmp eq i32 %a, 0
  br i1 %c, label %t, label %r
t:
  tail call void @callee()
  ret void
r:
  ret void
}

; A function with a frame pointer, here for a dynamic allocation, keeps the
; inline saves.
define void @frame_pointer(i32 %n) optsize {
; CHECK-LABEL: frame_pointer:
; CHECK-NOT:   __savegprlr
; CHECK:       mr 31, 1
; CHECK-NOT:   __restgprlr
; CHECK:       blr
  %p = alloca i8, i32 %n
  call void asm sideeffect "", "~{r30}"()
  call void @use(ptr %p)
  ret void
}

declare void @use(ptr)

; A shrink-wrapped prologue may run where r12 is live, so the saves stay
; inline.
define void @shrink_wrapped(i32 %a) optsize {
; SHRINK-LABEL: shrink_wrapped:
; SHRINK:       beqlr
; SHRINK-NOT:   __savegprlr
; SHRINK:       std 30,
; SHRINK:       blr
  %c = icmp eq i32 %a, 0
  br i1 %c, label %done, label %work
work:
  call void asm sideeffect "", "~{r30}"()
  call void @callee()
  br label %done
done:
  ret void
}
