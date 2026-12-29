#include "library/TrackLibraryDoc.hpp"

#include <algorithm>
#include <numeric>
#include <unordered_map>
#include <unordered_set>

#include "library/JsonRead.hpp"
#include "util/Json.hpp"

namespace geode::library {

namespace {

constexpr int kVersion = 3;

// ── Reading: org.json's getString / optString / optInt / optLong ───────────────────────────────────────────────

std::optional<LibraryTrack> fromJson(const json::Value& o) {
    if (o.kind() != json::Value::Kind::Object) return std::nullopt;  // getJSONObject
    LibraryTrack t;
    const json::Value* uri = o.get("uri");
    if (!uri) return std::nullopt;  // getString throws on a missing key
    const auto uriText = json::asString(*uri);
    if (!uriText) return std::nullopt;
    t.uri = *uriText;
    auto str = [&](const char* key, const char* fallback) {
        const json::Value* v = o.get(key);
        if (!v) return std::string(fallback);
        return json::asString(*v).value_or(fallback);
    };
    auto integer = [&](const char* key) {
        const json::Value* v = o.get(key);
        return v ? json::asInt(*v).value_or(0) : 0;
    };
    auto wide = [&](const char* key) {
        const json::Value* v = o.get(key);
        return v ? json::asLong(*v).value_or(0LL) : 0LL;
    };
    t.title = str("title", "Track");
    t.artist = str("artist", "");
    t.durationMs = wide("durationMs");
    t.album = str("album", "");
    t.genre = str("genre", "");
    t.year = integer("year");
    t.trackNo = integer("trackNo");
    t.comment = str("comment", "");
    t.fileName = str("fileName", "");
    t.sizeBytes = wide("sizeBytes");
    t.userEdited = jsonread::optBool(o, "userEdited", false);  // absent in older files
    return t;
}

// ── Writing: org.json's JSONObject.toString, keys in the order they were put ────────────────────────────────

void field(std::string& out, const char* key, const std::string& value) {
    out += json::quoted(key);
    out += ':';
    out += json::quoted(value);
    out += ',';
}

void field(std::string& out, const char* key, long long value, bool last = false) {
    out += json::quoted(key);
    out += ':';
    out += std::to_string(value);
    if (!last) out += ',';
}

std::string toJson(const LibraryTrack& t) {
    std::string out = "{";
    field(out, "uri", t.uri);
    field(out, "title", t.title);
    field(out, "artist", t.artist);
    field(out, "durationMs", t.durationMs);
    field(out, "album", t.album);
    field(out, "genre", t.genre);
    field(out, "year", t.year);
    field(out, "trackNo", t.trackNo);
    field(out, "comment", t.comment);
    field(out, "fileName", t.fileName);
    field(out, "sizeBytes", t.sizeBytes, true);
    // Only when set, so a library nobody edited is written as before.
    if (t.userEdited) out += ",\"userEdited\":true";
    out += '}';
    return out;
}

// ── The rules ───────────────────────────────────────────────────────────────────────────────────────────────

// "file:<lower-case name>:<size>" when both are known, else "uri:<uri>".
std::string identityKey(const LibraryTrack& t) {
    if (!isBlank(t.fileName) && t.sizeBytes > 0) return "file:" + lowerRoot(t.fileName) + ":" + std::to_string(t.sizeBytes);
    return "uri:" + t.uri;
}

// sortedBy { it.title.lowercase() }: stable, by UTF-16 order of the lower-cased title.
void sortByTitle(std::vector<LibraryTrack>& tracks) {
    std::vector<std::u16string> keys;
    keys.reserve(tracks.size());
    for (const auto& t : tracks) keys.push_back(toUtf16(lowerRoot(t.title)));
    std::vector<size_t> order(tracks.size());
    std::iota(order.begin(), order.end(), size_t{0});
    std::stable_sort(order.begin(), order.end(), [&](size_t a, size_t b) { return keys[a] < keys[b]; });
    std::vector<LibraryTrack> sorted;
    sorted.reserve(tracks.size());
    for (const size_t i : order) sorted.push_back(std::move(tracks[i]));
    tracks = std::move(sorted);
}

// One row per uri: libraries written before a rescan matched by uri hold a song once for each size its file has had.
// The row the user edited stands, else the last one, which is the one the app shows.
std::vector<LibraryTrack> oneRowPerUri(std::vector<LibraryTrack> tracks) {
    std::vector<LibraryTrack> out;
    out.reserve(tracks.size());
    std::unordered_map<std::string, size_t> at;
    for (auto& t : tracks) {
        const auto [place, fresh] = at.emplace(t.uri, out.size());
        if (fresh) {
            out.push_back(std::move(t));
        } else if (t.userEdited || !out[place->second].userEdited) {
            out[place->second] = std::move(t);
        }
    }
    return out;
}

// The tags a rescan read, for a held track nobody edited by hand. A file it could not open has its name for a title and
// nothing else: that is no reason to drop what is held.
void takeTags(LibraryTrack& held, const LibraryTrack& read) {
    const bool opened = read.title != read.fileName.substr(0, read.fileName.rfind('.')) || !read.artist.empty() ||
                        !read.album.empty() || !read.genre.empty() || read.year > 0 || read.trackNo > 0;
    if (!opened) return;
    held.title = read.title;
    held.artist = read.artist;
    held.album = read.album;
    held.genre = read.genre;
    held.year = read.year;
    held.trackNo = read.trackNo;
}

// A held track takes the file name and size a rescan found at its uri, and the tags too once the size has changed: a
// file retagged in another app is still that song. One under another uri is a copy when its name and size are a held
// track's.
std::vector<LibraryTrack> mergeAdds(std::vector<LibraryTrack> existing, const std::vector<LibraryTrack>& incoming) {
    std::unordered_map<std::string, const LibraryTrack*> identityByUri;  // associateBy: the last one wins
    for (const auto& t : incoming) {
        if (!isBlank(t.fileName) && t.sizeBytes > 0) identityByUri[t.uri] = &t;
    }
    std::vector<LibraryTrack> merged;
    std::unordered_set<std::string> seen;
    std::unordered_set<std::string> uris;
    auto keep = [&](LibraryTrack t) {
        if (uris.insert(t.uri).second && seen.insert(identityKey(t)).second) merged.push_back(std::move(t));
    };
    for (LibraryTrack& held : oneRowPerUri(std::move(existing))) {
        const auto id = identityByUri.find(held.uri);
        if (id != identityByUri.end()) {
            if (held.sizeBytes > 0 && held.sizeBytes != id->second->sizeBytes && !held.userEdited) takeTags(held, *id->second);
            held.fileName = id->second->fileName;
            held.sizeBytes = id->second->sizeBytes;
        }
        keep(std::move(held));
    }
    for (const auto& t : incoming) keep(t);
    sortByTitle(merged);
    return merged;
}

// A map keyed by uri (first place, last value, appended when new), then sorted by title.
std::vector<LibraryTrack> upsertInfo(const std::vector<LibraryTrack>& tracks, const std::string& uri, const TrackInfo& info) {
    std::vector<std::string> order;
    std::unordered_map<std::string, LibraryTrack> byUri;
    for (const auto& t : tracks) {
        if (byUri.find(t.uri) == byUri.end()) order.push_back(t.uri);
        byUri[t.uri] = t;
    }
    auto base = byUri.find(uri);
    if (base == byUri.end()) {
        LibraryTrack fresh;
        fresh.uri = uri;
        fresh.title = info.title;
        order.push_back(uri);
        base = byUri.emplace(uri, std::move(fresh)).first;
    }
    LibraryTrack& t = base->second;
    t.title = info.title;
    t.artist = info.artist;
    t.album = info.album;
    t.genre = info.genre;
    t.year = info.year;
    t.trackNo = info.trackNo;
    t.comment = info.comment;
    std::vector<LibraryTrack> out;
    out.reserve(order.size());
    for (const auto& key : order) out.push_back(byUri[key]);
    sortByTitle(out);
    return out;
}

const LibraryTrack* firstWithUri(const std::vector<LibraryTrack>& tracks, const std::string& uri) {
    for (const auto& t : tracks) {
        if (t.uri == uri) return &t;
    }
    return nullptr;
}

LibraryEdit finish(std::vector<LibraryTrack> tracks, bool changed, bool corrupt) {
    LibraryEdit e;
    e.changed = changed;
    e.corruptInput = corrupt;
    e.json = writeLibrary(tracks);
    e.tracks = std::move(tracks);
    return e;
}

// One re-read title and artist applied to `tracks`; false when the uri is not held.
bool titleArtist(std::vector<LibraryTrack>& tracks, const std::string& uri, const std::string& title,
                 const std::string& artist) {
    const LibraryTrack* prev = firstWithUri(tracks, uri);
    if (!prev) return false;
    TrackInfo info;
    info.title = title;
    info.artist = artist;
    info.album = prev->album;
    info.genre = prev->genre;
    info.year = prev->year;
    info.trackNo = prev->trackNo;
    info.comment = prev->comment;
    tracks = upsertInfo(tracks, uri, info);
    return true;
}

}  // namespace

// TrackLibrary.readLocked + parseOrNull: blank is empty; a bare array, or an object's "tracks" array, of objects
// each with a "uri" (an entry without one is dropped); anything else is corrupt. org.json reads the first value and ignores what follows it.
LibraryRead readLibrary(std::string_view text) {
    LibraryRead r;
    if (isBlank(text)) return r;
    std::string trimmed = trimKotlin(text);
    const bool bareArray = trimmed.front() == '[';
    const auto root = json::parseLeading(trimmed, jsonread::kStoreLimits);
    std::string().swap(trimmed);  // parsed: not held as well while the tracks are read out
    const json::Value* array = nullptr;
    if (root && bareArray) {
        if (root->kind() == json::Value::Kind::Array) array = &*root;
    } else if (root && root->kind() == json::Value::Kind::Object) {
        const json::Value* tracks = root->get("tracks");
        if (tracks && tracks->kind() == json::Value::Kind::Array) array = tracks;
    }
    if (!array) {
        r.corrupt = true;
        return r;
    }
    for (const auto& element : array->array()) {
        // An entry that cannot be read (no uri, not an object) drops itself, not the library.
        if (auto t = fromJson(element)) r.tracks.push_back(std::move(*t));
    }
    return r;
}

std::string writeLibrary(const std::vector<LibraryTrack>& tracks) {
    std::string out = "{\"version\":" + std::to_string(kVersion) + ",\"tracks\":[";
    for (size_t i = 0; i < tracks.size(); ++i) {
        if (i) out += ',';
        out += toJson(tracks[i]);
    }
    out += "]}";
    return out;
}

LibraryEdit addTracks(std::string_view libraryText, std::string_view addedText) {
    return addTracks(libraryText, readLibrary(addedText).tracks);
}

LibraryEdit addTracks(std::string_view libraryText, const std::vector<LibraryTrack>& added) {
    LibraryRead cur = readLibrary(libraryText);
    return finish(mergeAdds(std::move(cur.tracks), added), true, cur.corrupt);
}

LibraryEdit saveTrackInfo(std::string_view libraryText, const std::string& uri, const TrackInfo& info) {
    LibraryRead cur = readLibrary(libraryText);
    std::vector<LibraryTrack> tracks = upsertInfo(cur.tracks, uri, info);
    for (auto& t : tracks) {
        if (t.uri == uri) t.userEdited = true;
    }
    return finish(std::move(tracks), true, cur.corrupt);
}

LibraryEdit saveTitleArtist(std::string_view libraryText, const std::string& uri, const std::string& title,
                            const std::string& artist) {
    LibraryRead cur = readLibrary(libraryText);
    const bool changed = titleArtist(cur.tracks, uri, title, artist);
    return finish(std::move(cur.tracks), changed, cur.corrupt);
}

std::vector<std::string> titleRefreshUris(std::string_view libraryText) {
    std::vector<std::string> out;
    for (const auto& t : readLibrary(libraryText).tracks) {
        if (!t.userEdited && needsTitleRefresh(t.title, t.artist)) out.push_back(t.uri);
    }
    return out;
}

LibraryEdit applyFreshTitles(std::string_view libraryText, const std::vector<FreshTitle>& fresh) {
    LibraryRead cur = readLibrary(libraryText);
    bool changed = false;
    for (const auto& f : fresh) {
        const LibraryTrack* held = firstWithUri(cur.tracks, f.uri);
        if (!held || held->userEdited || (held->title == f.title && held->artist == f.artist)) continue;
        changed = titleArtist(cur.tracks, f.uri, f.title, f.artist) || changed;
    }
    return finish(std::move(cur.tracks), changed, cur.corrupt);
}

LibraryEdit removeTracksUnderTree(std::string_view libraryText, std::string_view treeUri) {
    LibraryRead cur = readLibrary(libraryText);
    while (!treeUri.empty() && treeUri.back() == '/') treeUri.remove_suffix(1);
    if (treeUri.empty()) return finish(std::move(cur.tracks), false, cur.corrupt);
    const std::string prefix = std::string(treeUri) + "/document/";
    const bool changed = std::erase_if(cur.tracks, [&](const LibraryTrack& t) { return t.uri.starts_with(prefix); }) > 0;
    return finish(std::move(cur.tracks), changed, cur.corrupt);
}

}  // namespace geode::library
