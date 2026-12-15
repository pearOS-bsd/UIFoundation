/* NSTextStorage.h -- our NSTextStorage (UIFoundation), BSD-2-Clause.
 * Interface written from the observable behaviour of the class on macOS 26 (class list of UIFoundation, and the probe in test/textstorage_probe.m run against Apple's); no Apple source or header is used. */
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@class NSLayoutManager, NSTextStorage;

typedef NS_OPTIONS(NSUInteger, NSTextStorageEditActions) {
    NSTextStorageEditedAttributes = (1 << 0),
    NSTextStorageEditedCharacters = (1 << 1)
};
typedef NSTextStorageEditActions NSTextStorageEditedOptions;

extern NSNotificationName const NSTextStorageWillProcessEditingNotification;
extern NSNotificationName const NSTextStorageDidProcessEditingNotification;

@protocol NSTextStorageDelegate <NSObject>
@optional
- (void)textStorage:(NSTextStorage *)textStorage willProcessEditing:(NSTextStorageEditActions)editedMask range:(NSRange)editedRange changeInLength:(NSInteger)delta;
- (void)textStorage:(NSTextStorage *)textStorage didProcessEditing:(NSTextStorageEditActions)editedMask range:(NSRange)editedRange changeInLength:(NSInteger)delta;
@end

@protocol NSTextStorageObserving <NSObject>
@property (nullable, strong) NSTextStorage *textStorage;
- (void)processEditingForTextStorage:(NSTextStorage *)textStorage edited:(NSTextStorageEditActions)editMask range:(NSRange)newCharRange changeInLength:(NSInteger)delta invalidatedRange:(NSRange)invalidatedCharRange;
- (void)performEditingTransactionForTextStorage:(NSTextStorage *)textStorage usingBlock:(void (NS_NOESCAPE ^)(void))transaction;
@end

@interface NSTextStorage : NSMutableAttributedString <NSSecureCoding>
@property (readonly, copy) NSArray<NSLayoutManager *> *layoutManagers;
@property (readonly) NSTextStorageEditActions editedMask;
@property (readonly) NSRange editedRange;
@property (readonly) NSInteger changeInLength;
@property (nullable, weak) id<NSTextStorageDelegate> delegate;
@property (readonly) BOOL fixesAttributesLazily;
@property (nullable, weak) id<NSTextStorageObserving> textStorageObserver;

- (void)addLayoutManager:(NSLayoutManager *)aLayoutManager;
- (void)removeLayoutManager:(NSLayoutManager *)aLayoutManager;
- (void)edited:(NSTextStorageEditActions)editedMask range:(NSRange)editedRange changeInLength:(NSInteger)delta;
- (void)processEditing;
- (void)invalidateAttributesInRange:(NSRange)range;
- (void)ensureAttributesAreFixedInRange:(NSRange)range;
- (void)beginEditing;
- (void)endEditing;
- (void)fixAttributesInRange:(NSRange)range;
- (void)fixFontAttributeInRange:(NSRange)range;
@end
NS_ASSUME_NONNULL_END
