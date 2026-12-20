// Host-side check that every uniform upload names the GL entry point of the type the shaders declare. GLES answers
// a mismatched call (glUniform3fv on a mat3, glUniform1f on an int) with GL_INVALID_OPERATION and leaves the uniform
// unset, and the fake GL of these tests has no uniform types to notice it with. So the types are read where they are
// written: `uniform <type> <name>` from the shader assets and the GLSL embedded in core/viz, and each upload from the
// C++ that makes it, through UniformCache (set1f ... setFloats, setMatrix3), a helper of the same names, or a bare
// glUniform* on a cached location. An upload must be of a type some shader declares that name with.
//
//   uniform_types_test <dir>...   every .glsl, .cpp and .hpp under each dir is read
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <map>
#include <regex>
#include <set>
#include <sstream>
#include <string>
#include <vector>

namespace {

int failures = 0;

void fail(const std::string& message) {
    std::fprintf(stderr, "FAIL %s\n", message.c_str());
    ++failures;
}

std::string slurp(const std::filesystem::path& path) {
    std::ifstream in(path, std::ios::binary);
    std::ostringstream text;
    text << in.rdbuf();
    return text.str();
}

struct Upload {
    std::string file;
    int line = 0;
    std::string call;
    std::string name;
    std::string type;  // the GLSL type the entry point writes
};

int lineOf(const std::string& text, size_t at) {
    int line = 1;
    for (size_t i = 0; i < at && i < text.size(); ++i) line += text[i] == '\n';
    return line;
}

// The type glUniform<N><f|i>[v] writes; a sampler or a bool is set as an int.
std::string scalarOrVector(int components, char kind) {
    if (components == 1) return kind == 'i' ? "int" : "float";
    return std::string(kind == 'i' ? "ivec" : "vec") + std::to_string(components);
}

bool accepts(const std::string& declared, const std::string& uploaded) {
    if (declared == uploaded) return true;
    return uploaded == "int" && (declared == "bool" || declared.rfind("sampler", 0) == 0 ||
                                 declared.rfind("isampler", 0) == 0 || declared.rfind("usampler", 0) == 0);
}

void readDeclarations(const std::string& text, std::map<std::string, std::set<std::string>>& declared) {
    static const std::regex kUniform(R"(\buniform\s+(?:(?:lowp|mediump|highp)\s+)?(\w+)\s+([^;(){}]+);)");
    static const std::regex kName(R"(^\s*(\w+))");
    for (std::sregex_iterator it(text.begin(), text.end(), kUniform), end; it != end; ++it) {
        const std::string type = (*it)[1];
        std::stringstream names((*it)[2].str());
        std::string one;
        while (std::getline(names, one, ',')) {
            std::smatch name;
            if (std::regex_search(one, name, kName)) declared[name[1]].insert(type);
        }
    }
}

void readUploads(const std::string& file, const std::string& text, std::vector<Upload>& uploads) {
    // set1f(Uniform::uX, ...), cache.setFloats(Uniform::uX, 4, ...), and a helper that takes a program first.
    static const std::regex kSetter(
        R"(\b(set([1-4])([fi])|setFloats|setMatrix3)\s*\(\s*(?:[\w.:>\-]+\s*,\s*)?Uniform::(\w+)\s*(?:,\s*(\w+))?)");
    for (std::sregex_iterator it(text.begin(), text.end(), kSetter), end; it != end; ++it) {
        const std::smatch& m = *it;
        Upload u{file, lineOf(text, static_cast<size_t>(m.position(0))), m[1], m[4], ""};
        if (u.call == "setMatrix3") {
            u.type = "mat3";
        } else if (u.call == "setFloats") {
            const std::string components = m[5];
            if (components.size() != 1 || components[0] < '1' || components[0] > '4') {
                fail(file + ":" + std::to_string(u.line) + " setFloats(" + u.name +
                     "): the component count must be a literal 1..4, so its type can be checked");
                continue;
            }
            u.type = scalarOrVector(components[0] - '0', 'f');
        } else {
            u.type = scalarOrVector(m[2].str()[0] - '0', m[3].str()[0]);
        }
        uploads.push_back(u);
    }
    // glUniform4fv(cache.loc(Uniform::uX), ...), glUniformMatrix3fv(loc(kProgram, Uniform::uX), ...).
    static const std::regex kBare(
        R"(\bglUniform(?:([1-4])([fi])v?|Matrix([2-4])fv)\s*\(\s*[\w.:>\-]*\(\s*(?:[\w.:>\-]+\s*,\s*)?Uniform::(\w+)\s*\))");
    for (std::sregex_iterator it(text.begin(), text.end(), kBare), end; it != end; ++it) {
        const std::smatch& m = *it;
        Upload u{file, lineOf(text, static_cast<size_t>(m.position(0))), "glUniform", m[4], ""};
        u.type = m[3].matched ? "mat" + m[3].str() : scalarOrVector(m[1].str()[0] - '0', m[2].str()[0]);
        uploads.push_back(u);
    }
}

std::string joined(const std::set<std::string>& types) {
    std::string out;
    for (const std::string& t : types) out += (out.empty() ? "" : ", ") + t;
    return out;
}

void theParserReadsWhatItClaims() {
    std::map<std::string, std::set<std::string>> declared;
    readDeclarations("uniform mat3 uBasis;\nuniform highp vec4 uRows[4];  // rows\nuniform float uA, uB;\n"
                     "uniform sampler2D uTex;\n",
                     declared);
    if (declared["uBasis"] != std::set<std::string>{"mat3"} || declared["uRows"] != std::set<std::string>{"vec4"} ||
        declared["uA"] != std::set<std::string>{"float"} || declared["uB"] != std::set<std::string>{"float"} ||
        declared["uTex"] != std::set<std::string>{"sampler2D"}) {
        fail("the declaration reader lost a type, a precision, an array or a second declarator");
    }
    std::vector<Upload> uploads;
    readUploads("probe",
                "uniforms_.setFloats(Uniform::uBasis, 3, 3, basis);\n"
                "cache.set4f(\n    Uniform::uRows, 1, 2, 3, 4);\n"
                "set1f(kAdvect, Uniform::uA, dt);\n"
                "glUniform1i(update_.loc(Uniform::uTex), 0);\n"
                "glUniformMatrix3fv(loc(kShow, Uniform::uBasis), 1, GL_FALSE, m);\n"
                "uniforms_.setMatrix3(Uniform::uBasis, basis);\n",
                uploads);
    const std::vector<std::pair<std::string, std::string>> want = {
        {"uBasis", "vec3"}, {"uRows", "vec4"}, {"uA", "float"}, {"uBasis", "mat3"}, {"uTex", "int"}, {"uBasis", "mat3"}};
    bool same = uploads.size() == want.size();
    for (size_t i = 0; same && i < want.size(); ++i) {
        same = false;
        for (const Upload& u : uploads) same = same || (u.name == want[i].first && u.type == want[i].second);
    }
    if (!same) fail("the upload reader lost a setter, a helper's program argument, a wrapped call or a bare glUniform");
    if (accepts("mat3", "vec3") || !accepts("mat3", "mat3") || !accepts("sampler2D", "int") || accepts("float", "int")) {
        fail("the type rule takes a vector upload for a matrix, or an int for a float");
    }
}

}  // namespace

int main(int argc, char** argv) {
    theParserReadsWhatItClaims();

    std::map<std::string, std::set<std::string>> declared;
    std::vector<Upload> uploads;
    int files = 0;
    for (int i = 1; i < argc; ++i) {
        for (const auto& entry : std::filesystem::recursive_directory_iterator(argv[i])) {
            if (!entry.is_regular_file()) continue;
            const std::string ext = entry.path().extension().string();
            if (ext != ".glsl" && ext != ".cpp" && ext != ".hpp") continue;
            const std::string text = slurp(entry.path());
            ++files;
            readDeclarations(text, declared);
            if (ext != ".glsl") readUploads(entry.path().generic_string(), text, uploads);
        }
    }
    if (files == 0 || declared.empty() || uploads.size() < 100) {
        fail("read " + std::to_string(files) + " files, " + std::to_string(declared.size()) + " uniform names and " +
             std::to_string(uploads.size()) + " uploads: the shader and renderer directories were not given");
    }

    int checked = 0;
    for (const Upload& u : uploads) {
        const auto types = declared.find(u.name);
        if (types == declared.end()) continue;  // no bundled shader declares it: nothing to hold the upload to
        ++checked;
        bool ok = false;
        for (const std::string& type : types->second) ok = ok || accepts(type, u.type);
        if (!ok) {
            fail(u.file + ":" + std::to_string(u.line) + " " + u.call + "(" + u.name + ") uploads a " + u.type +
                 ", but the shaders declare it " + joined(types->second));
        }
    }

    if (failures == 0) std::printf("uniform_types_test: ok (%d uploads of %zu names)\n", checked, declared.size());
    return failures == 0 ? 0 : 1;
}
