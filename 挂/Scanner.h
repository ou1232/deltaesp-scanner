#import <Foundation/Foundation.h>
#import <mach/mach.h>

@interface ScanHit : NSObject
@property (nonatomic, assign) uint64_t addr;
@property (nonatomic, assign) double value;
@property (nonatomic, assign) int width; // 4=float/int32, 2=int16
@end

@interface Scanner : NSObject
+ (int)findGamePID;
+ (NSString *)procName:(int)pid;
+ (task_t)attach:(int)pid;
+ (BOOL)readMem:(task_t)task addr:(uint64_t)addr buf:(void *)buf size:(size_t)size;
+ (uint64_t)mainBase:(int)pid;
// width: 4 = float32 或 int32（mode 区分），2 = int16
+ (NSArray<ScanHit *> *)searchFloat:(task_t)task value:(double)target width:(int)width intMode:(BOOL)intMode max:(int)max;
+ (NSArray<ScanHit *> *)filterFloat:(task_t)task hits:(NSArray<ScanHit *> *)list value:(double)target;
@end
