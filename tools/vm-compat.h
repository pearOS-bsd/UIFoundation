/* declarations that the headers of the cross build lack; the real Foundation of the cache implements all of them */
#import <Foundation/Foundation.h>
typedef NSString *NSNotificationName;
@interface NSCoder (VMCompat) - (id)decodeObjectOfClass:(Class)c forKey:(NSString *)k; @end
@interface NSNotificationCenter (VMCompat) - (id)addObserverForName:(NSString *)n object:(id)o queue:(id)q usingBlock:(void (^)(NSNotification *))b; @end
@interface NSKeyedArchiver (VMCompat) + (NSData *)archivedDataWithRootObject:(id)o requiringSecureCoding:(BOOL)s error:(NSError **)e; @end
@interface NSKeyedUnarchiver (VMCompat) + (id)unarchivedObjectOfClass:(Class)c fromData:(NSData *)d error:(NSError **)e; @end
typedef NSString *NSLocaleKey;
#define NSRegularExpressionSearch 1024
@interface NSLocale (VMCompat2) + (id)localeWithLocaleIdentifier:(NSString *)i; @end
typedef NSInteger NSLocaleLanguageDirection;
enum { NSLocaleLanguageDirectionUnknown = 0, NSLocaleLanguageDirectionLeftToRight = 1, NSLocaleLanguageDirectionRightToLeft = 2 };
@interface NSLocale (VMCompat3) + (NSLocaleLanguageDirection)characterDirectionForLanguage:(NSString *)l; @end
@interface NSCoder (VMCompat4) - (id)decodeObjectOfClasses:(NSSet *)c forKey:(NSString *)k; @end
FOUNDATION_EXPORT NSString *NSStringFromProtocol(Protocol *p);
