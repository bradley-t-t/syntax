#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// A document that may be made on any thread. AppKit makes one on the thread that reads its file, though it declares the initializer for the main thread only.
@interface ConcurrentDocument : NSDocument
- (instancetype)init NS_DESIGNATED_INITIALIZER NS_SWIFT_NONISOLATED;
@end

NS_ASSUME_NONNULL_END
