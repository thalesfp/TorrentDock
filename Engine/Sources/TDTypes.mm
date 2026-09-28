#import "TDTypes.h"

@implementation TDFile

- (instancetype)initWithIndex:(NSInteger)index path:(NSString *)path size:(int64_t)size {
    self = [super init];
    if (self) {
        _index = index;
        _path = [path copy];
        _size = size;
    }
    return self;
}

@end

@implementation TDStatus

- (instancetype)initWithInfoHash:(NSString *)infoHash
                           state:(TDTorrentState)state
                          paused:(BOOL)paused
                        progress:(double)progress
                    downloadRate:(NSInteger)downloadRate
                      uploadRate:(NSInteger)uploadRate
                        uploaded:(int64_t)uploaded
                      downloaded:(int64_t)downloaded
                      wantedDone:(int64_t)wantedDone
                    errorMessage:(nullable NSString *)errorMessage {
    self = [super init];
    if (self) {
        _infoHash = [infoHash copy];
        _state = state;
        _paused = paused;
        _progress = progress;
        _downloadRate = downloadRate;
        _uploadRate = uploadRate;
        _uploaded = uploaded;
        _downloaded = downloaded;
        _wantedDone = wantedDone;
        _errorMessage = [errorMessage copy];
    }
    return self;
}

@end

@implementation TDAddedTorrent

- (instancetype)initWithInfoHash:(NSString *)infoHash name:(NSString *)name {
    self = [super init];
    if (self) {
        _infoHash = [infoHash copy];
        _name = [name copy];
    }
    return self;
}

@end
