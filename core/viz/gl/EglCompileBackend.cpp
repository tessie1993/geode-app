// CompileHelper's GL on a phone: an ES 3 context of its own, sharing nothing with the one that draws.
#include <EGL/egl.h>
#include <GLES3/gl3.h>

#include <memory>
#include <vector>

#include "util/Log.hpp"
#include "util/Trace.hpp"
#include "viz/gl/CompileHelper.hpp"
#include "viz/gl/GlProber.hpp"

namespace geode::viz {

namespace {

constexpr const char* kTag = "CompileHelper";
// EGL_OPENGL_ES3_BIT, which <EGL/egl.h> names only from EGL 1.5.
constexpr EGLint kOpenGlEs3Bit = 0x0040;

class EglCompileBackend final : public CompileBackend {
public:
    bool open() override {
        display_ = eglGetDisplay(EGL_DEFAULT_DISPLAY);
        // The drawing stages share the default display and never terminate it; nor does this.
        if (display_ == EGL_NO_DISPLAY || !eglInitialize(display_, nullptr, nullptr)) return fail("no display");
        const EGLint spec[] = {EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_RENDERABLE_TYPE, kOpenGlEs3Bit, EGL_NONE};
        EGLConfig config = nullptr;
        EGLint count = 0;
        if (!eglChooseConfig(display_, spec, &config, 1, &count) || count < 1) return fail("no config");
        // The client version the stage asks for (EglWindow), so the driver gives both the same one.
        const EGLint attribs[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
        context_ = eglCreateContext(display_, config, EGL_NO_CONTEXT, attribs);
        if (context_ == EGL_NO_CONTEXT) return fail("no context");
        const EGLint size[] = {EGL_WIDTH, 1, EGL_HEIGHT, 1, EGL_NONE};
        surface_ = eglCreatePbufferSurface(display_, config, size);
        if (surface_ == EGL_NO_SURFACE || !eglMakeCurrent(display_, surface_, surface_, context_)) return fail("no surface");
        return true;
    }

    void close() override {
        if (display_ != EGL_NO_DISPLAY) eglMakeCurrent(display_, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        if (surface_ != EGL_NO_SURFACE) eglDestroySurface(display_, surface_);
        if (context_ != EGL_NO_CONTEXT) eglDestroyContext(display_, context_);
        surface_ = EGL_NO_SURFACE;
        context_ = EGL_NO_CONTEXT;
        eglReleaseThread();
    }

    bool build(const std::vector<ShaderStage>& stages, ProgramBinary& out) override {
        const util::TraceSection section("geode.helperCompile");
        const GLuint program = glCreateProgram();
        std::vector<GLuint> shaders;
        for (const auto& stage : stages) {
            const GLuint shader = glCreateShader(stage.type);
            const char* text = stage.source.c_str();
            glShaderSource(shader, 1, &text, nullptr);
            glCompileShader(shader);
            glAttachShader(program, shader);
            shaders.push_back(shader);
        }
        glProgramParameteri(program, GL_PROGRAM_BINARY_RETRIEVABLE_HINT, GL_TRUE);
        glLinkProgram(program);
        GLint linked = GL_FALSE;
        glGetProgramiv(program, GL_LINK_STATUS, &linked);
        const bool got = linked != GL_FALSE && read(program, out);
        for (const GLuint shader : shaders) glDeleteShader(shader);
        glDeleteProgram(program);
        prober::drainErrors();
        return got;
    }

private:
    static bool read(GLuint program, ProgramBinary& out) {
        GLint size = 0;
        glGetProgramiv(program, GL_PROGRAM_BINARY_LENGTH, &size);
        if (size <= 0) return false;
        out.bytes.resize(static_cast<size_t>(size));
        GLsizei written = 0;
        glGetProgramBinary(program, size, &written, &out.format, out.bytes.data());
        if (written <= 0 || written > size) return false;
        out.bytes.resize(static_cast<size_t>(written));
        return true;
    }

    bool fail(const char* what) {
        GEODE_LOGW(kTag, "styles compile on the drawing thread: %s (0x%x)", what, static_cast<unsigned>(eglGetError()));
        close();
        return false;
    }

    EGLDisplay display_ = EGL_NO_DISPLAY;
    EGLContext context_ = EGL_NO_CONTEXT;
    EGLSurface surface_ = EGL_NO_SURFACE;
};

}  // namespace

CompileHelper& CompileHelper::process() {
    // Never destroyed: a compile may still run as the process ends.
    static auto* const helper = new CompileHelper(std::make_unique<EglCompileBackend>());
    return *helper;
}

}  // namespace geode::viz
