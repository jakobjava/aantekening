#ifndef RUNNER_XWAYLAND_FALLBACK_H_
#define RUNNER_XWAYLAND_FALLBACK_H_

// Starts the app again under XWayland, in place of this process, when GTK
// can't draw with OpenGL on the Wayland display. Flutter would then never
// draw a first frame, and its window, shown on the first frame, would never
// be shown. Returns when OpenGL works, when GDK_BACKEND was set, or when
// there is no XWayland to start again under.
void fall_back_to_xwayland_without_opengl(char** argv);

#endif  // RUNNER_XWAYLAND_FALLBACK_H_
