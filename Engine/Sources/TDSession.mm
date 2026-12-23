#import "TDSession.h"

#include <os/log.h>
#include <sys/resource.h>
#include <sys/syslimits.h>

#include <algorithm>
#include <cerrno>
#include <cstring>
#include <exception>
#include <map>
#include <memory>
#include <set>
#include <utility>
#include <sstream>
#include <string>
#include <unordered_map>
#include <vector>

#include <libtorrent/add_torrent_params.hpp>
#include <libtorrent/alert_types.hpp>
#include <libtorrent/load_torrent.hpp>
#include <libtorrent/magnet_uri.hpp>
#include <libtorrent/read_resume_data.hpp>
#include <libtorrent/session.hpp>
#include <libtorrent/settings_pack.hpp>
#include <libtorrent/torrent_handle.hpp>
#include <libtorrent/torrent_info.hpp>
#include <libtorrent/torrent_status.hpp>
#include <libtorrent/version.hpp>
#include <libtorrent/write_resume_data.hpp>

NSErrorDomain const TDSessionErrorDomain = @"TDSessionErrorDomain";

static void TDRaiseOpenFileLimit(void) {
    struct rlimit limit;
    if (getrlimit(RLIMIT_NOFILE, &limit) != 0) {
        os_log_error(OS_LOG_DEFAULT, "Cannot read the open file limit, torrents can fail with too many open files: %{public}s", strerror(errno));
        return;
    }

    rlim_t target = std::min<rlim_t>(OPEN_MAX, limit.rlim_max);
    if (limit.rlim_cur >= target) return;

    limit.rlim_cur = target;
    if (setrlimit(RLIMIT_NOFILE, &limit) != 0) {
        os_log_error(OS_LOG_DEFAULT, "Cannot raise the open file limit to %llu, torrents can fail with too many open files: %{public}s", (unsigned long long)target, strerror(errno));
    }
}

static NSString *TDString(std::string const &value) {
    return [[NSString alloc] initWithBytes:value.data() length:value.size() encoding:NSUTF8StringEncoding] ?: @"";
}

static std::string TDHex(lt::sha1_hash const &hash) {
    std::ostringstream stream;
    stream << hash;
    return stream.str();
}

static std::string TDKey(lt::info_hash_t const &hashes) {
    return TDHex(hashes.get_best());
}

static NSError *TDError(std::string const &message) {
    return [NSError errorWithDomain:TDSessionErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: TDString(message)}];
}

static NSArray<TDFile *> *TDFiles(lt::torrent_info const &info) {
    lt::file_storage const &storage = info.layout();
    NSMutableArray<TDFile *> *files = [NSMutableArray array];

    for (lt::file_index_t index : storage.file_range()) {
        if (storage.pad_file_at(index)) continue;

        [files addObject:[[TDFile alloc] initWithIndex:static_cast<int>(index)
                                                  path:TDString(storage.file_path(index))
                                                  size:storage.file_size(index)]];
    }

    return files;
}

static TDTorrentState TDState(lt::torrent_status::state_t state) {
    switch (state) {
        case lt::torrent_status::downloading_metadata: return TDTorrentStateDownloadingMetadata;
        case lt::torrent_status::downloading: return TDTorrentStateDownloading;
        case lt::torrent_status::finished: return TDTorrentStateFinished;
        case lt::torrent_status::seeding: return TDTorrentStateSeeding;
        default: return TDTorrentStateChecking;
    }
}

@implementation TDSession {
    std::unique_ptr<lt::session> _session;
    std::unordered_map<std::string, lt::torrent_handle> _handles;
    std::map<lt::torrent_handle, std::string> _keys;
    NSString *_stateDirectory;
    NSTimer *_updateTimer;
    NSUInteger _ticks;
    NSInteger _outstandingSaves;
    NSMutableArray<void (^)(void)> *_saveWaiters;
    NSMutableDictionary<NSString *, void (^)(void)> *_removals;
    std::set<std::pair<std::string, int>> _pendingRenames;
}

+ (NSString *)libtorrentVersion {
    return @(lt::version());
}

- (instancetype)initWithStateDirectory:(NSString *)stateDirectory {
    self = [super init];
    if (self) {
        _stateDirectory = [stateDirectory copy];
        _saveWaiters = [NSMutableArray array];
        _removals = [NSMutableDictionary dictionary];

        TDRaiseOpenFileLimit();

        lt::settings_pack pack;
        pack.set_int(lt::settings_pack::alert_mask, lt::alert_category::error | lt::alert_category::status | lt::alert_category::storage | lt::alert_category::file_progress);
        _session = std::make_unique<lt::session>(pack);

        __weak TDSession *weakSelf = self;
        _session->set_alert_notify([weakSelf] {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf drainAlerts];
            });
        });

        _updateTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
            [weakSelf tick];
        }];
    }
    return self;
}

- (void)dealloc {
    [_updateTimer invalidate];
    _session->set_alert_notify([] {});
}

- (void)restoreTorrents {
    NSError *error;
    if (![NSFileManager.defaultManager createDirectoryAtPath:_stateDirectory withIntermediateDirectories:YES attributes:nil error:&error]) {
        [self.delegate session:self didFailToRestoreFile:_stateDirectory message:error.localizedDescription];
        return;
    }

    NSArray<NSString *> *names = [NSFileManager.defaultManager contentsOfDirectoryAtPath:_stateDirectory error:&error];
    if (!names) {
        [self.delegate session:self didFailToRestoreFile:_stateDirectory message:error.localizedDescription];
        return;
    }

    for (NSString *name in [names sortedArrayUsingSelector:@selector(compare:)]) {
        if (![name.pathExtension isEqualToString:@"resume"]) continue;

        [self restoreFile:[_stateDirectory stringByAppendingPathComponent:name]];
    }
}

- (void)restoreFile:(NSString *)path {
    NSError *error;
    NSData *data = [NSData dataWithContentsOfFile:path options:0 error:&error];
    if (!data) {
        [self.delegate session:self didFailToRestoreFile:path message:error.localizedDescription];
        return;
    }

    lt::error_code ec;
    lt::add_torrent_params params = lt::read_resume_data({static_cast<char const *>(data.bytes), static_cast<std::ptrdiff_t>(data.length)}, ec);
    if (ec) {
        [self.delegate session:self didFailToRestoreFile:path message:TDString(ec.message())];
        return;
    }

    std::string const key = path.lastPathComponent.stringByDeletingPathExtension.UTF8String;
    std::string const name = params.ti ? params.ti->name() : (params.name.empty() ? key : params.name);
    NSArray<TDFile *> *files = params.ti ? TDFiles(*params.ti) : nil;

    NSMutableIndexSet *wanted = [NSMutableIndexSet indexSet];
    for (std::size_t index = 0; index < params.file_priorities.size(); ++index) {
        if (params.file_priorities[index] > lt::dont_download) [wanted addIndex:index];
    }

    params.flags |= lt::torrent_flags::default_dont_download;
    params.flags &= ~lt::torrent_flags::auto_managed;

    lt::torrent_handle handle = _session->add_torrent(std::move(params), ec);
    if (ec) {
        [self.delegate session:self didFailToRestoreFile:path message:TDString(ec.message())];
        return;
    }
    if (_keys.count(handle)) return;
    _handles[key] = handle;
    _keys[handle] = key;

    [self.delegate session:self didRestoreTorrent:TDString(key) name:TDString(name) files:files wantedIndexes:wanted];
}

- (nullable TDAddedTorrent *)addMagnet:(NSString *)uri savePath:(NSString *)savePath error:(NSError **)error {
    lt::error_code ec;
    lt::add_torrent_params params = lt::parse_magnet_uri(uri.UTF8String, ec);
    if (ec) {
        if (error) *error = TDError(ec.message());
        return nil;
    }

    params.flags &= ~lt::torrent_flags::paused;
    return [self addParams:std::move(params) savePath:savePath error:error];
}

- (nullable TDAddedTorrent *)addTorrentFile:(NSString *)filePath savePath:(NSString *)savePath error:(NSError **)error {
    lt::add_torrent_params params;
    try {
        params = lt::load_torrent_file(filePath.fileSystemRepresentation);
    } catch (std::exception const &exception) {
        if (error) *error = TDError(exception.what());
        return nil;
    }

    params.flags |= lt::torrent_flags::paused;
    return [self addParams:std::move(params) savePath:savePath error:error];
}

- (nullable TDAddedTorrent *)addParams:(lt::add_torrent_params)params savePath:(NSString *)savePath error:(NSError **)error {
    lt::info_hash_t const hashes = params.ti ? params.ti->info_hashes() : params.info_hashes;
    std::string const key = TDKey(hashes);
    std::string const name = params.ti ? params.ti->name() : (params.name.empty() ? key : params.name);
    TDAddedTorrent *added = [[TDAddedTorrent alloc] initWithInfoHash:TDString(key) name:TDString(name)];

    if (_handles.count(key)) return added;

    params.save_path = savePath.fileSystemRepresentation;
    params.flags |= lt::torrent_flags::default_dont_download;
    params.flags &= ~lt::torrent_flags::auto_managed;
    std::shared_ptr<lt::torrent_info const> info = params.ti;

    lt::error_code ec;
    lt::torrent_handle handle = _session->add_torrent(std::move(params), ec);
    if (ec) {
        if (error) *error = TDError(ec.message());
        return nil;
    }
    if (auto existing = _keys.find(handle); existing != _keys.end()) {
        return [[TDAddedTorrent alloc] initWithInfoHash:TDString(existing->second) name:added.name];
    }
    _handles[key] = handle;
    _keys[handle] = key;
    [self requestSave:handle];

    if (info) {
        NSArray<TDFile *> *files = TDFiles(*info);
        __weak TDSession *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            TDSession *strongSelf = weakSelf;
            [strongSelf.delegate session:strongSelf didReceiveMetadataForTorrent:added.infoHash name:added.name files:files];
        });
    }

    return added;
}

- (void)setWantedFiles:(NSArray<NSNumber *> *)wanted forTorrent:(NSString *)infoHash {
    auto found = _handles.find(infoHash.UTF8String);
    if (found == _handles.end()) return;

    std::vector<lt::download_priority_t> priorities;
    priorities.reserve(wanted.count);
    for (NSNumber *value in wanted) {
        priorities.push_back(value.boolValue ? lt::default_priority : lt::dont_download);
    }
    if (auto info = found->second.torrent_file()) {
        priorities.resize(static_cast<std::size_t>(info->num_files()), lt::dont_download);
    }

    [self markIncompleteFiles:found->second priorities:priorities];
    found->second.prioritize_files(priorities);
    [self requestSave:found->second];
}

- (void)markIncompleteFiles:(lt::torrent_handle const &)handle priorities:(std::vector<lt::download_priority_t> const &)priorities {
    std::shared_ptr<lt::torrent_info const> info = handle.torrent_file();
    if (!info) return;

    lt::file_storage const &storage = info->layout();
    lt::renamed_files const renames = handle.get_renamed_files();
    std::vector<std::int64_t> const progress = handle.file_progress(lt::torrent_handle::piece_granularity);
    std::string const savePath = handle.status(lt::torrent_handle::query_save_path).save_path;

    for (lt::file_index_t index : storage.file_range()) {
        std::size_t const position = static_cast<std::size_t>(static_cast<int>(index));
        if (storage.pad_file_at(index) || position >= priorities.size() || position >= progress.size()) continue;
        if (priorities[position] == lt::dont_download || progress[position] == storage.file_size(index)) continue;

        std::string const original = storage.file_path(index);
        if (renames.file_path(storage, index) != original) continue;
        std::string const destination = storage.file_path(index, savePath);
        if ([NSFileManager.defaultManager fileExistsAtPath:TDString(destination)]) continue;
        if ([NSFileManager.defaultManager fileExistsAtPath:TDString(destination + ".part")]) continue;

        [self renameFile:index handle:handle to:original + ".part"];
    }
}

- (void)finalizeCompletedFiles:(lt::torrent_handle const &)handle {
    std::shared_ptr<lt::torrent_info const> info = handle.torrent_file();
    if (!info) return;

    lt::file_storage const &storage = info->layout();
    std::vector<std::int64_t> const progress = handle.file_progress(lt::torrent_handle::piece_granularity);

    for (lt::file_index_t index : storage.file_range()) {
        std::size_t const position = static_cast<std::size_t>(static_cast<int>(index));
        if (position < progress.size() && progress[position] == storage.file_size(index)) {
            [self finalizeFile:index handle:handle];
        }
    }
}

- (void)finalizeFile:(lt::file_index_t)index handle:(lt::torrent_handle const &)handle {
    std::shared_ptr<lt::torrent_info const> info = handle.torrent_file();
    if (!info) return;

    lt::file_storage const &storage = info->layout();
    std::string const original = storage.file_path(index);
    if (handle.get_renamed_files().file_path(storage, index) == original + ".part") {
        [self renameFile:index handle:handle to:original];
    }
}

- (void)renameFile:(lt::file_index_t)index handle:(lt::torrent_handle const &)handle to:(std::string const &)name {
    auto const pending = std::make_pair([self keyForHandle:handle], static_cast<int>(index));
    if (!_pendingRenames.insert(pending).second) return;

    handle.rename_file(index, name);
}

- (void)finishRename:(lt::file_index_t)index handle:(lt::torrent_handle const &)handle {
    _pendingRenames.erase(std::make_pair([self keyForHandle:handle], static_cast<int>(index)));
}

- (void)resumeTorrent:(NSString *)infoHash {
    auto found = _handles.find(infoHash.UTF8String);
    if (found == _handles.end()) return;

    found->second.resume();
    [self requestSave:found->second];
}

- (void)pauseTorrent:(NSString *)infoHash {
    auto found = _handles.find(infoHash.UTF8String);
    if (found == _handles.end()) return;

    found->second.pause();
    [self requestSave:found->second];
}

- (void)removeTorrent:(NSString *)infoHash completion:(void (^)(NSString *_Nullable savePath, NSString *_Nullable partFileName, NSArray<NSString *> *_Nullable filePaths))completion {
    auto found = _handles.find(infoHash.UTF8String);
    if (found == _handles.end()) {
        completion(nil, nil, nil);
        return;
    }

    lt::torrent_handle handle = found->second;
    NSString *savePath = TDString(handle.status(lt::torrent_handle::query_save_path).save_path);
    NSString *partFileName = TDString("." + TDHex(handle.info_hashes().get_best()) + ".parts");
    NSArray<NSString *> *filePaths = [self filePathsOnDisk:handle];
    std::erase_if(_pendingRenames, [key = found->first](auto const &pending) { return pending.first == key; });
    _handles.erase(found);

    NSError *error;
    NSString *resumePath = [self resumePathForKey:infoHash];
    if (![NSFileManager.defaultManager removeItemAtPath:resumePath error:&error] && [NSFileManager.defaultManager fileExistsAtPath:resumePath]) {
        [self.delegate session:self torrent:infoHash didFailWithMessage:error.localizedDescription];
    }

    _removals[infoHash] = ^{
        completion(savePath, partFileName, filePaths);
    };
    _session->remove_torrent(handle);
}

- (NSArray<NSString *> *)filePathsOnDisk:(lt::torrent_handle const &)handle {
    std::shared_ptr<lt::torrent_info const> info = handle.torrent_file();
    if (!info) return @[];

    lt::file_storage const &storage = info->layout();
    lt::renamed_files const renames = handle.get_renamed_files();
    NSMutableArray<NSString *> *paths = [NSMutableArray array];

    for (lt::file_index_t index : storage.file_range()) {
        if (storage.pad_file_at(index)) continue;

        [paths addObject:TDString(renames.file_path(storage, index))];
    }

    return paths;
}

- (NSString *)resumePathForKey:(NSString *)key {
    return [_stateDirectory stringByAppendingPathComponent:[key stringByAppendingPathExtension:@"resume"]];
}

- (void)saveStateWithCompletion:(void (^)(void))completion {
    for (auto const &entry : _handles) {
        [self requestSave:entry.second];
    }

    if (_outstandingSaves == 0) {
        completion();
        return;
    }
    [_saveWaiters addObject:completion];
}

- (void)requestSave:(lt::torrent_handle const &)handle {
    ++_outstandingSaves;
    handle.save_resume_data(lt::torrent_handle::only_if_modified | lt::torrent_handle::save_info_dict);
}

- (void)tick {
    _session->post_torrent_updates();

    if (++_ticks % 30 == 0) {
        for (auto const &entry : _handles) {
            [self requestSave:entry.second];
        }
    }
}

- (void)drainAlerts {
    std::vector<lt::alert *> alerts;
    _session->pop_alerts(&alerts);

    for (lt::alert *alert : alerts) {
        try {
            [self handleAlert:alert];
        } catch (lt::system_error const &error) {
            if (error.code() != lt::errors::invalid_torrent_handle) throw;
        }
    }
}

- (void)handleAlert:(lt::alert *)alert {
    if (auto *removed = lt::alert_cast<lt::torrent_removed_alert>(alert)) {
        [self handleRemoved:removed->handle];
    } else if (auto *metadata = lt::alert_cast<lt::metadata_received_alert>(alert)) {
        [self handleMetadata:metadata->handle];
    } else if (auto *update = lt::alert_cast<lt::state_update_alert>(alert)) {
        [self handleStatuses:update->status];
    } else if (auto *saved = lt::alert_cast<lt::save_resume_data_alert>(alert)) {
        [self handleSavedResumeData:saved->params handle:saved->handle];
    } else if (auto *failure = lt::alert_cast<lt::save_resume_data_failed_alert>(alert)) {
        [self handleFailedSave:failure->handle error:failure->error];
    } else if (auto *completed = lt::alert_cast<lt::file_completed_alert>(alert)) {
        if ([self isTracked:completed->handle]) [self finalizeFile:completed->index handle:completed->handle];
    } else if (auto *finished = lt::alert_cast<lt::torrent_finished_alert>(alert)) {
        if ([self isTracked:finished->handle]) [self finalizeCompletedFiles:finished->handle];
    } else if (auto *renamed = lt::alert_cast<lt::file_renamed_alert>(alert)) {
        [self finishRename:renamed->index handle:renamed->handle];
        if ([self isTracked:renamed->handle]) [self requestSave:renamed->handle];
    } else if (auto *failure = lt::alert_cast<lt::file_rename_failed_alert>(alert)) {
        [self finishRename:failure->index handle:failure->handle];
        [self handleFailure:failure->handle message:failure->message()];
    } else if (auto *failure = lt::alert_cast<lt::torrent_error_alert>(alert)) {
        [self handleFailure:failure->handle message:failure->message()];
    } else if (auto *failure = lt::alert_cast<lt::file_error_alert>(alert)) {
        [self handleFailure:failure->handle message:failure->message()];
    }
}

- (void)handleRemoved:(lt::torrent_handle const &)handle {
    NSString *key = TDString([self keyForHandle:handle]);
    _keys.erase(handle);

    void (^completion)(void) = _removals[key];
    [_removals removeObjectForKey:key];
    if (completion) completion();
}

- (std::string)keyForHandle:(lt::torrent_handle const &)handle {
    auto found = _keys.find(handle);
    return found == _keys.end() ? std::string() : found->second;
}

- (BOOL)isTracked:(lt::torrent_handle const &)handle {
    return handle.is_valid() && _handles.count([self keyForHandle:handle]) > 0;
}

- (void)handleMetadata:(lt::torrent_handle)handle {
    if (![self isTracked:handle]) return;

    std::shared_ptr<lt::torrent_info const> info = handle.torrent_file();
    if (!info) return;

    handle.pause();
    [self requestSave:handle];
    [self.delegate session:self
        didReceiveMetadataForTorrent:TDString([self keyForHandle:handle])
                                name:TDString(info->name())
                               files:TDFiles(*info)];
}

- (void)handleStatuses:(std::vector<lt::torrent_status> const &)statuses {
    NSMutableArray<TDStatus *> *result = [NSMutableArray arrayWithCapacity:statuses.size()];

    for (lt::torrent_status const &status : statuses) {
        std::string const key = [self keyForHandle:status.handle];
        if (key.empty()) continue;

        [result addObject:[[TDStatus alloc] initWithInfoHash:TDString(key)
                                                       state:TDState(status.state)
                                                      paused:bool(status.flags & lt::torrent_flags::paused)
                                                    progress:status.progress
                                                downloadRate:status.download_payload_rate
                                                  uploadRate:status.upload_payload_rate
                                                    uploaded:status.all_time_upload
                                                  downloaded:status.all_time_download
                                                  wantedDone:status.total_wanted_done
                                                errorMessage:status.errc ? TDString(status.errc.message()) : nil]];
    }

    [self.delegate session:self didUpdateStatuses:result];
}

- (void)handleSavedResumeData:(lt::add_torrent_params const &)params handle:(lt::torrent_handle const &)handle {
    std::string const key = [self keyForHandle:handle];
    if (!_handles.count(key)) {
        [self finishSave];
        return;
    }

    std::vector<char> const buffer = lt::write_resume_data_buf(params);
    NSData *data = [NSData dataWithBytes:buffer.data() length:buffer.size()];
    NSString *path = [self resumePathForKey:TDString(key)];

    NSError *error;
    if (![data writeToFile:path options:NSDataWritingAtomic error:&error]) {
        [self.delegate session:self torrent:TDString(key) didFailWithMessage:error.localizedDescription];
    }
    [self finishSave];
}

- (void)handleFailedSave:(lt::torrent_handle const &)handle error:(lt::error_code const &)error {
    [self finishSave];

    if (error != lt::errors::resume_data_not_modified && error != lt::errors::torrent_removed) {
        [self handleFailure:handle message:error.message()];
    }
}

- (void)finishSave {
    if (--_outstandingSaves > 0) return;

    NSArray<void (^)(void)> *waiters = [_saveWaiters copy];
    [_saveWaiters removeAllObjects];
    for (void (^waiter)(void) in waiters) {
        waiter();
    }
}

- (void)handleFailure:(lt::torrent_handle const &)handle message:(std::string const &)message {
    if (![self isTracked:handle]) return;

    [self.delegate session:self torrent:TDString([self keyForHandle:handle]) didFailWithMessage:TDString(message)];
}

@end
