// The player's own songs on iPhone.
//
// Godot on iOS has no file picker and cannot read the iPhone's usual song
// format (m4a/AAC). This small piece sits beside the engine and talks to the
// game through files in the app's Documents folder, so it needs no engine
// headers:
//
//   music_bridge/ready    written here at launch: the picker exists
//   music_bridge/pick     written by the game: show the system file picker
//   music_bridge/convert  written by the game: turn songs in Music/ into WAV
//   music_bridge/done     written here when songs have been added or converted

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface F1MusicBridge : NSObject <UIDocumentPickerDelegate>
@end

@implementation F1MusicBridge {
	dispatch_queue_t _work;
}

static F1MusicBridge *shared = nil;

+ (NSString *)documents {
	return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
}

+ (NSString *)path:(NSString *)name {
	return [[self documents] stringByAppendingPathComponent:name];
}

+ (void)load {
	@autoreleasepool {
		NSFileManager *files = NSFileManager.defaultManager;
		[files createDirectoryAtPath:[self path:@"music_bridge"] withIntermediateDirectories:YES attributes:nil error:nil];
		[files createDirectoryAtPath:[self path:@"Music"] withIntermediateDirectories:YES attributes:nil error:nil];
		for (NSString *stale in @[ @"pick", @"done" ]) {
			[files removeItemAtPath:[self path:[@"music_bridge/" stringByAppendingString:stale]] error:nil];
		}
		[@"1" writeToFile:[self path:@"music_bridge/ready"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
		shared = [F1MusicBridge new];
		dispatch_async(dispatch_get_main_queue(), ^{
			[NSTimer scheduledTimerWithTimeInterval:0.4 target:shared selector:@selector(look) userInfo:nil repeats:YES];
		});
	}
}

- (instancetype)init {
	if ((self = [super init])) {
		_work = dispatch_queue_create("formula.music", DISPATCH_QUEUE_SERIAL);
	}
	return self;
}

- (BOOL)take:(NSString *)request {
	NSString *path = [F1MusicBridge path:[@"music_bridge/" stringByAppendingString:request]];
	if (![NSFileManager.defaultManager fileExistsAtPath:path]) {
		return NO;
	}
	[NSFileManager.defaultManager removeItemAtPath:path error:nil];
	return YES;
}

- (void)look {
	if ([self take:@"pick"]) {
		[self showPicker];
	}
	if ([self take:@"convert"]) {
		dispatch_async(_work, ^{
			[self convertFolders];
		});
	}
}

- (UIViewController *)front {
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
	return top;
}

- (void)showPicker {
	UIDocumentPickerViewController *picker =
			[[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[ UTTypeAudio ] asCopy:YES];
	picker.allowsMultipleSelection = YES;
	picker.delegate = self;
	[[self front] presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
	dispatch_async(_work, ^{
		int added = 0;
		int failed = 0;
		for (NSURL *url in urls) {
			BOOL scoped = [url startAccessingSecurityScopedResource];
			if ([self bring:url]) {
				added++;
			} else {
				failed++;
			}
			if (scoped) {
				[url stopAccessingSecurityScopedResource];
			}
		}
		[self report:added failed:failed];
	});
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
	[self report:0 failed:0];
}

- (void)report:(int)added failed:(int)failed {
	NSString *text = [NSString stringWithFormat:@"%d %d", added, failed];
	[text writeToFile:[F1MusicBridge path:@"music_bridge/done"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

// One song into the Music folder, in a form the game can play.
- (BOOL)bring:(NSURL *)source {
	NSFileManager *files = NSFileManager.defaultManager;
	NSString *folder = [F1MusicBridge path:@"Music"];
	NSString *name = source.lastPathComponent;
	NSString *kind = name.pathExtension.lowercaseString;
	if ([kind isEqualToString:@"mp3"] || [kind isEqualToString:@"ogg"]) {
		NSString *target = [folder stringByAppendingPathComponent:name];
		[files removeItemAtPath:target error:nil];
		return [files copyItemAtPath:source.path toPath:target error:nil];
	}
	NSString *target = [folder stringByAppendingPathComponent:[name.stringByDeletingPathExtension stringByAppendingPathExtension:@"wav"]];
	return [self convert:source to:target];
}

// Anything the iPhone can decode becomes plain 16-bit WAV.
- (BOOL)convert:(NSURL *)source to:(NSString *)target {
	NSError *error = nil;
	AVAudioFile *input = [[AVAudioFile alloc] initForReading:source commonFormat:AVAudioPCMFormatInt16 interleaved:YES error:&error];
	if (!input) {
		return NO;
	}
	AVAudioFormat *format = input.processingFormat;
	uint32_t channels = format.channelCount;
	if (channels < 1 || channels > 2) {
		return NO;
	}
	NSString *partial = [NSTemporaryDirectory() stringByAppendingPathComponent:@"song.partial"];
	[NSFileManager.defaultManager createFileAtPath:partial contents:[NSMutableData dataWithLength:44] attributes:nil];
	NSFileHandle *out = [NSFileHandle fileHandleForWritingAtPath:partial];
	[out seekToEndOfFile];
	uint32_t bytes = 0;
	AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:32768];
	while (input.framePosition < input.length) {
		@autoreleasepool {
			if (![input readIntoBuffer:buffer error:&error] || buffer.frameLength == 0) {
				break;
			}
			uint32_t size = buffer.frameLength * channels * 2;
			// about twenty minutes of stereo is as much as the game will hold
			if (bytes + size > 220u * 1024u * 1024u) {
				break;
			}
			[out writeData:[NSData dataWithBytes:buffer.int16ChannelData[0] length:size]];
			bytes += size;
		}
	}
	uint8_t head[44];
	uint32_t rate = (uint32_t)format.sampleRate;
	uint32_t total = bytes + 36, sixteen = 16, second = rate * channels * 2;
	uint16_t pcm = 1, count = (uint16_t)channels, block = (uint16_t)(channels * 2), depth = 16;
	memcpy(head, "RIFF", 4);
	memcpy(head + 4, &total, 4);
	memcpy(head + 8, "WAVEfmt ", 8);
	memcpy(head + 16, &sixteen, 4);
	memcpy(head + 20, &pcm, 2);
	memcpy(head + 22, &count, 2);
	memcpy(head + 24, &rate, 4);
	memcpy(head + 28, &second, 4);
	memcpy(head + 32, &block, 2);
	memcpy(head + 34, &depth, 2);
	memcpy(head + 36, "data", 4);
	memcpy(head + 40, &bytes, 4);
	[out seekToFileOffset:0];
	[out writeData:[NSData dataWithBytes:head length:44]];
	[out closeFile];
	if (bytes == 0) {
		return NO;
	}
	[NSFileManager.defaultManager removeItemAtPath:target error:nil];
	return [NSFileManager.defaultManager moveItemAtPath:partial toPath:target error:nil];
}

// Songs dropped in through the Files app in other formats are converted once.
- (void)convertFolders {
	NSFileManager *files = NSFileManager.defaultManager;
	NSSet *others = [NSSet setWithObjects:@"m4a", @"aac", @"m4r", @"caf", @"aif", @"aiff", @"flac", @"mp4", @"m4b", @"alac", nil];
	int added = 0;
	int failed = 0;
	for (NSString *folder in @[ [F1MusicBridge path:@"Music"], [F1MusicBridge documents] ]) {
		for (NSString *name in [files contentsOfDirectoryAtPath:folder error:nil]) {
			if (![others containsObject:name.pathExtension.lowercaseString]) {
				continue;
			}
			NSString *source = [folder stringByAppendingPathComponent:name];
			NSString *target = [[F1MusicBridge path:@"Music"]
					stringByAppendingPathComponent:[name.stringByDeletingPathExtension stringByAppendingPathExtension:@"wav"]];
			if ([files fileExistsAtPath:target]) {
				continue;
			}
			if ([self convert:[NSURL fileURLWithPath:source] to:target]) {
				added++;
			} else {
				failed++;
			}
		}
	}
	if (added > 0 || failed > 0) {
		[self report:added failed:failed];
	}
}

@end
