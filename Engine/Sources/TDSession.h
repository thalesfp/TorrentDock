#import <Foundation/Foundation.h>
#import <Engine/TDTypes.h>

NS_ASSUME_NONNULL_BEGIN

extern NSErrorDomain const TDSessionErrorDomain;

@class TDSession;

@protocol TDSessionDelegate <NSObject>

- (void)session:(TDSession *)session didReceiveMetadataForTorrent:(NSString *)infoHash name:(NSString *)name files:(NSArray<TDFile *> *)files;
- (void)session:(TDSession *)session didRestoreTorrent:(NSString *)infoHash name:(NSString *)name files:(nullable NSArray<TDFile *> *)files wantedIndexes:(NSIndexSet *)wanted;
- (void)session:(TDSession *)session didUpdateStatuses:(NSArray<TDStatus *> *)statuses;
- (void)session:(TDSession *)session torrent:(NSString *)infoHash didFailWithMessage:(NSString *)message;
- (void)session:(TDSession *)session didFailToRestoreFile:(NSString *)path message:(NSString *)message;

@end

@interface TDSession : NSObject

@property (nonatomic, weak, nullable) id<TDSessionDelegate> delegate;

+ (NSString *)libtorrentVersion;

- (instancetype)initWithStateDirectory:(NSString *)stateDirectory NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

- (void)restoreTorrents;
- (nullable TDAddedTorrent *)addMagnet:(NSString *)uri savePath:(NSString *)savePath error:(NSError **)error;
- (nullable TDAddedTorrent *)addTorrentFile:(NSString *)filePath savePath:(NSString *)savePath error:(NSError **)error;
- (void)setWantedFiles:(NSArray<NSNumber *> *)wanted forTorrent:(NSString *)infoHash;
- (void)resumeTorrent:(NSString *)infoHash;
- (void)pauseTorrent:(NSString *)infoHash;
- (void)removeTorrent:(NSString *)infoHash completion:(void (^)(NSString *_Nullable savePath, NSString *_Nullable partFileName, NSArray<NSString *> *_Nullable filePaths))completion;
- (void)saveStateWithCompletion:(void (^)(void))completion;

@end

NS_ASSUME_NONNULL_END
