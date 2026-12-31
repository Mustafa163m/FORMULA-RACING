// The game's black box on iPhone. Everything lands in Documents/reports, which
// the player sees in the Files app under Formula 1:
//
//   reports/crash.txt    what was running when the app crashed or froze
//   reports/memory.txt   the memory in use, every two seconds
//
// The game writes its own flight.txt and the engine its engine.log next to
// them. Writing the file reports/share opens the share sheet with all of them.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <atomic>
#include <execinfo.h>
#include <fcntl.h>
#include <mach-o/dyld.h>
#include <mach/mach.h>
#include <os/proc.h>
#include <pthread.h>
#include <signal.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static char f1_crash_path[1024];
static int f1_memory = -1;
static pthread_t f1_main_thread;
static std::atomic<long> f1_beats{0};
static struct sigaction f1_before[32];
static const int f1_signals[] = { SIGSEGV, SIGBUS, SIGILL, SIGABRT, SIGFPE, SIGTRAP };

static unsigned long f1_used(void) {
	task_vm_info_data_t info;
	mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
	if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) {
		return 0;
	}
	return (unsigned long)(info.phys_footprint >> 20);
}

static void f1_stack(const char *title, int number, const void *address) {
	int fd = open(f1_crash_path, O_WRONLY | O_CREAT | O_APPEND, 0644);
	if (fd < 0) {
		return;
	}
	char line[256];
	time_t now = time(NULL);
	struct tm when;
	localtime_r(&now, &when);
	int length = snprintf(line, sizeof(line), "\n== %02d:%02d:%02d %s %d, address %p, memory %lu MB, slide %p\n",
			when.tm_hour, when.tm_min, when.tm_sec, title, number, address, f1_used(), (void *)_dyld_get_image_vmaddr_slide(0));
	write(fd, line, (size_t)length);
	void *frames[64];
	backtrace_symbols_fd(frames, backtrace(frames, 64), fd);
	close(fd);
}

static void f1_crashed(int number, siginfo_t *info, void *context) {
	f1_stack("CRASH signal", number, info ? info->si_addr : NULL);
	// hand back to whoever was there before, so the iPhone still makes its report
	sigaction(number, &f1_before[number], NULL);
}

static void f1_stalled(int number) {
	f1_stack("FROZEN, main thread is here, signal", number, NULL);
}

static void f1_exception(NSException *exception) {
	NSString *text = [NSString stringWithFormat:@"\n== EXCEPTION %@: %@\n%@\n", exception.name, exception.reason,
			[exception.callStackSymbols componentsJoinedByString:@"\n"]];
	int fd = open(f1_crash_path, O_WRONLY | O_CREAT | O_APPEND, 0644);
	if (fd >= 0) {
		write(fd, text.UTF8String, strlen(text.UTF8String));
		close(fd);
	}
}

static void f1_note(NSString *text) {
	if (f1_memory < 0) {
		return;
	}
	NSDateFormatter *clock = [NSDateFormatter new];
	clock.dateFormat = @"HH:mm:ss";
	NSString *line = [NSString stringWithFormat:@"%@ %@ | used %lu MB, still allowed %lu MB\n", [clock stringFromDate:NSDate.date], text,
			f1_used(), (unsigned long)(os_proc_available_memory() >> 20)];
	write(f1_memory, line.UTF8String, strlen(line.UTF8String));
}

static void f1_catch(void) {
	static char spare[65536];
	stack_t stack = {};
	stack.ss_sp = spare;
	stack.ss_size = sizeof(spare);
	sigaltstack(&stack, NULL);
	for (int number : f1_signals) {
		struct sigaction action = {};
		struct sigaction previous = {};
		action.sa_sigaction = f1_crashed;
		action.sa_flags = SA_SIGINFO | SA_ONSTACK;
		sigemptyset(&action.sa_mask);
		sigaction(number, &action, &previous);
		if (previous.sa_sigaction != f1_crashed) {
			f1_before[number] = previous;
		}
	}
	NSSetUncaughtExceptionHandler(f1_exception);
}

@interface F1BlackBox : NSObject
@end

@implementation F1BlackBox

+ (NSString *)reports {
	NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
	return [documents stringByAppendingPathComponent:@"reports"];
}

+ (void)load {
	@autoreleasepool {
		NSString *folder = [self reports];
		NSFileManager *files = NSFileManager.defaultManager;
		[files createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
		NSString *crash = [folder stringByAppendingPathComponent:@"crash.txt"];
		strlcpy(f1_crash_path, crash.fileSystemRepresentation, sizeof(f1_crash_path));
		struct stat size;
		if (stat(f1_crash_path, &size) == 0 && size.st_size > 300000) {
			unlink(f1_crash_path);
		}
		NSString *memory = [folder stringByAppendingPathComponent:@"memory.txt"];
		NSString *before = [folder stringByAppendingPathComponent:@"memory_before.txt"];
		[files removeItemAtPath:before error:nil];
		[files moveItemAtPath:memory toPath:before error:nil];
		f1_memory = open(memory.fileSystemRepresentation, O_WRONLY | O_CREAT | O_APPEND, 0644);
		[files removeItemAtPath:[folder stringByAppendingPathComponent:@"share"] error:nil];
		f1_main_thread = pthread_self();
		f1_note(@"started");
		f1_catch();
		signal(SIGUSR2, f1_stalled);

		NSNotificationCenter *centre = NSNotificationCenter.defaultCenter;
		for (NSString *name in @[ UIApplicationDidReceiveMemoryWarningNotification, UIApplicationWillResignActiveNotification,
				 UIApplicationDidBecomeActiveNotification, UIApplicationDidEnterBackgroundNotification, UIApplicationWillTerminateNotification ]) {
			[centre addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) {
				f1_note(note.name);
			}];
		}

		dispatch_async(dispatch_get_main_queue(), ^{
			// the engine may have set its own handlers while starting
			f1_catch();
			[NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
				f1_beats++;
				NSString *wanted = [[F1BlackBox reports] stringByAppendingPathComponent:@"share"];
				if ([NSFileManager.defaultManager fileExistsAtPath:wanted]) {
					[NSFileManager.defaultManager removeItemAtPath:wanted error:nil];
					[F1BlackBox share];
				}
			}];
		});

		static dispatch_source_t watch;
		watch = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_queue_create("formula.blackbox", DISPATCH_QUEUE_SERIAL));
		dispatch_source_set_timer(watch, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), 2 * NSEC_PER_SEC, NSEC_PER_SEC / 4);
		dispatch_source_set_event_handler(watch, ^{
			static long seen = -1;
			static int silent = 0;
			long now = f1_beats.load();
			silent = now == seen ? silent + 2 : 0;
			seen = now;
			f1_note(silent ? [NSString stringWithFormat:@"main thread silent %d s", silent] : @"running");
			// ask the frozen thread to write down where it is
			if (silent == 8 || silent == 30) {
				pthread_kill(f1_main_thread, SIGUSR2);
			}
		});
		dispatch_resume(watch);
	}
}

+ (void)share {
	NSString *folder = [self reports];
	NSMutableArray *items = [NSMutableArray array];
	for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]) {
		[items addObject:[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:name]]];
	}
	UIViewController *top = nil;
	for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
		if (![scene isKindOfClass:UIWindowScene.class]) {
			continue;
		}
		for (UIWindow *window in ((UIWindowScene *)scene).windows) {
			if (window.rootViewController && (!top || window.isKeyWindow)) {
				top = window.rootViewController;
			}
		}
	}
	if (!top) {
		id delegate = UIApplication.sharedApplication.delegate;
		if ([delegate respondsToSelector:@selector(window)]) {
			top = [delegate window].rootViewController;
		}
	}
	while (top.presentedViewController) {
		top = top.presentedViewController;
	}
	if (!top || items.count == 0) {
		return;
	}
	UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
	sheet.popoverPresentationController.sourceView = top.view;
	[top presentViewController:sheet animated:YES completion:nil];
}

@end
