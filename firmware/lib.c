#include "hw.h"
void *memset(void *d, int c, unsigned n) { char *p = d; while (n--) *p++ = (char)c; return d; }
void *memcpy(void *d, const void *s, unsigned n) { char *p = d; const char *q = s; while (n--) *p++ = *q++; return d; }
unsigned slen(const char *s) { unsigned n = 0; while (s[n]) n++; return n; }
