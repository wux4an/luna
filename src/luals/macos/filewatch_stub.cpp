/* bee.lua's file watcher for macOS without FSEvents (internals/specs/release-pipeline.md, phase 5b): luna's macOS bundle
 * has no CoreServices framework, so this takes the place of bee/filewatch/filewatch_osx.cpp. It looks at the watched
 * directories on a timer instead of being told: `select` compares what is on disk with the last look, once a second at
 * most, and reports a file that changed (`modify`) or appeared or went (`rename`). What LuaLS needs from a watcher
 * (luna lsp's rewritten settings, a module saved by an editor that does not tell it) works; a tree of more than
 * `kLimit` entries is only watched up to that many. */
#include <bee/filewatch/filewatch.h>

#include <dirent.h>
#include <sys/stat.h>

#include <chrono>
#include <map>
#include <mutex>
#include <string>


namespace bee::filewatch {
    namespace {
        constexpr size_t kLimit = 50000;
        constexpr auto kInterval = std::chrono::milliseconds(1000);

        struct Entry {
            long long mtime_ns;
            long long size;
            bool dir;
        };
        using Snapshot = std::map<std::string, Entry>;

        // What a watcher knows of the disk: the last look of each root and when it was.
        struct State {
            std::map<std::string, Snapshot> roots;
            std::chrono::steady_clock::time_point last;
            bool looked = false;
        };
        std::mutex states_lock;
        std::map<const watch*, State> states;

        Entry entry_of(const struct stat& info) {
            return { (long long)info.st_mtimespec.tv_sec * 1000000000LL + info.st_mtimespec.tv_nsec,
                     S_ISDIR(info.st_mode) ? 0LL : (long long)info.st_size, S_ISDIR(info.st_mode) };
        }

        // The directory `root` and what is under it (all of it when `recursive`), without following links.
        void scan_dir(const std::string& root, bool recursive, Snapshot& out) {
            DIR* dir = opendir(root.c_str());
            if (!dir) return;
            while (struct dirent* item = readdir(dir)) {
                if (out.size() >= kLimit) break;
                std::string name = item->d_name;
                if (name == "." || name == "..") continue;
                std::string path = root + "/" + name;
                struct stat info;
                if (lstat(path.c_str(), &info) != 0) continue;
                out[path] = entry_of(info);
                if (recursive && S_ISDIR(info.st_mode)) scan_dir(path, true, out);
            }
            closedir(dir);
        }

        void scan(const std::string& root, bool recursive, Snapshot& out) {
            struct stat info;
            if (lstat(root.c_str(), &info) != 0) return;
            out[root] = entry_of(info);
            if (S_ISDIR(info.st_mode)) scan_dir(root, recursive, out);
        }
    }

    watch::watch() noexcept
        : m_stream(nullptr)
        , m_fsevent_queue(nullptr) {}

    watch::~watch() noexcept {
        stop();
    }

    void watch::stop() noexcept {
        std::unique_lock<std::mutex> lock(m_mutex);
        m_paths.clear();
        std::unique_lock<std::mutex> guard(states_lock);
        states.erase(this);
    }

    void watch::add(const string_type& path) noexcept {
        std::unique_lock<std::mutex> lock(m_mutex);
        m_paths.emplace(path);
    }

    void watch::set_recursive(bool enable) noexcept {
        m_recursive = enable;
    }

    bool watch::set_follow_symlinks(bool) noexcept {
        return false;
    }

    bool watch::set_filter(filter) noexcept {
        return false;
    }

    std::optional<notify> watch::select() noexcept {
        if (!m_notify.empty()) {
            notify n = m_notify.front();
            m_notify.pop();
            return n;
        }
        std::unique_lock<std::mutex> lock(m_mutex);
        std::unique_lock<std::mutex> guard(states_lock);
        State& state = states[this];
        auto now = std::chrono::steady_clock::now();
        if (state.looked && now - state.last < kInterval) return std::nullopt;
        state.last = now;
        bool first = !state.looked;
        state.looked = true;
        for (const auto& root : m_paths) {
            Snapshot now_seen;
            scan(root, m_recursive, now_seen);
            auto old = state.roots.find(root);
            if (old == state.roots.end()) {
                // (a path added after the first look is a baseline: nothing in it is news)
                state.roots[root] = std::move(now_seen);
                continue;
            }
            (void)first;
            for (const auto& [path, entry] : now_seen) {
                auto before = old->second.find(path);
                if (before == old->second.end()) {
                    m_notify.emplace(notify::flag::rename, path);
                } else if (!entry.dir && (before->second.mtime_ns != entry.mtime_ns || before->second.size != entry.size)) {
                    m_notify.emplace(notify::flag::modify, path);
                }
            }
            for (const auto& [path, entry] : old->second) {
                if (now_seen.find(path) == now_seen.end()) m_notify.emplace(notify::flag::rename, path);
            }
            old->second = std::move(now_seen);
        }
        if (m_notify.empty()) return std::nullopt;
        notify n = m_notify.front();
        m_notify.pop();
        return n;
    }

    void watch::event_update(const char* [], const FSEventStreamEventFlags[], size_t) noexcept {}

    bool watch::create_stream(CFArrayRef) noexcept {
        return false;
    }

    void watch::destroy_stream() noexcept {}

    void watch::update_stream() noexcept {}
}
