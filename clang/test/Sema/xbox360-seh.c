// RUN: %clang_cc1 -triple powerpc64-unknown-xbox360-ilp32 -fms-extensions \
// RUN:   -fsyntax-only -verify %s

// The Xbox 360 target supports __try with __except but not yet __finally.

void call(void);

void except(void) {
  __try {
    call();
  } __except (1) {
  }
}

void finally(void) {
  __try {
    call();
  } __finally { // expected-error {{SEH '__finally' is not supported on this target}}
  }
}
