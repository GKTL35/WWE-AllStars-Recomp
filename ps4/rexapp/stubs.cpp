// Stand-ins for pieces the PS4 libc lacks; weak, so a real definition wins.
#include <errno.h>
#include <pthread.h>

extern "C" {
__attribute__((weak)) int pthread_mutexattr_setrobust(pthread_mutexattr_t*, int) { return ENOSYS; }
__attribute__((weak)) int pthread_mutex_consistent(pthread_mutex_t*) { return 0; }
}
