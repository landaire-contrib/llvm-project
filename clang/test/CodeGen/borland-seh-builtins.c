// RUN: %clang_cc1 -triple x86_64-windows-gnu -fborland-extensions -emit-llvm \
// RUN:   -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple x86_64-windows-gnu -fborland-extensions -E %s \
// RUN:   | FileCheck %s --check-prefix=BORLAND
// RUN: %clang_cc1 -triple x86_64-windows-gnu -fms-extensions -E %s \
// RUN:   | FileCheck %s --check-prefix=MS
// RUN: %clang_cc1 -triple x86_64-windows-gnu -E %s \
// RUN:   | FileCheck %s --check-prefix=NONE

// Borland extensions provide __try and __except, and with them the intrinsics
// of structured exception handling, without the other Microsoft builtins.

#if __has_builtin(__exception_code) && __has_builtin(_exception_code) && \
    __has_builtin(__exception_info) && __has_builtin(_exception_info) && \
    __has_builtin(__abnormal_termination) && __has_builtin(_abnormal_termination)
int seh_intrinsics;
#endif
#if __has_builtin(_rotl)
int ms_builtins;
#endif
// BORLAND: int seh_intrinsics;
// BORLAND-NOT: ms_builtins
// MS: int seh_intrinsics;
// MS: int ms_builtins;
// NONE-NOT: seh_intrinsics
// NONE-NOT: ms_builtins


struct record { unsigned long code; };
struct pointers { struct record *record; void *context; };

int handle(struct pointers *);
int call(void);

// CHECK-LABEL: define{{.*}} i32 @guarded(
// CHECK-SAME:  personality ptr @__C_specific_handler
// CHECK:         catchpad within %{{.*}} [ptr @__filt_guarded]
// CHECK:         call i32 @llvm.eh.exceptioncode(
// CHECK-LABEL: define internal{{.*}} i32 @__filt_guarded(ptr noundef %exception_pointers, ptr noundef %frame_pointer)
// CHECK:         call i32 @handle(ptr noundef %exception_pointers)
int guarded(void) {
  __try {
    return call();
  } __except (handle((struct pointers *)_exception_info())) {
    return _exception_code();
  }
}
