#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, TDTorrentState) {
    TDTorrentStateChecking,
    TDTorrentStateDownloadingMetadata,
    TDTorrentStateDownloading,
    TDTorrentStateFinished,
    TDTorrentStateSeeding,
};

@interface TDFile : NSObject

@property (nonatomic, readonly) NSInteger index;
@property (nonatomic, readonly, copy) NSString *path;
@property (nonatomic, readonly) int64_t size;

- (instancetype)initWithIndex:(NSInteger)index path:(NSString *)path size:(int64_t)size;

@end

@interface TDStatus : NSObject

@property (nonatomic, readonly, copy) NSString *infoHash;
@property (nonatomic, readonly) TDTorrentState state;
@property (nonatomic, readonly) BOOL paused;
@property (nonatomic, readonly) double progress;
@property (nonatomic, readonly) NSInteger downloadRate;
@property (nonatomic, readonly) NSInteger uploadRate;
@property (nonatomic, readonly) int64_t uploaded;
@property (nonatomic, readonly) int64_t downloaded;
@property (nonatomic, readonly) int64_t wantedDone;
@property (nonatomic, readonly, copy, nullable) NSString *errorMessage;

- (instancetype)initWithInfoHash:(NSString *)infoHash
                           state:(TDTorrentState)state
                          paused:(BOOL)paused
                        progress:(double)progress
                    downloadRate:(NSInteger)downloadRate
                      uploadRate:(NSInteger)uploadRate
                        uploaded:(int64_t)uploaded
                      downloaded:(int64_t)downloaded
                      wantedDone:(int64_t)wantedDone
                    errorMessage:(nullable NSString *)errorMessage;

@end

@interface TDAddedTorrent : NSObject

@property (nonatomic, readonly, copy) NSString *infoHash;
@property (nonatomic, readonly, copy) NSString *name;

- (instancetype)initWithInfoHash:(NSString *)infoHash name:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
