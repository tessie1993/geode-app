#pragma once
#include <cstddef>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <variant>
#include <vector>

namespace geode::json {

// Holds only what its kind needs: a library of 10,000 tracks parses to over 100,000 of these. An accessor of another
// kind answers empty (0 for a number, but a bool's number() is 1 or 0).
class Value {
public:
    enum class Kind { Null, Bool, Number, String, Array, Object };

    Kind kind() const { return static_cast<Kind>(data_.index()); }
    bool isNull() const { return kind() == Kind::Null; }
    bool boolValue() const {
        const bool* b = std::get_if<bool>(&data_);
        return b && *b;
    }
    double number() const {
        const Number* n = std::get_if<Number>(&data_);
        return n ? n->value : boolValue() ? 1.0 : 0.0;
    }
    // A number written whole (an optional '-' and digits) that fits in 64 bits, which org.json reads as an
    // Integer or a Long rather than a Double; integer() is its exact value.
    bool integral() const {
        const Number* n = std::get_if<Number>(&data_);
        return n && n->integral;
    }
    long long integer() const {
        const Number* n = std::get_if<Number>(&data_);
        return n ? n->integer : 0;
    }
    const std::string& string() const { return held<std::string>(); }
    const std::vector<Value>& array() const { return held<std::vector<Value>>(); }
    const std::map<std::string, Value>& object() const;
    // An object's keys in the order the text first named them (a repeated key keeps its first place and takes
    // its last value, as org.json's map does).
    const std::vector<std::string>& keys() const;
    const Value* get(const std::string& key) const;
    std::string optString(const std::string& key, const std::string& fallback = "") const;

    Value() = default;
    static Value null() { return Value(); }
    static Value boolean(bool b) { return Value(Data(b)); }
    static Value number(double d) { return Value(Data(Number{d, 0, false})); }
    static Value whole(double d, long long n) { return Value(Data(Number{d, n, true})); }
    static Value string(std::string s) { return Value(Data(std::move(s))); }
    static Value array(std::vector<Value> a) { return Value(Data(std::move(a))); }
    static Value object(std::map<std::string, Value> o, std::vector<std::string> keys = {});

private:
    struct Number {
        double value;
        long long integer;
        bool integral;
    };
    struct Members;
    // In Kind's order: kind() is the index. An object's members are never changed, so copies share them.
    using Data = std::variant<std::monostate, bool, Number, std::string, std::vector<Value>, std::shared_ptr<const Members>>;

    explicit Value(Data data) : data_(std::move(data)) {}

    template <class T>
    const T& held() const {
        static const T none{};
        const T* v = std::get_if<T>(&data_);
        return v ? *v : none;
    }
    const Members& members() const;

    Data data_;
};

struct Value::Members {
    std::map<std::string, Value> values;
    std::vector<std::string> keys;
};

inline const Value::Members& Value::members() const {
    static const Members none{};
    const auto& own = held<std::shared_ptr<const Members>>();
    return own ? *own : none;  // null once moved from
}
inline const std::map<std::string, Value>& Value::object() const { return members().values; }
inline const std::vector<std::string>& Value::keys() const { return members().keys; }
inline Value Value::object(std::map<std::string, Value> o, std::vector<std::string> keys) {
    return Value(Data(std::make_shared<const Members>(Members{std::move(o), std::move(keys)})));
}

// What a parse may build, for text from outside the app: the most elements of one array, members of one object (a
// repeated key counts each time), and values in the whole document. Past any of them the parse fails as a syntax
// error does. No limit by default: the app's own documents (a library of tracks) are as large as the user's data.
struct Limits {
    size_t maxArrayItems = static_cast<size_t>(-1);
    size_t maxObjectMembers = static_cast<size_t>(-1);
    size_t maxValues = static_cast<size_t>(-1);
};

// Parses a whole JSON document; nullopt on any syntax error.
std::optional<Value> parse(const std::string& text);
// parse() taking only standard JSON numbers, plus org.json's NaN, Infinity and -Infinity: a document org.json
// read and this reads, both read alike (no octal, hex, leading '+' or bare-point numbers).
std::optional<Value> parseStandard(const std::string& text);
// The first value of `text`, leading whitespace skipped and whatever follows it ignored, as org.json's
// JSONObject(String) read: a template pasted with a sentence after it still reads.
std::optional<Value> parseLeading(const std::string& text);
std::optional<Value> parse(const std::string& text, const Limits& limits);
std::optional<Value> parseStandard(const std::string& text, const Limits& limits);
std::optional<Value> parseLeading(const std::string& text, const Limits& limits);

// org.json's reading of a value as another type (Android's JSONObject opt*, through its JSON.to* coercions):
// nullopt wherever org.json falls back to the caller's default.
// asBoolean: a bool, or the string "true" or "false" in any case.
// asDouble: a number, or a string Java's Double.valueOf reads.
// asInt: a whole number as Integer.intValue or Long.intValue (its low 32 bits), any other number or a string
// Double.valueOf reads cast as Java's (int) does (truncated, saturated, NaN 0).
// asString: a string, or anything else as Java's String.valueOf spells it: an object or array as orgJsonText,
// nullopt where that has none.
std::optional<bool> asBoolean(const Value& v);
std::optional<double> asDouble(const Value& v);
std::optional<int> asInt(const Value& v);
// asLong: a whole number as its long, any other number or a string Double.valueOf reads cast as Java's (long) does.
std::optional<long long> asLong(const Value& v);
std::optional<std::string> asString(const Value& v);

// Java's Double.valueOf(String): trimmed, a sign, NaN, Infinity, decimal or hex digits, an f/F/d/D suffix.
std::optional<double> javaParseDouble(std::string_view text);
// Java's Double.toString: the shortest digits that read back to d, plain from 1e-3 up to 1e7, else d.dddE<n>.
std::string javaDoubleText(double d);
// org.json's JSONObject.numberToString for a Double: "-0" for negative zero, a whole value that fits a long
// as that long, anything else as Double.toString. d must be finite.
std::string numberText(double d);
// org.json's JSONStringer string(): quoted; a quote, backslash or slash gets a backslash, tab, backspace,
// newline, return and form feed their two-letter escapes, other controls a four-digit lowercase hex escape,
// and everything else (UTF-8 bytes included) is written as it is.
std::string quoted(std::string_view s);
// A value as org.json's toString() prints it: compact, keys in their order, numbers by numberText (a whole
// literal as its long). nullopt for a non-finite number anywhere inside, where org.json's toString gives null.
std::optional<std::string> orgJsonText(const Value& v);
// orgJsonText as org.json's toString(indent) prints it: one member or element per line, `indent` spaces a level
// deeper than `level`, "key": value, an empty object or array as {} or [].
std::optional<std::string> orgJsonIndented(const Value& v, int indent, int level = 0);

}  // namespace geode::json
