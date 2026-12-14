; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s
; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -verify-machineinstrs \
; RUN:   -function-sections -filetype=obj < %s -o %t.o
; RUN: llvm-readelf -S -r %t.o | FileCheck %s --check-prefix=SECTIONS
; RUN: llvm-objdump -s -j .pdata %t.o | FileCheck %s --check-prefix=WORDS
; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -enable-shrink-wrap=true \
; RUN:   < %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=SHRINK

; Each function gets an entry of the Xbox 360 function table (RUNTIME_FUNCTION)
; in a .pdata section that goes with the function's section: the function's
; address, then the function type 1 (no language handler) in bits 31-30, the
; function length in bits 29-8 and the prologue length in bits 7-0, lengths in
; instructions. The prologue ends with the last frame setup instruction.

declare void @callee(i32)

; A function without a prologue has the prologue length 0.
define i32 @leaf(i32 %a) {
; CHECK-LABEL: leaf:
; CHECK:         addi 3, 3, 1
; CHECK-NEXT:    blr
; CHECK-NEXT:  .Lfunc_end0:
; CHECK:         .section .pdata,"ao",@progbits,.text
; CHECK-NEXT:    .p2align 2, 0x0
; CHECK-NEXT:    .long leaf
; CHECK-NEXT:    .long 1073741824|(((.Lfunc_end0-leaf)>>2)<<8)
; CHECK-NEXT:    .text
  %b = add i32 %a, 1
  ret i32 %b
}

; The prologue includes the register saves after the stack update.
define void @saves(i32 %a) {
; CHECK-LABEL: saves:
; CHECK:         mflr 0
; CHECK-NEXT:    stw 0, -8(1)
; CHECK-NEXT:    stwu 1, -112(1)
; CHECK:         std 30, 88(1)
; CHECK-NEXT:  .Lprolog_end0:
; CHECK:       .Lfunc_end1:
; CHECK:         .section .pdata,"ao",@progbits,.text
; CHECK-NEXT:    .p2align 2, 0x0
; CHECK-NEXT:    .long saves
; CHECK-NEXT:    .long (1073741824|(((.Lfunc_end1-saves)>>2)<<8))|((.Lprolog_end0-saves)>>2)
  call void asm sideeffect "", "~{r30}"()
  call void @callee(i32 %a)
  ret void
}

; Shrink wrapping is off: the prologue runs before the early return.
define void @early_return(i32 %a) {
; CHECK-LABEL: early_return:
; CHECK:         mflr 0
; CHECK-NEXT:    stw 0, -8(1)
; CHECK-NEXT:    stwu 1, -
; CHECK:       .Lprolog_end1:
; CHECK:         beq
  %c = icmp eq i32 %a, 0
  br i1 %c, label %done, label %work
work:
  call void asm sideeffect "", "~{r30}"()
  call void @callee(i32 %a)
  br label %done
done:
  ret void
}

; The prologue of a function optimized for size includes the call of the
; register save routine.
define void @millicode(i32 %a) optsize "target-features"="+xbox360-millicode" {
; CHECK-LABEL: millicode:
; CHECK:         mflr 12
; CHECK-NEXT:    bl __savegprlr_29
; CHECK-NEXT:    stwu 1, -
; CHECK-NEXT:  .Lprolog_end2:
  call void asm sideeffect "", "~{r29}"()
  call void @callee(i32 %a)
  ret void
}

; The entry of a function in a group goes into the group.
$grouped = comdat any
define linkonce_odr void @grouped(i32 %a) comdat {
; CHECK-LABEL: grouped:
; CHECK:         .section .pdata,"aoG",@progbits,.text.grouped,grouped,comdat
  call void @callee(i32 %a)
  ret void
}

; The scheduler keeps the function body out of the prologue, so its length
; does not grow with the body.
define void @scheduled(ptr %p) {
; CHECK-LABEL: scheduled:
; CHECK:         stwu 1, -96(1)
; CHECK-COUNT-8: std {{[0-9]+}}, {{[0-9]+}}(1)
; CHECK-NEXT:  .Lprolog_end4:
; CHECK-NEXT:    ld 4, 0(3)
  %q = getelementptr i64, ptr %p, i32 1
  %a = load i64, ptr %p
  %b = load i64, ptr %q
  %c = mul i64 %a, %b
  %d = add i64 %c, %a
  call void asm sideeffect "", "r,~{r24},~{r25},~{r26},~{r27},~{r28},~{r29},~{r30},~{r31}"(i64 %d)
  ret void
}

; SECTIONS:      [ 3] .text.leaf
; SECTIONS-NEXT: [ 4] .pdata PROGBITS {{.*}} AL 3 0 4
; SECTIONS:      [[#GROUPED:]]] .text.grouped
; SECTIONS-NEXT: .rela.text.grouped
; SECTIONS-NEXT: .pdata PROGBITS {{.*}} ALG [[#GROUPED]] 0 4
; SECTIONS:      Relocation section '.rela.pdata'
; SECTIONS-NEXT: Offset
; SECTIONS-NEXT: 00000000 {{.*}} R_PPC_ADDR32 {{.*}} leaf + 0

; leaf: 2 instructions, no prologue. saves: 10 instructions, 4 of prologue.
; early_return: 12 instructions, 4 of prologue. millicode: 6 instructions, 3
; of prologue. grouped: 8 instructions, 3 of prologue. scheduled: 23
; instructions, 9 of prologue.
; WORDS:      Contents of section .pdata:
; WORDS-NEXT: 0000 00000000 40000200
; WORDS:      Contents of section .pdata:
; WORDS-NEXT: 0000 00000000 40000a04
; WORDS:      Contents of section .pdata:
; WORDS-NEXT: 0000 00000000 40000c04
; WORDS:      Contents of section .pdata:
; WORDS-NEXT: 0000 00000000 40000603
; WORDS:      Contents of section .pdata:
; WORDS-NEXT: 0000 00000000 40000803
; WORDS:      Contents of section .pdata:
; WORDS-NEXT: 0000 00000000 40001709

; A forced shrink-wrapped prologue outside the entry block gets no entry.
@g = global i32 0
define void @shrink_wrapped(i32 %a) {
; SHRINK: warning: {{.*}} in function shrink_wrapped {{.*}}: the Xbox 360 function table cannot describe a prologue outside the entry block; the function gets no entry
; SHRINK-NOT: warning
  %c = icmp eq i32 %a, 0
  br i1 %c, label %done, label %work
work:
  call void @callee(i32 %a)
  br label %done
done:
  store volatile i32 0, ptr @g
  ret void
}
