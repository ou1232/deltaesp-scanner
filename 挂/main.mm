#import <UIKit/UIKit.h>
#import "Scanner.h"

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@interface ScanViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UITextField *inputField;
@property (nonatomic, strong) UIButton *scanButton;
@property (nonatomic, strong) UIButton *filterButton;
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) NSMutableArray<ScanHit *> *hits;
@property (nonatomic, assign) int pid;
@property (nonatomic, assign) task_t task;
@property (nonatomic, assign) uint64_t base;
@property (nonatomic, strong) UISegmentedControl *typeSeg;
@end

@implementation ScanViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DeltaScanner";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.hits = [NSMutableArray array];

    CGFloat w = self.view.bounds.size.width;

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 100, w - 32, 66)];
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.statusLabel.textColor = [UIColor labelColor];
    self.statusLabel.text = @"初始化...";
    [self.view addSubview:self.statusLabel];

    self.inputField = [[UITextField alloc] initWithFrame:CGRectMake(16, 176, 130, 40)];
    self.inputField.borderStyle = UITextBorderStyleRoundedRect;
    self.inputField.placeholder = @"数值";
    self.inputField.keyboardType = UIKeyboardTypeDecimalPad;
    self.inputField.text = @"100";
    [self.view addSubview:self.inputField];

    self.scanButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.scanButton.frame = CGRectMake(156, 176, 100, 40);
    [self.scanButton setTitle:@"首次扫描" forState:UIControlStateNormal];
    self.scanButton.titleLabel.font = [UIFont systemFontOfSize:14];
    [self.scanButton addTarget:self action:@selector(onScan) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.scanButton];

    self.filterButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.filterButton.frame = CGRectMake(264, 176, 100, 40);
    [self.filterButton setTitle:@"再次过滤" forState:UIControlStateNormal];
    self.filterButton.titleLabel.font = [UIFont systemFontOfSize:14];
    [self.filterButton addTarget:self action:@selector(onFilter) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.filterButton];

    self.typeSeg = [[UISegmentedControl alloc] initWithItems:@[@"浮点", @"整数32", @"整数16"]];
    self.typeSeg.frame = CGRectMake(16, 224, w - 32, 32);
    self.typeSeg.selectedSegmentIndex = 0;
    [self.view addSubview:self.typeSeg];

    CGFloat top = 264;
    self.table = [[UITableView alloc] initWithFrame:CGRectMake(0, top, w, self.view.bounds.size.height - top) style:UITableViewStylePlain];
    self.table.dataSource = self;
    self.table.delegate = self;
    [self.view addSubview:self.table];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf refreshTarget];
    });
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
}

- (void)refreshTarget {
    self.pid = [Scanner findGamePID];
    if (self.pid <= 0) {
        self.statusLabel.text = @"没找到三角洲进程\n确认游戏已在后台运行";
        return;
    }
    NSString *name = [Scanner procName:self.pid];
    self.task = [Scanner attach:self.pid];
    if (self.task == MACH_PORT_NULL) {
        self.statusLabel.text = [NSString stringWithFormat:@"找到 pid=%d\n但 task_for_pid 失败\n可能游戏有反调试", self.pid];
        return;
    }
    self.base = [Scanner mainBase:self.pid];
    self.statusLabel.text = [NSString stringWithFormat:@"pid=%d task=0x%x\nbase=0x%llx\n%@", self.pid, (unsigned)self.task, self.base, name ?: @""];
}

- (void)onScan {
    if (self.task == MACH_PORT_NULL) {
        [self refreshTarget];
        if (self.task == MACH_PORT_NULL) return;
    }
    double target = [self.inputField.text doubleValue];
    int width = (self.typeSeg.selectedSegmentIndex == 2) ? 2 : 4;
    BOOL intMode = (self.typeSeg.selectedSegmentIndex != 0);
    self.statusLabel.text = @"扫描中...";
    __weak typeof(self) weakSelf = self;
    task_t t = self.task;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<ScanHit *> *r = [Scanner searchFloat:t value:target width:width intMode:intMode max:300];
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.hits setArray:r];
            [weakSelf.table reloadData];
            weakSelf.statusLabel.text = [NSString stringWithFormat:@"扫到 %lu 个地址（值=%.2f）", (unsigned long)r.count, target];
        });
    });
}

- (void)onFilter {
    if (self.task == MACH_PORT_NULL) return;
    if (self.hits.count == 0) {
        self.statusLabel.text = @"先做一次首次扫描";
        return;
    }
    double target = [self.inputField.text doubleValue];
    __weak typeof(self) weakSelf = self;
    task_t t = self.task;
    NSArray<ScanHit *> *prev = [self.hits copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<ScanHit *> *r = [Scanner filterFloat:t hits:prev value:target];
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.hits setArray:r];
            [weakSelf.table reloadData];
            weakSelf.statusLabel.text = [NSString stringWithFormat:@"剩 %lu 个（值=%.2f）", (unsigned long)r.count, target];
        });
    });
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.hits.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"cell"];
    }
    ScanHit *h = self.hits[indexPath.row];
    cell.textLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    cell.textLabel.text = [NSString stringWithFormat:@"0x%llx  = %.2f", h.addr, h.value];
    return cell;
}

@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    ScanViewController *vc = [ScanViewController new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
    return YES;
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
