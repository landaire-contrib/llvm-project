// REQUIRES: powerpc-registered-target
// RUN: %clang_cc1 -triple powerpc64-unknown-xbox360-ilp32 -fms-extensions \
// RUN:   -emit-llvm -o - %s | FileCheck %s

// Structured exception handling on the Xbox 360 uses the scope tables of
// __C_specific_handler. Its runtime calls a filter through
// __C_ExecuteExceptionFilter with EXCEPTION_POINTERS, the filter's own address
// and the establisher frame, and calls the filter of every scope that holds
// the faulting address, so EXCEPTION_EXECUTE_HANDLER gets a filter function too.

typedef struct {
  struct { unsigned long Code; } *ExceptionRecord;
  void *ContextRecord;
} EXCEPTION_POINTERS;

long call(long);

// CHECK-LABEL: define{{.*}} i32 @execute_handler(
// CHECK-SAME:  personality ptr @__C_specific_handler
// CHECK:         invoke i32 @call(
// CHECK:         catchpad within %{{.*}} [ptr @__filt_execute_handler]
// CHECK:         call i32 @llvm.eh.exceptioncode(
long execute_handler(long x) {
  __try {
    return call(x);
  } __except (1) {
    return _exception_code();
  }
}

// CHECK-LABEL: define internal i32 @__filt_execute_handler(
// CHECK-SAME:  ptr noundef %exception_pointers, ptr noundef %helper, ptr noundef %frame_pointer)
// CHECK:         ret i32 1

int matches(EXCEPTION_POINTERS *, long);

// A filter reads the parent's locals at their offsets from the establisher
// frame, its third parameter.
// CHECK-LABEL: define{{.*}} i32 @filter_with_local(
// CHECK:         call void (...) @llvm.localescape(ptr %[[LOCAL:.*]])
long filter_with_local(long x) {
  long expected = x;
  __try {
    call(x);
  } __except (matches(_exception_info(), expected)) {
    return -1;
  }
  return 0;
}

// CHECK-LABEL: define internal i32 @__filt_filter_with_local(
// CHECK-SAME:  ptr noundef %exception_pointers, ptr noundef %helper, ptr noundef %frame_pointer)
// CHECK:         %[[FP:.*]] = call ptr @llvm.eh.recoverfp(ptr @filter_with_local, ptr %frame_pointer)
// CHECK:         call ptr @llvm.localrecover(ptr @filter_with_local, ptr %[[FP]], i32 0)
