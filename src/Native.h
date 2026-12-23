#include <stdint.h>
typedef struct { int pid; uint64_t birth, cpu, bytes; } Reading;
typedef struct { uint64_t ticks, used, swap; uint32_t busy, idle; int pressure, valid; } Machine;
int collect(Reading *, int);
Machine state(void);
int identify(int, uint64_t, char *, int, char *, int);
