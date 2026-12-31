/* Prints the value of every exported data symbol named in a list, from a given image.  usage: constprobe IMAGE LIST */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <mach-o/getsect.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
static int readable(const void *p, void *out, size_t n) {
    mach_vm_size_t got = 0;
    return mach_vm_read_overwrite(mach_task_self(), (mach_vm_address_t)p, n, (mach_vm_address_t)out, &got) == KERN_SUCCESS && got == n;
}
static int executable(const void *p) { /* a function: inside __TEXT,__text of its image */
    Dl_info d; unsigned long n = 0;
    if (!dladdr(p, &d)) return 0;
    const uint8_t *t = getsectiondata((const struct mach_header_64 *)d.dli_fbase, "__TEXT", "__text", &n);
    return t && (const uint8_t *)p >= t && (const uint8_t *)p < t + n;
}
static Class *classes; static unsigned nclasses;
static int isObject(uint64_t v) {
    uint64_t isa;
    if (v < 4096 || (v & 7) || !readable((void *)v, &isa, 8)) return 0;
    for (unsigned i = 0; i < nclasses; i++) if ((uint64_t)(__bridge void *)classes[i] == (isa & 0x00007ffffffffff8ULL)) return 1;
    return 0;
}
int main(int argc, char **argv) {
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        void *h = dlopen(argv[1], RTLD_NOW);
        if (!h) { fprintf(stderr, "%s\n", dlerror()); return 1; }
        classes = objc_copyClassList(&nclasses);
        NSString *list = [NSString stringWithContentsOfFile:@(argv[2]) encoding:NSUTF8StringEncoding error:NULL];
        for (NSString *line in [list componentsSeparatedByString:@"\n"]) {
            if (![line hasPrefix:@"_"] || [line hasPrefix:@"_OBJC_"]) continue;
            const char *name = line.UTF8String + 1;
            void *p = dlsym(h, name);
            if (!p) { printf("%s\tmissing\n", name); continue; }
            if (executable(p)) continue;
            uint64_t v = *(uint64_t *)p;
            if (v && isObject(v)) {
                id o = (__bridge id)(void *)v;
                NSString *d = [o isKindOfClass:[NSString class]] ? o : [o description];
                printf("%s\t%s\t%s\n", name, [o isKindOfClass:[NSString class]] ? "str" : "obj", [d stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"].UTF8String);
            } else {
                double g; memcpy(&g, &v, 8);
                printf("%s\tnum\t%llu\t%.17g\n", name, v, g);
            }
        }
    }
    return 0;
}
