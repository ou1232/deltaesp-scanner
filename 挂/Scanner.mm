#import "Scanner.h"
#import <sys/sysctl.h>
#import <string.h>
#import <mach/mach.h>
#import <mach/vm_map.h>

#ifndef PROC_PIDPATHINFO_MAXSIZE
#define PROC_PIDPATHINFO_MAXSIZE 1024
#endif

@implementation ScanHit
@end

@implementation Scanner

+ (int)findGamePID {
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    size_t size = 0;
    if (sysctl(mib, 4, NULL, &size, NULL, 0) < 0) return -1;
    if (size == 0) return -1;
    struct kinfo_proc *procs = (struct kinfo_proc *)malloc(size);
    if (!procs) return -1;
    if (sysctl(mib, 4, procs, &size, NULL, 0) < 0) { free(procs); return -1; }
    int count = (int)(size / sizeof(struct kinfo_proc));
    int found = -1;
    for (int i = 0; i < count; i++) {
        const char *comm = procs[i].kp_proc.p_comm;
        if (strstr(comm, "dfm") || strstr(comm, "tmgp") || strstr(comm, "Delta")) {
            found = procs[i].kp_proc.p_pid;
            break;
        }
    }
    free(procs);
    return found;
}

+ (NSString *)procName:(int)pid {
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, pid};
    struct kinfo_proc info;
    size_t size = sizeof(info);
    memset(&info, 0, sizeof(info));
    if (sysctl(mib, 4, &info, &size, NULL, 0) == 0) {
        return [NSString stringWithUTF8String:info.kp_proc.p_comm];
    }
    return nil;
}

+ (task_t)attach:(int)pid {
    task_t task = MACH_PORT_NULL;
    kern_return_t kr = task_for_pid(mach_task_self(), pid, &task);
    return (kr == KERN_SUCCESS) ? task : MACH_PORT_NULL;
}

+ (BOOL)readMem:(task_t)task addr:(uint64_t)addr buf:(void *)buf size:(size_t)size {
    if (task == MACH_PORT_NULL || addr == 0 || buf == NULL || size == 0) return NO;
    vm_size_t out = 0;
    kern_return_t kr = vm_read_overwrite(task, (vm_address_t)addr, (vm_size_t)size,
                                         (vm_address_t)buf, &out);
    return (kr == KERN_SUCCESS && out == size);
}

+ (BOOL)eachRegion:(task_t)task cb:(void (^)(uint64_t addr, uint64_t size, vm_prot_t prot))cb stop:(BOOL *)stop {
    vm_address_t addr = 0;
    vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object_name = MACH_PORT_NULL;
    while (1) {
        count = VM_REGION_BASIC_INFO_COUNT_64;
        object_name = MACH_PORT_NULL;
        kern_return_t kr = vm_region_64(task, &addr, &size,
                                        VM_REGION_BASIC_INFO_64,
                                        (vm_region_info_t)&info, &count, &object_name);
        if (object_name != MACH_PORT_NULL) mach_port_deallocate(mach_task_self(), object_name);
        if (kr != KERN_SUCCESS) break;
        if (cb) cb((uint64_t)addr, (uint64_t)size, info.protection);
        if (stop && *stop) break;
        vm_address_t next = addr + size;
        if (next <= addr) break;
        addr = next;
    }
    return YES;
}

+ (uint64_t)mainBase:(int)pid {
    task_t task = [Scanner attach:pid];
    if (task == MACH_PORT_NULL) return 0;
    __block uint64_t hit = 0;
    __block BOOL stop = NO;
    [Scanner eachRegion:task cb:^(uint64_t addr, uint64_t size, vm_prot_t prot) {
        uint32_t magic = 0;
        if ([Scanner readMem:task addr:addr buf:&magic size:4] && magic == 0xfeedfacf) {
            hit = addr;
            stop = YES;
        }
    } stop:&stop];
    mach_port_deallocate(mach_task_self(), task);
    return hit;
}

+ (NSArray<ScanHit *> *)searchFloat:(task_t)task value:(double)target width:(int)width intMode:(BOOL)intMode max:(int)max {
    NSMutableArray<ScanHit *> *out = [NSMutableArray array];
    const int capacity = max;
    __block BOOL stop = NO;
    [Scanner eachRegion:task cb:^(uint64_t addr, uint64_t size, vm_prot_t prot) {
        if (!(prot & VM_PROT_READ) || !(prot & VM_PROT_WRITE)) return;
        uint8_t chunk[16384];
        uint64_t end = addr + size;
        for (uint64_t cur = addr; cur < end; cur += sizeof(chunk)) {
            size_t len = (size_t)((end - cur < sizeof(chunk)) ? (end - cur) : sizeof(chunk));
            if (![Scanner readMem:task addr:cur buf:chunk size:len]) break;
            for (size_t i = 0; i + (size_t)width <= len; i += (size_t)width) {
                BOOL ok = NO;
                double v = 0;
                if (width == 4) {
                    if (intMode) {
                        int32_t x; memcpy(&x, chunk + i, 4); v = (double)x; ok = (v == target);
                    } else {
                        float x; memcpy(&x, chunk + i, 4); v = (double)x; ok = (v == target);
                    }
                } else {
                    int16_t x; memcpy(&x, chunk + i, 2); v = (double)x; ok = (v == target);
                }
                if (ok) {
                    ScanHit *h2 = [ScanHit new];
                    h2.addr = cur + i;
                    h2.value = v;
                    h2.width = width;
                    [out addObject:h2];
                    if ((int)out.count >= capacity) { stop = YES; return; }
                }
            }
            if (stop) return;
        }
    } stop:&stop];
    return out;
}

+ (NSArray<ScanHit *> *)filterFloat:(task_t)task hits:(NSArray<ScanHit *> *)list value:(double)target {
    NSMutableArray<ScanHit *> *out = [NSMutableArray array];
    for (ScanHit *h2 in list) {
        uint8_t buf[4] = {0};
        if (![Scanner readMem:task addr:h2.addr buf:buf size:(size_t)h2.width]) continue;
        if (h2.width == 4) {
            int32_t xi; memcpy(&xi, buf, 4);
            float xf; memcpy(&xf, buf, 4);
            if ((double)xi == target || (double)xf == target) [out addObject:h2];
        } else {
            int16_t x; memcpy(&x, buf, 2);
            if ((double)x == target) [out addObject:h2];
        }
    }
    return out;
}

@end
