// The little of EGL a scene reads (which context is current), declared for the host's fake GL tests.
#pragma once
typedef void* EGLContext;
#define EGL_NO_CONTEXT ((EGLContext) 0)
#ifdef __cplusplus
extern "C" {
#endif
EGLContext eglGetCurrentContext(void);
#ifdef __cplusplus
}
#endif
