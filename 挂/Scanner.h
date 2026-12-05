#import <Foundation/Foundation.h>
#import <mach/mach.h>

@interface ScanHit : NSObject
@property (nonatomic, assign) uint64_t addr;
@property (nonatomic, assign) float value;
@end

@interface Scanner : NSObject
+ (int)findGamePID;
+ (NSString *)procName:(int)pid;
+ (task_t)attach:(int)pid;
+ (BOOL)readMem:(task_t)task addr:(uint64_t)addr buf:(void *)buf size:(size_t)size;
+ (uint64_t)mainBase:(int)pid;
+ (NSArray<ScanHit *> *)searchFloat:(task_t)task value:(float)target max:(int)max;
+ (NSArray<ScanHit *> *)filterFloat:(task_t)task addrs:(NSArray<ScanHit *> *)list value:(float)target;
@end
