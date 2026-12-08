/* bee.lua's file watcher for macOS without FSEvents (internals/specs/release-pipeline.md, phase 5b): luna's macOS bundle
 * has no CoreServices framework, so this takes the place of bee/filewatch/filewatch_osx.cpp: paths are remembered and no
 * event is ever reported. LuaLS (lint, fmt, doc, lsp) reads files when it is asked to and does not need events; the editor
 * client does its own watching. */
#include <bee/filewatch/filewatch.h>

namespace bee::filewatch {
    watch::watch() noexcept
        : m_stream(nullptr)
        , m_fsevent_queue(nullptr) {}

    watch::~watch() noexcept {
        stop();
    }

    void watch::stop() noexcept {
        std::unique_lock<std::mutex> lock(m_mutex);
        m_paths.clear();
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
        return std::nullopt;
    }

    void watch::event_update(const char* [], const FSEventStreamEventFlags[], size_t) noexcept {}

    bool watch::create_stream(CFArrayRef) noexcept {
        return false;
    }

    void watch::destroy_stream() noexcept {}

    void watch::update_stream() noexcept {}
}
