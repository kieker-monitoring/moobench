#include <time.h>

struct timespec res;

long long monitored_method(long method_time, long rec_depth) {
    if (rec_depth > 1) {
        return monitored_method(method_time, rec_depth-1);
    } else {
        // No helper function, since this file is compiled with
        // -finstrument-functions and a helper would be monitored as well.
        clock_gettime(CLOCK_REALTIME,&res);
        long long exit_time = (long long) res.tv_sec * 1000000000LL + res.tv_nsec + method_time;
        long long current_time = 0;
        while (current_time <= exit_time) {
            clock_gettime(CLOCK_REALTIME,&res);
            current_time = res.tv_sec * 1000000000LL + res.tv_nsec;
        }
        return current_time;
    }
}
